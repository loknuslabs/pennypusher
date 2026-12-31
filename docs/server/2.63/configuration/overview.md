# Configuration overview

Two places hold configuration.

**Environment variables** hold secrets and infrastructure: the license, `SECRET_KEY`, the database, Redis,
`FERNET_KEY`, `MEDIA_ROOT`, and document object-storage keys
(`DOCUMENT_S3_ACCESS_KEY_ID` / `DOCUMENT_S3_SECRET_ACCESS_KEY`). They are read when the process starts. Restart the
service after changing them.

**The admin wizard** at `/admin/setup/` holds operator settings: public URLs, cookies, registration, token
lifetimes, WebAuthn and limits. The first start does not serve the API until a staff
user saves that wizard. See [Initial setup](setup.md).

## Where values come from

| Deployment | How to provide variables |
| ---------- | ------------------------ |
| Docker Compose | `environment:` entries or an `env_file:` |

Copy [`.env.example`](https://github.com/loknuslabs/pennypusher/blob/main/compose/.env.example) as a starting
point. It is generated from the same registry as the reference page, so it always lists every supported
variable. Never commit a populated `.env` file.

## Minimum configuration

`LOKSTEP_LICENSE_KEY` is needed only for builds whose LokSTEP policy requires licensing.

=== "MySQL / MariaDB"

    ```bash
    DB_NAME=pennypusher
    DB_USER=client
    DB_PASSWORD=<password>
    DB_HOST=database_container
    ```

=== "SQLite"

    ```bash
    LOCAL_DB=true
    SQLITE_PATH=/data/db.sqlite3
    ```

## Behavior that surprises people

- **`SECRET_KEY` is optional.** Without it, the first start makes one and keeps it in `secrets.env` next to
  `config.yaml`. Losing that file signs everyone out and makes encrypted data unreadable, so back it up.
- **`SSL_ENABLED` follows the server address.** It is on when `SERVER_URL` starts with `https://` and off otherwise.
  It only marks cookies as secure. It doesn't redirect to HTTPS.
- **Background features follow `REDIS_HOST`.** Auto-pay and Discord notifications are enabled only when
  `REDIS_HOST` is set.
- **Provider keys are not variables.** Plaid, SnapTrade, RentCast and sign-in services are set up in the web app, under
  [Settings → Server → Providers](integrations.md#provider-keys).
- **The server answers only to its own addresses.** Once a server address is set, other host names are refused. Add
  more with `ALLOWED_HOSTS`.

Full details for each variable are in the [Environment Variables](environment-variables.md) reference. If you are
upgrading from an older deployment, finish [Initial setup](setup.md) on the first start: existing operator
variables prefill the wizard, and the API answers **409** until that wizard is saved. Also check the
reference's *Removed or unsupported variables* section.
