# Security

A checklist and explanation of the security-relevant settings. Secrets stay in the environment. Operator
settings are confirmed in the [setup wizard](setup.md). Each variable is documented in full in the
[Environment Variables](environment-variables.md) reference.

## Production checklist

- [ ] `DEBUG=False`
- [ ] `secrets.env` (or `SECRET_KEY` and `FERNET_KEY`) backed up and readable only by the service
- [ ] Public installs reachable only through HTTPS, with `TRUSTED_PROXIES` covering your proxy ([Reverse Proxy](../../../install/https.md))
- [ ] Administrator created through the claim link or `ADMIN_USERNAME`; no unused superusers
- [ ] Backups (`manage.py backup`) copied off the machine, onto an encrypted drive
- [ ] `ADMIN_2FA_REQUIRED=True`
- [ ] `/admin/setup/` saved, and **Web app addresses** and **Other trusted websites** list only origins you control
- [ ] **Anyone can create an account** left off unless you intend open sign-up
- [ ] `FERNET_KEY` set (and backed up) if you use Plaid or Discord notifications
- [ ] Database and Redis are not exposed to the internet
- [ ] A database outside your own network uses `DB_SSL_MODE=verify`
- [ ] Database, media files and secrets are backed up
- [ ] If you connect banks: the rules in [Running Plaid safely](../guides/bank-sync.md#running-plaid-safely) are followed

## Authentication

Browsers authenticate with **httpOnly JWT cookies** (`access_token`, `refresh_token`) and send an
`X-CSRFToken` header on state-changing requests. The PennyPusher web client obtains that token before it
writes data.

Cookie behavior is set in the wizard (seeded from these variables on the first start):

| Variable | Effect |
| -------- | ------ |
| `SSL_ENABLED` | Adds the `Secure` flag to session, CSRF and JWT cookies |
| `COOKIE_SAMESITE` | `Lax` (default), `Strict` or `None` (cross-site, requires HTTPS) |
| `SERVER_DOMAIN` | Shares cookies across subdomains of that host |
| `JWT_ACCESS_TOKEN_LIFETIME_MINUTES` / `JWT_REFRESH_TOKEN_LIFETIME_DAYS` | Token lifetimes (30 minutes / 1 day by default) |

Refresh tokens are rotated and blacklisted after use, so run `python manage.py migrate` to create the blacklist
tables.

## Two-factor authentication

| Method | Switch |
| ------ | ------ |
| TOTP authenticator apps | `LOKDOWN_TOTP_ENABLED` |
| WebAuthn passkeys | `LOKDOWN_PASSKEY_ENABLED` |
| Backup codes | Issued when TOTP or a passkey is set up |

`ADMIN_2FA_REQUIRED` forces admin users to enroll before they can use the admin site, which then opens only after the second
factor. Passkeys are bound to
`WEBAUTHN_RP_ID`; changing it invalidates existing passkeys.

Users with two-factor confirm it again (`POST /api/auth/confirm`) before they turn it off, remove a passkey or add
another method. `LOKDOWN_SECURITY_CHANGE_REQUIRES_2FA` turns this off for a while if older clients need it.

### Sign-in services

Someone signs in with Google, GitHub or another service only after they connected their account there, under **Settings → Your
account**. Connecting asks for the second factor, or the password when there is none. **From then on that account is a
full key to their PennyPusher data**: it signs them in without the password and without the second factor. So:

- Turn on two-factor at that service too.
- After a break-in, or when someone may know a password, check the connected services as well. Changing the
  password or signing out all devices doesn't disconnect them.
- An account that was connected without the second factor asks for it once, at the next sign-in. This happens when someone
  turned on two-factor later, and for accounts from before version 2.54.0.
- The admin site never accepts a sign-in service. It asks for the password and the second factor.
- The Android app signs in through the phone's browser. The browser gives it a one-time code that works for 5 minutes, and only
  in the app that started. The callback address at the service stays the same.
- Connecting, disconnecting and refused sign-ins are written to the `pennypusher.security` log.

## Bulk export and import

`GET /api/v2/export/data/all` and `POST /api/v2/import/data/all` cover every environment on the server, so only superusers
can call them. Each call is written to the `pennypusher.security` log.

- An export holds the records and the names and email addresses of the people they belong to. Keep the file as safe as a backup.
- Passwords, rights, two-factor secrets, bank sign-ins, provider keys, webhooks, chats and the change history never leave
  the server this way, and an import can't change them. Someone the import adds starts without a password: set one with
  `manage.py reset_password <username>`.
- For a full copy that you can restore, use `manage.py backup` ([Deployment](../../../manage/backup.md)).

## Staff and superusers

Only a superuser can change the server's settings and sign-in services, change or delete another person's account, and export
or import data. Staff see the list of users and can manage the data providers and AI settings, so give the staff right only
to people you trust with the server.

In the admin site, only a superuser can open the setup pages at `/admin/setup/`. Actions there, such as turning off someone's
two-factor or signing them out, need the "Can change" right for that list. "Can view" is not enough.

## Signed-in devices

- Users list their devices at `GET /api/auth/sessions` and sign one out with `DELETE /api/auth/sessions/<id>`. Access
  ends at once.
- Changing a password signs out every other device. A password or two-factor reset signs the user out everywhere.
- A device remembered after two-factor skips only that step, for 30 days. The password is always needed. Admin users
  are never remembered while `ADMIN_2FA_REQUIRED` is on.
- A phone saved in the app signs in with a face or fingerprint instead of the password and second factor. The phone keeps
  a key that changes at every sign-in. Using an old copy cancels the phone. It also ends after 30 days without use, after
  a password change or two-factor reset, and when the user signs the phone out. Admin users can use it too, unless you
  turn that off. Django admin keeps asking for the password and two-factor.
- Users can sign in on a new device by approving a QR or short code on one that is already signed in, or by scanning a
  code that the web app shows and allowing the new device by name. This is off by default. Both need a fresh two-factor
  check, or the password for users without two-factor.

| Setting in `/admin/setup/` | Variable | Default |
| -------------------------- | -------- | ------- |
| Confirm changes to two-factor sign-in | `LOKDOWN_SECURITY_CHANGE_REQUIRES_2FA` | On |
| Sign out other devices after a password change | `LOKDOWN_REVOKE_SESSIONS_ON_CREDENTIAL_CHANGE` | On |
| Remember a device for | `LOKDOWN_REMEMBER_DEVICE_DAYS` | 30 days (0 to 90, 0 is off) |
| Sign in with a face or fingerprint | `LOKDOWN_DEVICE_KEY_ENABLED` | On |
| Let administrators do so too | `LOKDOWN_DEVICE_KEY_ALLOW_STAFF` | On |
| Sign in from another device | `LOKDOWN_DEVICE_APPROVAL_ENABLED` | Off |
| Confirm identity to approve a device | `LOKDOWN_DEVICE_APPROVAL_REQUIRE_VERIFICATION` | On |
| Page to approve a device | `LOKDOWN_DEVICE_APPROVAL_URL` | Empty |

The variables set the starting values. After setup is saved, change these in `/admin/setup/`.

## Secrets and encryption

- On first start the service generates `SECRET_KEY` and `FERNET_KEY` and saves them in `secrets.env` next to
  `config.yaml` (mode 0600; `/data/secrets.env` in Docker). Environment variables, or `<NAME>_FILE` pointing at a
  Docker secret, take precedence. Django emits `pennypusher.W001` if the file is readable by other users.
- Values stored encrypted in the database (provider keys, bank sign-ins, Discord webhook URLs) use a key derived from
  **both** `SECRET_KEY` and `FERNET_KEY`. Losing or changing either makes those values unreadable. To rotate
  `SECRET_KEY`, move the old value to `SECRET_KEY_FALLBACKS`.
- Installs that only ever set `SECRET_KEY` keep working: `FERNET_KEY` is set to the same value on upgrade.
- Backups include `secrets.env` and the database with encrypted values written out in plain text. Store backup
  archives as carefully as the keys themselves.
- Keep `LOKSTEP_LICENSE_KEY`, `SECRET_KEY`, `DB_PASSWORD` and `FERNET_KEY` out of source control and
  logs.

### Replace the example key

Desktop servers before 2.54.0 came with `SECRET_KEY=[YOUR_SECRET_KEY_HERE]` in their `.env`. Everyone knows that text, so whoever
can reach such a server can sign in as anyone. New installs make their own key, but an existing one keeps the example and shows
a warning when it starts. To replace it:

1. Stop the server and copy its folder, with the database and `.env`.
2. In `.env`, replace the `SECRET_KEY` line with these three:

    ```bash
    SECRET_KEY=
    SECRET_KEY_FALLBACKS=[YOUR_SECRET_KEY_HERE]
    FERNET_KEY=[YOUR_SECRET_KEY_HERE]
    ```

3. Start the server. It fills in `SECRET_KEY`, and everyone signs in again. Keep the other two lines: saved bank sign-ins
   need them.

## A forgotten administrator password

There is no way to reset it over the network. On the server, run:

- `python manage.py reset_password <username>`, in Docker with `docker compose exec api` before it.
- On a desktop server, in its folder: `PennyPusher_Services reset-password <username> --env .env`.

It prints a temporary password once and signs that person out everywhere. Two-factor stays on; `manage.py reset_2fa` removes it.

## Bank connections

- Bank tokens are encrypted in the database and never returned by the API.
- Removing someone from an environment deletes their connections in it. The records they were linked to stay.
- Other members see only the accounts of a connection that are linked to something in the environment.
- Deleting a connection, a user or an environment also ends its bank sign-ins at the provider. If the provider can't be
  reached, the token is kept, encrypted, only to try again. `manage.py revoke_sign_ins` tries right away and lists what is left.
- [Bank Sync](../guides/bank-sync.md#plaid-bring-your-own-keys) covers setting up Plaid, the
  [rules for running it safely](../guides/bank-sync.md#running-plaid-safely) and a
  [policy template](../guides/security-policy-template.md).

## How long data is kept

With Redis configured, a daily job deletes what is past its age.

| Data | Kept for | Setting |
| ---- | -------- | ------- |
| Backups in `BACKUP_DIR` | 30 days, and at most the newest 7 | `BACKUP_KEEP_DAYS`, `BACKUP_KEEP` |
| Change history | 365 days | `AUDIT_KEEP_DAYS` |
| AI chat conversations | 30 days after the last message | None |

- `0` turns off either age limit.
- The backup limit applies to every archive in `BACKUP_DIR`, including the ones made before an upgrade, **and even to the last
  one left**. Turn on `BACKUP_SCHEDULE_ENABLED`, or make backups yourself, so a recent one always exists.
- Copies of archives that you store elsewhere are not touched. Give them a limit of their own.

## Reverse proxies and TLS

- Django never terminates TLS. Put Traefik, Caddy, Nginx Proxy Manager or similar in front, or use plain HTTP on
  a trusted LAN.
- `X-Forwarded-For`, `X-Forwarded-Proto` and `X-Forwarded-Host` are only believed from `TRUSTED_PROXIES`
  (private and loopback ranges by default). From any other peer they are removed.
- `SSL_ENABLED` follows the scheme of the server URL unless set. Redirects (`DJANGO_SECURE_SSL_REDIRECT`) and HSTS
  (`HSTS_SECONDS`) are off by default: the proxy owns them.
- Password logins on `/api/token` are limited per client IP (`LOGIN_RATE_LIMIT`) and per username
  (`LOGIN_USERNAME_RATE_LIMIT`). The lokdown login flow applies its own limits. Counters live in Redis when it is
  configured, so they are shared by every worker.

## CORS and CSRF

CORS credentials are enabled, so wildcard origins are never used in production. With `DEBUG=True` every origin
is allowed, which is another reason never to run production in debug mode.
