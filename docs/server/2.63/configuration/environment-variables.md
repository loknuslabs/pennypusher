# Environment variables

Secrets, the database, Redis, and the license stay in these variables and are read when the process starts. Operator settings are saved by the admin setup wizard. Until `config.yaml` exists, a variable whose description mentions the wizard is only a default for that wizard. See [Initial setup](setup.md). A starting point is [`.env.example`](https://github.com/loknuslabs/pennypusher/blob/main/compose/.env.example).

!!! warning "Boolean values"
    Boolean variables accept `true`, `1` or `yes` (case-insensitive) as true. Any other value, including a misspelling, is treated as false.

## Summary

| Variable | Required | Default | Description |
| -------- | -------- | ------- | ----------- |
| [`SECRET_KEY`](#secret_key) | No | Generated once on first start and stored in the secrets file (see SECRETS_PATH) | Secret key used for cryptographic signing (sessions, CSRF, JWT signing). It is also the input of the key that encrypts database fields such as Plaid access tokens and Discord webhook URLs. `SECRET_KEY_FILE` may name a file holding the value instead (Docker secrets). |
| [`SECRET_KEY_FALLBACKS`](#secret_key_fallbacks) | No | `Empty` | Comma-separated previous SECRET_KEY values, still accepted for signatures and for decrypting encrypted fields while you rotate SECRET_KEY. |
| [`SECRETS_PATH`](#secrets_path) | No | `secrets.env` beside CONFIG_PATH (`/data/secrets.env` in Docker Compose) | Path of the generated secrets file holding SECRET_KEY and FERNET_KEY. It is created once, with mode 0600, when neither value is set in the environment. Back it up together with the database. |
| [`LOKSTEP_LICENSE_KEY`](#lokstep_license_key) | No | None | LokSTEP license key for this installation. The lokstep-runtime package reads it directly, at start-up and while revalidating. It is needed only when the image was built with a policy that requires licensing (internet access to LokSTEP is then required). |
| [`LICENSE_KEY`](#license_key) | No | None | Desktop and local builds only (the PennyPusher server CLI). Docker images use LOKSTEP_LICENSE_KEY. |
| [`DEBUG`](#debug) | No | `False` | Enables Django debug mode. Also allows every CORS origin (see FRONTEND_URLS). |
| [`DJANGO_SETTINGS_MODULE`](#django_settings_module) | No | `configuration.settings` | Settings module Django loads. Only a small set of modules is supported. |
| [`CONFIG_PATH`](#config_path) | No | `runtime/config.yaml` in the project directory | Path of the runtime configuration YAML file edited in the admin setup wizard at `/admin/setup/`. Docker Compose sets this to `/data/config.yaml` on a persistent volume. |
| [`FERNET_KEY`](#fernet_key) | No | Generated once with SECRET_KEY in the secrets file. Installs that already set SECRET_KEY but not FERNET_KEY get the SECRET_KEY value, which keeps existing encrypted data readable. | Salt for the key that encrypts database fields (Plaid access tokens, Discord webhook URLs). The field key is derived from SECRET_KEY and this value. `FERNET_KEY_FILE` may name a file holding it. |
| [`LOCAL_DB`](#local_db) | No | `False` | Use a local SQLite database instead of MySQL/MariaDB. |
| [`SQLITE_PATH`](#sqlite_path) | No | `db.sqlite3` in the project directory | Path to the SQLite database file. Only used when LOCAL_DB is true. In Docker it must point at a writable volume such as `/data`: `/app` is read-only for the application user. |
| [`DATABASE_PATH`](#database_path) | No | None | Alias for SQLITE_PATH read only by the local CLI (`pennypusher_server_cli.py`). |
| [`DB_PATH`](#db_path) | No | None | Alias for SQLITE_PATH read only by the local CLI (`pennypusher_server_cli.py`). |
| [`DB_NAME`](#db_name) | Conditional | None | MySQL/MariaDB database name. |
| [`DB_USER`](#db_user) | Conditional | None | MySQL/MariaDB user name. |
| [`DB_PASSWORD`](#db_password) | Conditional | None | MySQL/MariaDB password. |
| [`DB_HOST`](#db_host) | Conditional | None | MySQL/MariaDB host name. |
| [`DB_PORT`](#db_port) | No | The database driver default (3306) | MySQL/MariaDB port. |
| [`DB_SSL_MODE`](#db_ssl_mode) | No | `verify` when `DB_SSL_CA` is set, otherwise `preferred` | Encryption of the connection to MySQL/MariaDB. `preferred` encrypts when the database offers it. `required` always encrypts and never falls back. `verify` also checks that the certificate is valid for `DB_HOST`. Use `verify` for a database outside your own network. |
| [`DB_SSL_CA`](#db_ssl_ca) | No | None | Path, inside the container, of the certificate file (PEM) of the database provider, for `DB_SSL_MODE=verify`. Without it, the certificate has to come from a public certificate authority. |
| [`FRONTEND_URLS`](#frontend_urls) | Conditional | `Empty list` | Comma-separated origins (scheme + host + port) of the web clients allowed to call the API. Used for CORS, CSRF trusted origins, allauth headless URLs (the first entry) and as the WebAuthn defaults. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`DJANGO_CORS_ALLOWED_ORIGINS`](#django_cors_allowed_origins) | No | `Empty list` | Legacy alias for FRONTEND_URLS. Used only when FRONTEND_URLS is empty. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`SERVER_URL`](#server_url) | No | `Empty list` | Comma-separated public URL(s) of this API service. Added to CSRF trusted origins, used as a WebAuthn origin fallback and to pick the https protocol for social-login redirect URLs. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`SERVER_URLS`](#server_urls) | No | `Empty list` | Alias for SERVER_URL. Used only when SERVER_URL is empty. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`SERVER_DOMAIN`](#server_domain) | No | Empty (host-only cookies) | Host name used as the Domain attribute of the CSRF and JWT cookies, for sharing cookies across subdomains. A full URL is reduced to its host name. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`DJANGO_CSRF_TRUSTED_ORIGINS`](#django_csrf_trusted_origins) | No | `Empty list` | Additional comma-separated origins trusted for CSRF checks. SERVER_URL and FRONTEND_URLS entries are always added automatically. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`SSL_ENABLED`](#ssl_enabled) | No | True when SERVER_URL starts with https://, otherwise False | Declares that users reach the service over HTTPS (TLS is terminated by a reverse proxy, never by Django). Turns on Secure session, CSRF and JWT cookies. It does not redirect or send HSTS. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`TRUSTED_PROXIES`](#trusted_proxies) | No | Loopback and private ranges (127/8, ::1, 10/8, 172.16/12, 192.168/16, fc00::/7) | Comma-separated IP addresses or CIDR ranges of reverse proxies whose X-Forwarded-For, X-Forwarded-Proto and X-Forwarded-Host headers are believed. The client IP is the first address, reading X-Forwarded-For from the right, that is not in this list. Forwarded headers from any other peer are discarded. |
| [`ALLOWED_HOSTS`](#allowed_hosts) | No | Empty. Until a server URL is configured every host is accepted. | Extra comma-separated host names the API answers for, besides the host of the server URL, localhost and the compose service name. `*` accepts every host. |
| [`HSTS_SECONDS`](#hsts_seconds) | No | `0` | Strict-Transport-Security max-age sent on HTTPS responses. 0 sends no header. |
| [`HSTS_INCLUDE_SUBDOMAINS`](#hsts_include_subdomains) | No | `False` | Adds includeSubDomains to the HSTS header (needs HSTS_SECONDS). |
| [`HSTS_PRELOAD`](#hsts_preload) | No | `False` | Adds preload to the HSTS header (needs HSTS_SECONDS and HSTS_INCLUDE_SUBDOMAINS). |
| [`DJANGO_SECURE_SSL_REDIRECT`](#django_secure_ssl_redirect) | No | `False` | Makes Django redirect plain HTTP requests to HTTPS. Normally the reverse proxy in front does this, so leave it off. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`SECURE_SSL_REDIRECT`](#secure_ssl_redirect) | No | `False` | Alias for DJANGO_SECURE_SSL_REDIRECT, read only when that variable is unset. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`COOKIE_SAMESITE`](#cookie_samesite) | No | `Lax` | SameSite attribute for the session, CSRF and JWT cookies. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`STATIC_URL`](#static_url) | No | `static/` | URL prefix for static files. A bare host name (for example a CDN host) is turned into an https URL and a trailing slash is always added. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`MEDIA_URL`](#media_url) | No | `/media/` | URL prefix for uploaded media files. Normalized the same way as STATIC_URL. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`MEDIA_ROOT`](#media_root) | No | `media/` in the project directory | Directory where uploaded files (such as receipts) are stored when DOCUMENT_STORAGE_BACKEND is `local` (the default). Ignored for object storage when backend is `s3`. |
| [`MAX_FILE_SIZE`](#max_file_size) | No | 1048576 (1 MiB) | Maximum receipt upload size in bytes. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`DOCUMENT_STORAGE_BACKEND`](#document_storage_backend) | No | `local` | Where uploaded documents (receipts, invoices, etc.) are stored. `local` writes under MEDIA_ROOT. `s3` uses an S3-compatible object store (Cloudflare R2, MinIO, AWS S3, and similar). Switching backends does not migrate existing files. A value saved in the admin setup wizard at `/admin/setup/` takes precedence, and a warning is logged when the two differ. This variable applies while `config.yaml` does not set the value or leaves it empty. Saving the wizard writes every value it shows, so check the Files section there before saving. |
| [`DOCUMENT_S3_BUCKET`](#document_s3_bucket) | Conditional | `Empty` | S3 bucket name used when DOCUMENT_STORAGE_BACKEND is `s3`. A value saved in the admin setup wizard at `/admin/setup/` takes precedence, and a warning is logged when the two differ. This variable applies while `config.yaml` does not set the value or leaves it empty. Saving the wizard writes every value it shows, so check the Files section there before saving. |
| [`DOCUMENT_S3_ENDPOINT_URL`](#document_s3_endpoint_url) | No | Empty (AWS S3 default endpoint) | Custom S3 API endpoint URL for S3-compatible providers. Required for Cloudflare R2 and typical MinIO / homelab setups. Leave empty for AWS S3. A value saved in the admin setup wizard at `/admin/setup/` takes precedence, and a warning is logged when the two differ. This variable applies while `config.yaml` does not set the value or leaves it empty. Saving the wizard writes every value it shows, so check the Files section there before saving. |
| [`DOCUMENT_S3_REGION`](#document_s3_region) | No | `Empty` | S3 region name (for example `auto` for Cloudflare R2, or `us-east-1` for AWS). A value saved in the admin setup wizard at `/admin/setup/` takes precedence, and a warning is logged when the two differ. This variable applies while `config.yaml` does not set the value or leaves it empty. Saving the wizard writes every value it shows, so check the Files section there before saving. |
| [`DOCUMENT_S3_ADDRESSING_STYLE`](#document_s3_addressing_style) | No | Empty (boto3 default) | Optional boto3 S3 addressing style. Use `path` for many MinIO and other homelab endpoints. A value saved in the admin setup wizard at `/admin/setup/` takes precedence, and a warning is logged when the two differ. This variable applies while `config.yaml` does not set the value or leaves it empty. Saving the wizard writes every value it shows, so check the Files section there before saving. |
| [`DOCUMENT_S3_ACCESS_KEY_ID`](#document_s3_access_key_id) | No | `Empty` | Access key ID for the S3-compatible store. Env-only (never stored in config.yaml). May be omitted when using AWS IAM instance/role credentials. |
| [`DOCUMENT_S3_SECRET_ACCESS_KEY`](#document_s3_secret_access_key) | No | `Empty` | Secret access key for the S3-compatible store. Env-only (never stored in config.yaml). May be omitted when using AWS IAM instance/role credentials. |
| [`LOGIN_RATE_LIMIT`](#login_rate_limit) | No | `10/min` | Password login attempts allowed per client IP on the token endpoints, as a DRF rate. |
| [`LOGIN_USERNAME_RATE_LIMIT`](#login_username_rate_limit) | No | `20/hour` | Password login attempts allowed per username on the token endpoints, as a DRF rate. |
| [`ALLOW_PUBLIC_REGISTRATION`](#allow_public_registration) | No | `False` | Allow anyone who can reach the service to register a new user. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`JWT_ACCESS_TOKEN_LIFETIME_MINUTES`](#jwt_access_token_lifetime_minutes) | No | `30` | Access token lifetime in minutes. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`JWT_REFRESH_TOKEN_LIFETIME_DAYS`](#jwt_refresh_token_lifetime_days) | No | `1` | Refresh token lifetime in days. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`ADMIN_USERNAME`](#admin_username) | No | Empty (claim the administrator through the link printed by `init`) | Username of the first administrator, created by `init` when no superuser exists. Use with ADMIN_PASSWORD for unattended installs. Without both, `init` prints a one-time claim link instead. |
| [`ADMIN_PASSWORD`](#admin_password) | No | `Empty` | Password of the first administrator (see ADMIN_USERNAME). `ADMIN_PASSWORD_FILE` may name a file holding it instead (Docker secrets). |
| [`ADMIN_EMAIL`](#admin_email) | No | `Empty` | Email address of the first administrator created from ADMIN_USERNAME/ADMIN_PASSWORD. |
| [`ADMIN_2FA_REQUIRED`](#admin_2fa_required) | No | `True` | Require two-factor authentication for Django admin users. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOKDOWN_TOTP_ENABLED`](#lokdown_totp_enabled) | No | `True` | Enable TOTP (authenticator app) enrollment and login, with backup codes. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOKDOWN_PASSKEY_ENABLED`](#lokdown_passkey_enabled) | No | `True` | Enable WebAuthn passkey enrollment and login, with backup codes. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOKDOWN_SECURITY_CHANGE_REQUIRES_2FA`](#lokdown_security_change_requires_2fa) | No | `True` | Users with two-factor confirm it again (`POST /api/auth/confirm`) before they turn it off, remove a passkey or add another method. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOKDOWN_REVOKE_SESSIONS_ON_CREDENTIAL_CHANGE`](#lokdown_revoke_sessions_on_credential_change) | No | `True` | Sign out a user's other devices when their password changes, and all of them on a password or two-factor reset. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOKDOWN_REMEMBER_DEVICE_DAYS`](#lokdown_remember_device_days) | No | `30` | Days a device can skip the two-factor step after the user chooses to remember it, from 0 to 90. The password is always needed. `0` turns it off. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOKDOWN_DEVICE_KEY_ENABLED`](#lokdown_device_key_enabled) | No | `True` | Let users save their phone in the app and sign in there with a face or fingerprint, without the password or second factor. It ends after `LOKDOWN_REMEMBER_DEVICE_DAYS` without use. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOKDOWN_DEVICE_KEY_ALLOW_STAFF`](#lokdown_device_key_allow_staff) | No | `True` | Let admin users do the same while `ADMIN_2FA_REQUIRED` is on. Django admin keeps asking for the password and two-factor. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOKDOWN_DEVICE_APPROVAL_ENABLED`](#lokdown_device_approval_enabled) | No | `False` | Let users sign in on a new device with a QR or short code that they approve on a device already signed in, or by scanning a code that the web app shows. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOKDOWN_DEVICE_APPROVAL_REQUIRE_VERIFICATION`](#lokdown_device_approval_require_verification) | No | `True` | Approving a new device needs a fresh two-factor check, or the password for users without two-factor. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOKDOWN_DEVICE_APPROVAL_URL`](#lokdown_device_approval_url) | No | Empty: the QR code holds only the code | Page the device approval QR code opens. The code is added as `?code=`, or in place of `{code}`. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOKDOWN_SOCIALAUTH_ENABLED`](#lokdown_socialauth_enabled) | No | `True` | Enable signing in with other accounts (Google, GitHub, Microsoft, Apple, GitLab, Discord, OpenID Connect). Set each one up in the app: Settings → Providers. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`WEBAUTHN_RP_ID`](#webauthn_rp_id) | No | Host name of the first FRONTEND_URLS entry, otherwise `localhost` | WebAuthn relying party ID: the registrable domain passkeys are bound to. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`WEBAUTHN_RP_NAME`](#webauthn_rp_name) | No | `PennyPusher` | Display name shown to users during passkey prompts. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`WEBAUTHN_ORIGINS`](#webauthn_origins) | No | WEBAUTHN_ORIGIN, then FRONTEND_URLS, then SERVER_URL | Comma-separated origins allowed to perform WebAuthn ceremonies. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`WEBAUTHN_ORIGIN`](#webauthn_origin) | No | First entry of WEBAUTHN_ORIGINS, otherwise empty | Single WebAuthn origin (comma-separated values are also accepted). Used when WEBAUTHN_ORIGINS is unset. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`MAX_HISTORY_VALUE_DAYS`](#max_history_value_days) | No | `90` | Maximum number of days of historical data returned by history endpoints. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`MAX_QUERY_PAGE_SIZE`](#max_query_page_size) | No | `90` | Maximum page size for paginated list endpoints. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`REDIS_HOST`](#redis_host) | Conditional | Unset (features disabled); Celery uses `redis://localhost:6379/0` if it is started anyway | Redis URL used as the Celery broker and result backend. Despite the name it must be a full URL. Setting it enables auto-pay scheduled tasks and Discord notifications; leaving it unset disables both. |
| [`AUTO_PAY_CATCH_UP_LIMIT`](#auto_pay_catch_up_limit) | No | `3` | How many missed periods auto-pay catches up per bill or subscription after downtime. An item further behind is left unpaid, and its owner is notified to settle it by hand. |
| [`DISCORD_TEST_THROTTLE_RATE`](#discord_test_throttle_rate) | No | `5/min` | Per-user throttle for the Discord webhook test endpoint, in DRF rate format. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`DISCORD_TEST_COOLDOWN_SECONDS`](#discord_test_cooldown_seconds) | No | `5` | Cooldown between webhook test calls for the same webhook. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored. |
| [`LOG_LEVEL`](#log_level) | No | `INFO` | Log level of the API, Celery worker and beat. All logs go to stdout. |
| [`LOG_FORMAT`](#log_format) | No | `text` | Log line format. `text` is readable in `docker compose logs`; `json` writes one JSON object per line for Loki, Graylog and similar. Both include the request ID. |
| [`PENNYPUSHER_PROFILE`](#pennypusher_profile) | No | `standard` | Deployment profile shown by `manage.py diagnostics`. compose.lite.yml sets `lite`. |
| [`BACKUP_DIR`](#backup_dir) | No | `backups/` next to config.yaml (`/data/backups` in Docker) | Folder for backup archives written by `manage.py backup`, the pre-migration backup and the scheduled backup. Mount it on storage you copy off the machine. |
| [`BACKUP_KEEP`](#backup_keep) | No | `7` | How many archives to keep in BACKUP_DIR. Older ones are deleted after each backup. |
| [`BACKUP_KEEP_DAYS`](#backup_keep_days) | No | `30` | Days to keep an archive in BACKUP_DIR. Older ones are deleted every day and after each backup, even the last one. `0` keeps them whatever their age. |
| [`AUDIT_KEEP_DAYS`](#audit_keep_days) | No | `365` | Days to keep the change history. Older entries are deleted every day. `0` keeps them all. |
| [`BACKUP_BEFORE_MIGRATE`](#backup_before_migrate) | No | `True` | The init service writes a backup before applying new migrations to existing data. |
| [`BACKUP_SCHEDULE_ENABLED`](#backup_schedule_enabled) | No | `False` | Celery beat writes a backup every day at BACKUP_HOUR. |
| [`BACKUP_HOUR`](#backup_hour) | No | `3` | Hour of the day (0-23, UTC) for the scheduled backup. |
| [`GUNICORN_WORKERS`](#gunicorn_workers) | No | `2` | Number of Gunicorn worker processes serving the API. |
| [`GUNICORN_TIMEOUT`](#gunicorn_timeout) | No | `60` | Seconds before Gunicorn restarts a worker stuck on one request. |
| [`CELERY_CONCURRENCY`](#celery_concurrency) | No | `2` | Number of Celery worker processes. Each one loads the whole application (about 100 MB). |
| [`PENNYPUSHER_LOG_LEVEL`](#pennypusher_log_level) | No | `info` | Default log level of the local server CLI. The `--log-level` flag takes precedence. |
| [`HOST`](#host) | No | `127.0.0.1` | Interface the bundled local server (Gunicorn / CLI) binds to. |
| [`PORT`](#port) | No | `8000` | Port the bundled local server (Gunicorn / CLI) listens on. |
| [`WORKERS`](#workers) | No | `2` | Number of Gunicorn workers started by `local/start_service.py`. |

## Core

### `SECRET_KEY`

Secret key used for cryptographic signing (sessions, CSRF, JWT signing). It is also the input of the key that encrypts database fields such as Plaid access tokens and Discord webhook URLs. `SECRET_KEY_FILE` may name a file holding the value instead (Docker secrets).

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | Generated once on first start and stored in the secrets file (see SECRETS_PATH) |
| Type | string |
| If omitted or invalid | There is no format validation. An environment value always wins over the secrets file. |

!!! danger "Sensitive value"
    Do not commit this value to source control or print it in logs.

!!! warning "Security"
    Leave it unset to use the generated value, or set your own long random value. Never change it without listing the old value in SECRET_KEY_FALLBACKS: a new key logs everyone out and makes encrypted fields unreadable. Never commit it.

```bash
SECRET_KEY=a-long-random-string-unique-to-your-deployment
```

### `SECRET_KEY_FALLBACKS`

Comma-separated previous SECRET_KEY values, still accepted for signatures and for decrypting encrypted fields while you rotate SECRET_KEY.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `Empty` |
| Type | string list |
| If omitted or invalid | Empty entries are ignored. |

!!! danger "Sensitive value"
    Do not commit this value to source control or print it in logs.

```bash
SECRET_KEY_FALLBACKS=previous-secret-key
```

### `SECRETS_PATH`

Path of the generated secrets file holding SECRET_KEY and FERNET_KEY. It is created once, with mode 0600, when neither value is set in the environment. Back it up together with the database.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `secrets.env` beside CONFIG_PATH (`/data/secrets.env` in Docker Compose) |
| Type | path |
| If omitted or invalid | The directory is created when missing. A file missing either key stops the start-up. |

```bash
SECRETS_PATH=/data/secrets.env
```

### `LOKSTEP_LICENSE_KEY`

LokSTEP license key for this installation. The lokstep-runtime package reads it directly, at start-up and while revalidating. It is needed only when the image was built with a policy that requires licensing (internet access to LokSTEP is then required).

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | None |
| Type | string |
| If omitted or invalid | The container refuses to start (exit code 3) when licensing is required and the key is missing, invalid or revoked. |

!!! danger "Sensitive value"
    Do not commit this value to source control or print it in logs.

!!! warning "Security"
    Treat the license key like a password; it is tied to your installation.

```bash
LOKSTEP_LICENSE_KEY=00000000-0000-4000-8000-000000000000
```

### `LICENSE_KEY`

Desktop and local builds only (the PennyPusher server CLI). Docker images use LOKSTEP_LICENSE_KEY.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | None |
| Type | string (UUID4) |
| If omitted or invalid | The desktop server CLI reports a license error. |

!!! danger "Sensitive value"
    Do not commit this value to source control or print it in logs.

!!! warning "Security"
    Treat the license key like a password.

```bash
LICENSE_KEY=00000000-0000-4000-8000-000000000000
```

### `DEBUG`

Enables Django debug mode. Also allows every CORS origin (see FRONTEND_URLS).

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `False` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

!!! warning "Security"
    Debug mode exposes stack traces and settings in error pages and disables CORS restrictions. Never enable it in production.

```bash
DEBUG=False
```

### `DJANGO_SETTINGS_MODULE`

Settings module Django loads. Only a small set of modules is supported.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `configuration.settings` |
| Type | string |
| Accepted values | `configuration.settings`, `configuration.local_settings`, `configuration.test_settings`, `configuration.disabled_ssl_settings` |
| If omitted or invalid | Use one of the supported modules. |

```bash
DJANGO_SETTINGS_MODULE=configuration.settings
```

### `CONFIG_PATH`

Path of the runtime configuration YAML file edited in the admin setup wizard at `/admin/setup/`. Docker Compose sets this to `/data/config.yaml` on a persistent volume.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `runtime/config.yaml` in the project directory |
| Type | file path |
| If omitted or invalid | An empty path or a path containing `..` fails the runtime configuration check. |

```bash
CONFIG_PATH=/data/config.yaml
```

### `FERNET_KEY`

Salt for the key that encrypts database fields (Plaid access tokens, Discord webhook URLs). The field key is derived from SECRET_KEY and this value. `FERNET_KEY_FILE` may name a file holding it.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | Generated once with SECRET_KEY in the secrets file. Installs that already set SECRET_KEY but not FERNET_KEY get the SECRET_KEY value, which keeps existing encrypted data readable. |
| Type | string |
| If omitted or invalid | There is no format validation. |

!!! danger "Sensitive value"
    Do not commit this value to source control or print it in logs.

!!! warning "Security"
    Keep it stable and back it up. Changing or losing it makes previously encrypted values undecryptable.

```bash
FERNET_KEY=a-long-random-string
```

## Database

### `LOCAL_DB`

Use a local SQLite database instead of MySQL/MariaDB.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `False` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable SQLite; anything else uses MySQL/MariaDB. |
| If omitted or invalid | Treated as false, so the MySQL `DB_*` variables are required. |

```bash
LOCAL_DB=False
```

### `SQLITE_PATH`

Path to the SQLite database file. Only used when LOCAL_DB is true. In Docker it must point at a writable volume such as `/data`: `/app` is read-only for the application user.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `db.sqlite3` in the project directory |
| Type | file path |
| Aliases | `DATABASE_PATH`, `DB_PATH` |
| If omitted or invalid | An unusable path makes migrations and database access fail. |

!!! warning "Security"
    Store the database on a persistent, access-controlled volume and back it up.

```bash
SQLITE_PATH=/data/db.sqlite3
```

### `DATABASE_PATH`

Alias for SQLITE_PATH read only by the local CLI (`pennypusher_server_cli.py`).

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | None |
| Type | file path |
| If omitted or invalid | Ignored when SQLITE_PATH is set. |

```bash
DATABASE_PATH=/data/db.sqlite3
```

### `DB_PATH`

Alias for SQLITE_PATH read only by the local CLI (`pennypusher_server_cli.py`).

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | None |
| Type | file path |
| If omitted or invalid | Ignored when SQLITE_PATH or DATABASE_PATH is set. |

```bash
DB_PATH=/data/db.sqlite3
```

### `DB_NAME`

MySQL/MariaDB database name.

| Property | Value |
| -------- | ----- |
| Required | Conditional (LOCAL_DB is not true) |
| Default | None |
| Type | string |
| If omitted or invalid | Django cannot connect to the database. |

```bash
DB_NAME=pennypusher
```

### `DB_USER`

MySQL/MariaDB user name.

| Property | Value |
| -------- | ----- |
| Required | Conditional (LOCAL_DB is not true) |
| Default | None |
| Type | string |
| If omitted or invalid | Django cannot connect to the database. |

```bash
DB_USER=client
```

### `DB_PASSWORD`

MySQL/MariaDB password.

| Property | Value |
| -------- | ----- |
| Required | Conditional (LOCAL_DB is not true) |
| Default | None |
| Type | string |
| If omitted or invalid | Django cannot connect to the database. |

!!! danger "Sensitive value"
    Do not commit this value to source control or print it in logs.

!!! warning "Security"
    Use a strong unique password and inject it from a secret store, not a committed file.

```bash
DB_PASSWORD=change-me
```

### `DB_HOST`

MySQL/MariaDB host name.

| Property | Value |
| -------- | ----- |
| Required | Conditional (LOCAL_DB is not true) |
| Default | None |
| Type | string |
| If omitted or invalid | Django cannot connect to the database. |

```bash
DB_HOST=database_container
```

### `DB_PORT`

MySQL/MariaDB port.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | The database driver default (3306) |
| Type | integer |
| If omitted or invalid | Django cannot connect to the database. |

```bash
DB_PORT=3306
```

### `DB_SSL_MODE`

Encryption of the connection to MySQL/MariaDB. `preferred` encrypts when the database offers it. `required` always encrypts and never falls back. `verify` also checks that the certificate is valid for `DB_HOST`. Use `verify` for a database outside your own network.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `verify` when `DB_SSL_CA` is set, otherwise `preferred` |
| Type | string |
| Accepted values | `preferred`, `required` or `verify` |
| If omitted or invalid | The service does not start. |

!!! warning "Security"
    With `preferred` nobody is told when a connection is not encrypted.

```bash
DB_SSL_MODE=verify
```

### `DB_SSL_CA`

Path, inside the container, of the certificate file (PEM) of the database provider, for `DB_SSL_MODE=verify`. Without it, the certificate has to come from a public certificate authority.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | None |
| Type | file path |
| If omitted or invalid | The service does not start. |

```bash
DB_SSL_CA=/run/secrets/database-ca.pem
```

## Network, CORS and CSRF

### `FRONTEND_URLS`

Comma-separated origins (scheme + host + port) of the web clients allowed to call the API. Used for CORS, CSRF trusted origins, allauth headless URLs (the first entry) and as the WebAuthn defaults. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | Conditional (Required in production when a browser client on another origin uses the API) |
| Default | `Empty list` |
| Type | comma-separated URL list |
| Aliases | `DJANGO_CORS_ALLOWED_ORIGINS` |
| If omitted or invalid | When empty and DEBUG is false, credentialed cross-origin browser requests fail CORS. |

!!! warning "Security"
    CORS credentials are enabled, so wildcards are never used when DEBUG is false. When DEBUG is true all origins are allowed.

```bash
FRONTEND_URLS=https://app.example.com
```

### `DJANGO_CORS_ALLOWED_ORIGINS`

Legacy alias for FRONTEND_URLS. Used only when FRONTEND_URLS is empty. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `Empty list` |
| Type | comma-separated URL list |
| If omitted or invalid | Ignored when FRONTEND_URLS is set. |

```bash
DJANGO_CORS_ALLOWED_ORIGINS=https://app.example.com
```

### `SERVER_URL`

Comma-separated public URL(s) of this API service. Added to CSRF trusted origins, used as a WebAuthn origin fallback and to pick the https protocol for social-login redirect URLs. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `Empty list` |
| Type | comma-separated URL list |
| Aliases | `SERVER_URLS` |
| If omitted or invalid | Empty values are simply ignored. |

```bash
SERVER_URL=https://api.example.com
```

### `SERVER_URLS`

Alias for SERVER_URL. Used only when SERVER_URL is empty. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `Empty list` |
| Type | comma-separated URL list |
| If omitted or invalid | Ignored when SERVER_URL is set. |

```bash
SERVER_URLS=https://api.example.com
```

### `SERVER_DOMAIN`

Host name used as the Domain attribute of the CSRF and JWT cookies, for sharing cookies across subdomains. A full URL is reduced to its host name. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | Empty (host-only cookies) |
| Type | host name |
| If omitted or invalid | Empty or unparsable values result in host-only cookies. |

```bash
SERVER_DOMAIN=api.example.com
```

### `DJANGO_CSRF_TRUSTED_ORIGINS`

Additional comma-separated origins trusted for CSRF checks. SERVER_URL and FRONTEND_URLS entries are always added automatically. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `Empty list` |
| Type | comma-separated URL list |
| If omitted or invalid | Empty values are ignored; malformed origins cause Django CSRF validation errors. |

!!! warning "Security"
    Only list origins you control; each one may submit state-changing requests.

```bash
DJANGO_CSRF_TRUSTED_ORIGINS=https://app.example.com,https://www.example.com
```

## Cookies and TLS

### `SSL_ENABLED`

Declares that users reach the service over HTTPS (TLS is terminated by a reverse proxy, never by Django). Turns on Secure session, CSRF and JWT cookies. It does not redirect or send HSTS. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | True when SERVER_URL starts with https://, otherwise False |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

!!! warning "Security"
    Enable it whenever the public URL is HTTPS. Plain HTTP on a LAN works, but browsers then refuse passkeys unless the host is localhost.

```bash
SSL_ENABLED=True
```

### `TRUSTED_PROXIES`

Comma-separated IP addresses or CIDR ranges of reverse proxies whose X-Forwarded-For, X-Forwarded-Proto and X-Forwarded-Host headers are believed. The client IP is the first address, reading X-Forwarded-For from the right, that is not in this list. Forwarded headers from any other peer are discarded.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | Loopback and private ranges (127/8, ::1, 10/8, 172.16/12, 192.168/16, fc00::/7) |
| Type | CIDR list |
| If omitted or invalid | Invalid entries are logged and ignored. |

!!! warning "Security"
    If your proxy reaches the API from a public address, add it here. If untrusted clients can reach the API from a private address directly, narrow this to the proxy addresses, or they can fake their IP.

```bash
TRUSTED_PROXIES=172.18.0.0/16
```

### `ALLOWED_HOSTS`

Extra comma-separated host names the API answers for, besides the host of the server URL, localhost and the compose service name. `*` accepts every host.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | Empty. Until a server URL is configured every host is accepted. |
| Type | string list |
| If omitted or invalid | Requests for other hosts get 400 Bad Request. |

```bash
ALLOWED_HOSTS=pennypusher.lan
```

### `HSTS_SECONDS`

Strict-Transport-Security max-age sent on HTTPS responses. 0 sends no header.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `0` |
| Type | integer |
| If omitted or invalid | A non-numeric value raises an error when the process starts. |

!!! warning "Security"
    Only enable once HTTPS works everywhere for this host; browsers remember the policy.

```bash
HSTS_SECONDS=31536000
```

### `HSTS_INCLUDE_SUBDOMAINS`

Adds includeSubDomains to the HSTS header (needs HSTS_SECONDS).

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `False` |
| Type | boolean |
| If omitted or invalid | Any value outside `true`, `1`, `yes` is treated as false. |

!!! warning "Security"
    Forces HTTPS on every subdomain of this host, including other services you run there.

```bash
HSTS_INCLUDE_SUBDOMAINS=False
```

### `HSTS_PRELOAD`

Adds preload to the HSTS header (needs HSTS_SECONDS and HSTS_INCLUDE_SUBDOMAINS).

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `False` |
| Type | boolean |
| If omitted or invalid | Any value outside `true`, `1`, `yes` is treated as false. |

!!! warning "Security"
    Preloading is hard to undo. Self-hosted installs rarely want it.

```bash
HSTS_PRELOAD=False
```

### `DJANGO_SECURE_SSL_REDIRECT`

Makes Django redirect plain HTTP requests to HTTPS. Normally the reverse proxy in front does this, so leave it off. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `False` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; any other non-empty value disables it. |
| Aliases | `SECURE_SSL_REDIRECT` |
| If omitted or invalid | Empty means off. |

```bash
DJANGO_SECURE_SSL_REDIRECT=False
```

### `SECURE_SSL_REDIRECT`

Alias for DJANGO_SECURE_SSL_REDIRECT, read only when that variable is unset. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `False` |
| Type | boolean |
| If omitted or invalid | Ignored when DJANGO_SECURE_SSL_REDIRECT is set. |

```bash
SECURE_SSL_REDIRECT=False
```

### `COOKIE_SAMESITE`

SameSite attribute for the session, CSRF and JWT cookies. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `Lax` |
| Type | string |
| Accepted values | `Lax`, `Strict`, `None` (case-insensitive). `false`, `0` and `no` are aliases for `None`. |
| If omitted or invalid | Unrecognized values fall back to `Lax`. |

!!! warning "Security"
    `None` allows cross-site cookies and requires HTTPS; it is automatically downgraded to `Lax` when SSL_ENABLED is false.

```bash
COOKIE_SAMESITE=Lax
```

## Static and media files

### `STATIC_URL`

URL prefix for static files. A bare host name (for example a CDN host) is turned into an https URL and a trailing slash is always added. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `static/` |
| Type | URL or path prefix |
| If omitted or invalid | An empty value falls back to the default. |

```bash
STATIC_URL=https://cdn.example.com/static/
```

### `MEDIA_URL`

URL prefix for uploaded media files. Normalized the same way as STATIC_URL. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `/media/` |
| Type | URL or path prefix |
| If omitted or invalid | An empty value falls back to the default. |

```bash
MEDIA_URL=/media/
```

### `MEDIA_ROOT`

Directory where uploaded files (such as receipts) are stored when DOCUMENT_STORAGE_BACKEND is `local` (the default). Ignored for object storage when backend is `s3`.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `media/` in the project directory |
| Type | directory path |
| If omitted or invalid | Uploads fail when the directory is not writable. |

!!! warning "Security"
    Do not serve this directory with script execution enabled.

```bash
MEDIA_ROOT=/data/media
```

### `MAX_FILE_SIZE`

Maximum receipt upload size in bytes. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | 1048576 (1 MiB) |
| Type | integer (bytes) |
| If omitted or invalid | A non-integer value raises an error at startup and the service does not start. |

```bash
MAX_FILE_SIZE=1048576
```

### `DOCUMENT_STORAGE_BACKEND`

Where uploaded documents (receipts, invoices, etc.) are stored. `local` writes under MEDIA_ROOT. `s3` uses an S3-compatible object store (Cloudflare R2, MinIO, AWS S3, and similar). Switching backends does not migrate existing files. A value saved in the admin setup wizard at `/admin/setup/` takes precedence, and a warning is logged when the two differ. This variable applies while `config.yaml` does not set the value or leaves it empty. Saving the wizard writes every value it shows, so check the Files section there before saving.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `local` |
| Type | string |
| Accepted values | `local`, `s3` (case-insensitive). Unrecognized values fall back to `local`. |
| If omitted or invalid | Unrecognized values fall back to `local`. |

```bash
DOCUMENT_STORAGE_BACKEND=local
```

### `DOCUMENT_S3_BUCKET`

S3 bucket name used when DOCUMENT_STORAGE_BACKEND is `s3`. A value saved in the admin setup wizard at `/admin/setup/` takes precedence, and a warning is logged when the two differ. This variable applies while `config.yaml` does not set the value or leaves it empty. Saving the wizard writes every value it shows, so check the Files section there before saving.

| Property | Value |
| -------- | ----- |
| Required | Conditional (Required when DOCUMENT_STORAGE_BACKEND is `s3`.) |
| Default | `Empty` |
| Type | string |
| If omitted or invalid | When backend is `s3` and the bucket is empty, startup raises ImproperlyConfigured. |

```bash
DOCUMENT_S3_BUCKET=pennypusher-documents
```

### `DOCUMENT_S3_ENDPOINT_URL`

Custom S3 API endpoint URL for S3-compatible providers. Required for Cloudflare R2 and typical MinIO / homelab setups. Leave empty for AWS S3. A value saved in the admin setup wizard at `/admin/setup/` takes precedence, and a warning is logged when the two differ. This variable applies while `config.yaml` does not set the value or leaves it empty. Saving the wizard writes every value it shows, so check the Files section there before saving.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | Empty (AWS S3 default endpoint) |
| Type | URL |
| If omitted or invalid | An empty value uses the AWS default endpoint. |

```bash
DOCUMENT_S3_ENDPOINT_URL=https://<accountid>.r2.cloudflarestorage.com
```

### `DOCUMENT_S3_REGION`

S3 region name (for example `auto` for Cloudflare R2, or `us-east-1` for AWS). A value saved in the admin setup wizard at `/admin/setup/` takes precedence, and a warning is logged when the two differ. This variable applies while `config.yaml` does not set the value or leaves it empty. Saving the wizard writes every value it shows, so check the Files section there before saving.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `Empty` |
| Type | string |
| If omitted or invalid | An empty value lets boto3 use its default region resolution. |

```bash
DOCUMENT_S3_REGION=auto
```

### `DOCUMENT_S3_ADDRESSING_STYLE`

Optional boto3 S3 addressing style. Use `path` for many MinIO and other homelab endpoints. A value saved in the admin setup wizard at `/admin/setup/` takes precedence, and a warning is logged when the two differ. This variable applies while `config.yaml` does not set the value or leaves it empty. Saving the wizard writes every value it shows, so check the Files section there before saving.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | Empty (boto3 default) |
| Type | string |
| Accepted values | `path`, `virtual`, or empty |
| If omitted or invalid | An empty value uses the boto3 / django-storages default. |

```bash
DOCUMENT_S3_ADDRESSING_STYLE=path
```

### `DOCUMENT_S3_ACCESS_KEY_ID`

Access key ID for the S3-compatible store. Env-only (never stored in config.yaml). May be omitted when using AWS IAM instance/role credentials.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `Empty` |
| Type | string |
| If omitted or invalid | Start-up logs a warning when only one key is set, or when neither is and a custom endpoint is. Document requests then answer 503. |

!!! danger "Sensitive value"
    Do not commit this value to source control or print it in logs.

!!! warning "Security"
    Treat like a password. Prefer a secret store in production.

```bash
DOCUMENT_S3_ACCESS_KEY_ID=AKIA...
```

### `DOCUMENT_S3_SECRET_ACCESS_KEY`

Secret access key for the S3-compatible store. Env-only (never stored in config.yaml). May be omitted when using AWS IAM instance/role credentials.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `Empty` |
| Type | string |
| If omitted or invalid | Start-up logs a warning when only one key is set, or when neither is and a custom endpoint is. Document requests then answer 503. |

!!! danger "Sensitive value"
    Do not commit this value to source control or print it in logs.

!!! warning "Security"
    Treat like a password. Prefer a secret store in production.

```bash
DOCUMENT_S3_SECRET_ACCESS_KEY=
```

## Authentication and two-factor

### `LOGIN_RATE_LIMIT`

Password login attempts allowed per client IP on the token endpoints, as a DRF rate.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `10/min` |
| Type | string (rate) |
| If omitted or invalid | An invalid rate raises an error on the first login request. |

```bash
LOGIN_RATE_LIMIT=10/min
```

### `LOGIN_USERNAME_RATE_LIMIT`

Password login attempts allowed per username on the token endpoints, as a DRF rate.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `20/hour` |
| Type | string (rate) |
| If omitted or invalid | An invalid rate raises an error on the first login request. |

```bash
LOGIN_USERNAME_RATE_LIMIT=20/hour
```

### `ALLOW_PUBLIC_REGISTRATION`

Allow anyone who can reach the service to register a new user. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `False` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Treated as false. |

!!! warning "Security"
    Enable only for deployments that intentionally accept new sign-ups.

```bash
ALLOW_PUBLIC_REGISTRATION=False
```

### `JWT_ACCESS_TOKEN_LIFETIME_MINUTES`

Access token lifetime in minutes. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `30` |
| Type | positive integer |
| If omitted or invalid | Missing, non-numeric or non-positive values fall back to the default. |

```bash
JWT_ACCESS_TOKEN_LIFETIME_MINUTES=30
```

### `JWT_REFRESH_TOKEN_LIFETIME_DAYS`

Refresh token lifetime in days. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `1` |
| Type | positive integer |
| If omitted or invalid | Missing, non-numeric or non-positive values fall back to the default. |

```bash
JWT_REFRESH_TOKEN_LIFETIME_DAYS=1
```

### `ADMIN_USERNAME`

Username of the first administrator, created by `init` when no superuser exists. Use with ADMIN_PASSWORD for unattended installs. Without both, `init` prints a one-time claim link instead.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | Empty (claim the administrator through the link printed by `init`) |
| Type | string |
| If omitted or invalid | Ignored once any superuser exists. |

```bash
ADMIN_USERNAME=owner
```

### `ADMIN_PASSWORD`

Password of the first administrator (see ADMIN_USERNAME). `ADMIN_PASSWORD_FILE` may name a file holding it instead (Docker secrets).

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `Empty` |
| Type | string |
| If omitted or invalid | Ignored once any superuser exists. Not checked against the password validators. |

!!! danger "Sensitive value"
    Do not commit this value to source control or print it in logs.

!!! warning "Security"
    Remove it from the environment after the first start; it is only read while no superuser exists.

```bash
ADMIN_PASSWORD=a-long-unique-password
```

### `ADMIN_EMAIL`

Email address of the first administrator created from ADMIN_USERNAME/ADMIN_PASSWORD.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `Empty` |
| Type | string |
| If omitted or invalid | Ignored once any superuser exists. |

```bash
ADMIN_EMAIL=owner@example.com
```

### `ADMIN_2FA_REQUIRED`

Require two-factor authentication for Django admin users. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `True` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

!!! warning "Security"
    Keep enabled in production, especially because the default admin account is well known.

```bash
ADMIN_2FA_REQUIRED=True
```

### `LOKDOWN_TOTP_ENABLED`

Enable TOTP (authenticator app) enrollment and login, with backup codes. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `True` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

```bash
LOKDOWN_TOTP_ENABLED=True
```

### `LOKDOWN_PASSKEY_ENABLED`

Enable WebAuthn passkey enrollment and login, with backup codes. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `True` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

```bash
LOKDOWN_PASSKEY_ENABLED=True
```

### `LOKDOWN_SECURITY_CHANGE_REQUIRES_2FA`

Users with two-factor confirm it again (`POST /api/auth/confirm`) before they turn it off, remove a passkey or add another method. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `True` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

!!! warning "Security"
    Turning it off weakens account security. Use it only while older clients update.

```bash
LOKDOWN_SECURITY_CHANGE_REQUIRES_2FA=True
```

### `LOKDOWN_REVOKE_SESSIONS_ON_CREDENTIAL_CHANGE`

Sign out a user's other devices when their password changes, and all of them on a password or two-factor reset. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `True` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

```bash
LOKDOWN_REVOKE_SESSIONS_ON_CREDENTIAL_CHANGE=True
```

### `LOKDOWN_REMEMBER_DEVICE_DAYS`

Days a device can skip the two-factor step after the user chooses to remember it, from 0 to 90. The password is always needed. `0` turns it off. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `30` |
| Type | integer (days) |
| If omitted or invalid | Values that are not whole numbers from 0 to 90 fall back to the default. |

```bash
LOKDOWN_REMEMBER_DEVICE_DAYS=30
```

### `LOKDOWN_DEVICE_KEY_ENABLED`

Let users save their phone in the app and sign in there with a face or fingerprint, without the password or second factor. It ends after `LOKDOWN_REMEMBER_DEVICE_DAYS` without use. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `True` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

```bash
LOKDOWN_DEVICE_KEY_ENABLED=True
```

### `LOKDOWN_DEVICE_KEY_ALLOW_STAFF`

Let admin users do the same while `ADMIN_2FA_REQUIRED` is on. Django admin keeps asking for the password and two-factor. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `True` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

```bash
LOKDOWN_DEVICE_KEY_ALLOW_STAFF=True
```

### `LOKDOWN_DEVICE_APPROVAL_ENABLED`

Let users sign in on a new device with a QR or short code that they approve on a device already signed in, or by scanning a code that the web app shows. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `False` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

```bash
LOKDOWN_DEVICE_APPROVAL_ENABLED=False
```

### `LOKDOWN_DEVICE_APPROVAL_REQUIRE_VERIFICATION`

Approving a new device needs a fresh two-factor check, or the password for users without two-factor. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `True` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

!!! warning "Security"
    Without it, a stolen access token is enough to add a device.

```bash
LOKDOWN_DEVICE_APPROVAL_REQUIRE_VERIFICATION=True
```

### `LOKDOWN_DEVICE_APPROVAL_URL`

Page the device approval QR code opens. The code is added as `?code=`, or in place of `{code}`. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | Empty: the QR code holds only the code |
| Type | URL |
| If omitted or invalid | Not validated; the QR code opens whatever is set. |

```bash
LOKDOWN_DEVICE_APPROVAL_URL=https://app.example.com/approve
```

### `LOKDOWN_SOCIALAUTH_ENABLED`

Enable signing in with other accounts (Google, GitHub, Microsoft, Apple, GitLab, Discord, OpenID Connect). Set each one up in the app: Settings → Providers. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `True` |
| Type | boolean |
| Accepted values | `true`, `1`, `yes` (case-insensitive) enable it; anything else disables it. |
| If omitted or invalid | Any value outside the accepted truthy list is treated as false. |

```bash
LOKDOWN_SOCIALAUTH_ENABLED=True
```

### `WEBAUTHN_RP_ID`

WebAuthn relying party ID: the registrable domain passkeys are bound to. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | Host name of the first FRONTEND_URLS entry, otherwise `localhost` |
| Type | host name |
| If omitted or invalid | Passkey registration and login fail when it does not match the browser origin. |

!!! warning "Security"
    Passkeys are bound to this value; changing it invalidates existing passkeys.

```bash
WEBAUTHN_RP_ID=example.com
```

### `WEBAUTHN_RP_NAME`

Display name shown to users during passkey prompts. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `PennyPusher` |
| Type | string |
| If omitted or invalid | No validation; an empty string is used as-is. |

```bash
WEBAUTHN_RP_NAME=PennyPusher
```

### `WEBAUTHN_ORIGINS`

Comma-separated origins allowed to perform WebAuthn ceremonies. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | WEBAUTHN_ORIGIN, then FRONTEND_URLS, then SERVER_URL |
| Type | comma-separated URL list |
| If omitted or invalid | Passkey login fails when the browser origin is not listed. |

```bash
WEBAUTHN_ORIGINS=https://app.example.com
```

### `WEBAUTHN_ORIGIN`

Single WebAuthn origin (comma-separated values are also accepted). Used when WEBAUTHN_ORIGINS is unset. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | First entry of WEBAUTHN_ORIGINS, otherwise empty |
| Type | URL |
| If omitted or invalid | Passkey login fails when the browser origin does not match. |

```bash
WEBAUTHN_ORIGIN=https://app.example.com
```

## Data limits

### `MAX_HISTORY_VALUE_DAYS`

Maximum number of days of historical data returned by history endpoints. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `90` |
| Type | integer (days) |
| If omitted or invalid | Non-numeric values fall back to the default. |

```bash
MAX_HISTORY_VALUE_DAYS=90
```

### `MAX_QUERY_PAGE_SIZE`

Maximum page size for paginated list endpoints. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `90` |
| Type | integer |
| If omitted or invalid | Non-numeric values fall back to the default. |

```bash
MAX_QUERY_PAGE_SIZE=90
```

## Background tasks and Discord

### `REDIS_HOST`

Redis URL used as the Celery broker and result backend. Despite the name it must be a full URL. Setting it enables auto-pay scheduled tasks and Discord notifications; leaving it unset disables both.

| Property | Value |
| -------- | ----- |
| Required | Conditional (Required for auto-pay and Discord notifications) |
| Default | Unset (features disabled); Celery uses `redis://localhost:6379/0` if it is started anyway |
| Type | URL |
| If omitted or invalid | Celery workers cannot connect to the broker. |

!!! warning "Security"
    Do not expose Redis publicly; use a password in the URL when it is reachable by others.

```bash
REDIS_HOST=redis://redis_container:6379/0
```

### `AUTO_PAY_CATCH_UP_LIMIT`

How many missed periods auto-pay catches up per bill or subscription after downtime. An item further behind is left unpaid, and its owner is notified to settle it by hand.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `3` |
| Type | integer |
| If omitted or invalid | Falls back to 3. |

```bash
AUTO_PAY_CATCH_UP_LIMIT=3
```

### `DISCORD_TEST_THROTTLE_RATE`

Per-user throttle for the Discord webhook test endpoint, in DRF rate format. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `5/min` |
| Type | string (`number/period`) |
| Accepted values | DRF throttle rates such as `5/min`, `100/hour`, `1000/day`. |
| If omitted or invalid | A malformed rate raises a configuration error when the endpoint is called. |

```bash
DISCORD_TEST_THROTTLE_RATE=5/min
```

### `DISCORD_TEST_COOLDOWN_SECONDS`

Cooldown between webhook test calls for the same webhook. Until `config.yaml` exists, a non-empty value is copied to the matching `LOKCONFIG_` name and shown in the admin setup wizard at `/admin/setup/`. After the wizard saves, the YAML file wins and this variable is ignored.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `5` |
| Type | integer (seconds) |
| If omitted or invalid | Non-numeric values fall back to the default. |

```bash
DISCORD_TEST_COOLDOWN_SECONDS=5
```

## Logging and operations

### `LOG_LEVEL`

Log level of the API, Celery worker and beat. All logs go to stdout.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `INFO` |
| Type | string |
| Accepted values | `DEBUG`, `INFO`, `WARNING`, `ERROR` |
| If omitted or invalid | An unknown level stops the process at start-up. |

```bash
LOG_LEVEL=INFO
```

### `LOG_FORMAT`

Log line format. `text` is readable in `docker compose logs`; `json` writes one JSON object per line for Loki, Graylog and similar. Both include the request ID.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `text` |
| Type | string |
| Accepted values | `text`, `json` |
| If omitted or invalid | Anything other than `json` is treated as `text`. |

```bash
LOG_FORMAT=text
```

### `PENNYPUSHER_PROFILE`

Deployment profile shown by `manage.py diagnostics`. compose.lite.yml sets `lite`.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `standard` |
| Type | string |
| Accepted values | `standard`, `lite` |
| If omitted or invalid | Only shown in diagnostics output. |

```bash
PENNYPUSHER_PROFILE=standard
```

### `BACKUP_DIR`

Folder for backup archives written by `manage.py backup`, the pre-migration backup and the scheduled backup. Mount it on storage you copy off the machine.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `backups/` next to config.yaml (`/data/backups` in Docker) |
| Type | path |
| If omitted or invalid | The backup fails if the folder cannot be created or written. |

!!! warning "Security"
    Archives contain decrypted bank tokens and the secret keys. Keep them private.

```bash
BACKUP_DIR=/data/backups
```

### `BACKUP_KEEP`

How many archives to keep in BACKUP_DIR. Older ones are deleted after each backup.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `7` |
| Type | integer |
| If omitted or invalid | Falls back to 7. |

```bash
BACKUP_KEEP=7
```

### `BACKUP_KEEP_DAYS`

Days to keep an archive in BACKUP_DIR. Older ones are deleted every day and after each backup, even the last one. `0` keeps them whatever their age.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `30` |
| Type | integer |
| If omitted or invalid | Falls back to 30. |

!!! warning "Security"
    An archive still holds data and bank tokens that were deleted after it was made.

```bash
BACKUP_KEEP_DAYS=30
```

### `AUDIT_KEEP_DAYS`

Days to keep the change history. Older entries are deleted every day. `0` keeps them all.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `365` |
| Type | integer |
| If omitted or invalid | Falls back to 365. |

```bash
AUDIT_KEEP_DAYS=365
```

### `BACKUP_BEFORE_MIGRATE`

The init service writes a backup before applying new migrations to existing data.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `True` |
| Type | boolean |
| If omitted or invalid | `false`, `0` or `no` turn it off; anything else keeps it on. |

```bash
BACKUP_BEFORE_MIGRATE=True
```

### `BACKUP_SCHEDULE_ENABLED`

Celery beat writes a backup every day at BACKUP_HOUR.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `False` |
| Type | boolean |
| If omitted or invalid | Any value outside `true`, `1`, `yes` is treated as false. |

```bash
BACKUP_SCHEDULE_ENABLED=True
```

### `BACKUP_HOUR`

Hour of the day (0-23, UTC) for the scheduled backup.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `3` |
| Type | integer |
| If omitted or invalid | Falls back to 3. |

```bash
BACKUP_HOUR=3
```

### `GUNICORN_WORKERS`

Number of Gunicorn worker processes serving the API.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `2` |
| Type | integer |
| If omitted or invalid | Gunicorn refuses to start. |

```bash
GUNICORN_WORKERS=2
```

### `GUNICORN_TIMEOUT`

Seconds before Gunicorn restarts a worker stuck on one request.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `60` |
| Type | integer |
| If omitted or invalid | Gunicorn refuses to start. |

```bash
GUNICORN_TIMEOUT=60
```

### `CELERY_CONCURRENCY`

Number of Celery worker processes. Each one loads the whole application (about 100 MB).

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `2` |
| Type | integer |
| If omitted or invalid | The worker refuses to start. |

```bash
CELERY_CONCURRENCY=2
```

## Local server and CLI

### `PENNYPUSHER_LOG_LEVEL`

Default log level of the local server CLI. The `--log-level` flag takes precedence.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `info` |
| Type | string |
| Accepted values | `debug`, `info`, `warn`, `error` |
| If omitted or invalid | An unrecognized value makes the CLI exit with an argument error. |

```bash
PENNYPUSHER_LOG_LEVEL=info
```

### `HOST`

Interface the bundled local server (Gunicorn / CLI) binds to.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `127.0.0.1` |
| Type | host / IP address |
| If omitted or invalid | The server fails to bind. |

!!! warning "Security"
    Binding to 0.0.0.0 exposes the service to the network; put it behind a TLS proxy.

```bash
HOST=127.0.0.1
```

### `PORT`

Port the bundled local server (Gunicorn / CLI) listens on.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `8000` |
| Type | integer |
| If omitted or invalid | A non-integer value stops `local/start_service.py` with an error; the CLI ignores non-digits. |

```bash
PORT=8000
```

### `WORKERS`

Number of Gunicorn workers started by `local/start_service.py`.

| Property | Value |
| -------- | ----- |
| Required | No |
| Default | `2` |
| Type | integer |
| If omitted or invalid | A non-integer value stops `local/start_service.py` with an error. |

```bash
WORKERS=2
```

## Web client container

The web client image, `ghcr.io/loknuslabs/pennypusher-web-client`, is a separate container and reads one variable of its own. The API never reads it. See [Docker](../../../install/docker-compose.md).

### `PENNYPUSHER_API_URL`

The API base URL when the web client and the API are on different origins, for example `https://api.example.com`. The container writes it into `/config.js` when it starts. Leave it unset when a reverse proxy serves the API at `/api` on the web client's own origin: the web client finds it there. Also add the web client's origin to Web app addresses (`FRONTEND_URLS`) when the origins differ.

| Property | Value |
| -------- | ----- |
| Required | No (web container only) |
| Default | (unset) |
| Type | URL |
| If omitted or invalid | The web client tries `/api` on its own origin, then asks for a server URL on the sign-in screen. |

```bash
PENNYPUSHER_API_URL=https://api.example.com
```

## Removed or unsupported variables

These names appear in older documentation or example files but are **not read** by the service. Setting them has no effect.

| Variable | Note |
| -------- | ---- |
| `DJANGO_USE_SECURE_COOKIES` | Replaced by `SSL_ENABLED`. |
| `DJANGO_CSRF_COOKIE_DOMAIN` | Replaced by `SERVER_DOMAIN`. |
| `DJANGO_JWT_COOKIE_DOMAIN` | Replaced by `SERVER_DOMAIN`. |
| `DJANGO_CSRF_COOKIE_SAMESITE` | Replaced by `COOKIE_SAMESITE`. |
| `DJANGO_JWT_COOKIE_SAMESITE` | Replaced by `COOKIE_SAMESITE`. |
| `REDIS_URL` | Replaced by `REDIS_HOST`, which takes a full Redis URL. |
| `BACKUP_CODE_RATE_LIMIT` | Fixed in code (10); not configurable through the environment. |
| `TWOFA_SESSION_TIMEOUT` | Fixed in code (10 minutes); not configurable through the environment. |
| `BACKUP_CODES_COUNT` | Fixed in code (8); not configurable through the environment. |
| `BACKUP_CODE_LENGTH` | Fixed in code (10); not configurable through the environment. |
| `USE_BASIC_AUTH` | Not read by the service; remove it. |
| `PLAID_CLIENT_ID` | Entered in the app since 2.49.0: Settings → Providers. |
| `PLAID_SECRET` | Entered in the app since 2.49.0: Settings → Providers. |
| `PLAID_ENV` | Entered in the app since 2.49.0: Settings → Providers. |
| `PLAID_DAILY_CALL_LIMIT` | Entered in the app since 2.49.0: Settings → Providers. |
| `PLAID_BALANCE_CACHE_TTL` | Entered in the app since 2.49.0: Settings → Providers. |
| `SNAPTRADE_CLIENT_ID` | Entered in the app since 2.49.0: Settings → Providers. |
| `SNAPTRADE_CONSUMER_KEY` | Entered in the app since 2.49.0: Settings → Providers. |
| `RENTCAST_API_KEY` | Entered in the app since 2.49.0: Settings → Providers. |
| `ETHERSCAN_API_KEY` | Entered in the app since 2.49.0: Settings → Providers. |
| `COINGECKO_API_KEY` | Entered in the app since 2.49.0: Settings → Providers. |
| `MEMPOOL_URL` | Entered in the app since 2.49.0: Settings → Providers. |
| `BLOCKSCOUT_URL` | Entered in the app since 2.49.0: Settings → Providers. |
| `SOLANA_RPC_URL` | Entered in the app since 2.49.0: Settings → Providers. |
| `CRYPTO_PRICE_PROVIDER` | Not read since 2.49.0; prices come from CoinGecko. |
| `PUSHER_ALL_DATA_MAX_DAYS` | Not read by the service; use `MAX_HISTORY_VALUE_DAYS`. |
