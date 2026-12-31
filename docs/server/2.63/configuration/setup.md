# Initial setup

The first start does not serve the API. Setup is finished once, in the web app or in the Django admin wizard at
`/admin/setup/`. Both have the same settings and write `config.yaml`. After the file exists, it is the source of truth
for operator settings.

Secrets and infrastructure stay in the environment. They are never fields in the wizard:

| Stays in the environment | Examples |
| ------------------------ | -------- |
| Signing and license | `SECRET_KEY`, `LOKSTEP_LICENSE_KEY`, `DEBUG` |
| Database | `LOCAL_DB`, `SQLITE_PATH`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DB_HOST`, `DB_PORT` |
| Background work | `REDIS_HOST` |
| Encryption | `FERNET_KEY` |
| Deployment paths | `MEDIA_ROOT`, `CONFIG_PATH` |

Set those before the first start. The [Environment Variables](environment-variables.md) reference lists every
name. Copy [`.env.example`](https://github.com/loknuslabs/pennypusher/blob/main/compose/.env.example) as a
starting point.

## What the wizard stores

The wizard groups the settings that used to be read only from the environment:

| Step | Settings |
| ---- | -------- |
| Addresses | Web app addresses, server addresses, shared sign-in domain, other trusted websites |
| Security | Secure connection (HTTPS), sending visitors to HTTPS, sign-in protection |
| Files | Address of page styles and of uploaded files, maximum upload size, document storage |
| Sign-in | Who can create an account, two-factor sign-in for administrators, authenticator app, passkeys, remembered devices, sign in from another device, AI assistant access, how long people stay signed in, sign in with Google, GitHub and others |
| Limits | History length, rows per page |
| Discord | Test limit, wait between tests |

A saved change takes effect when the API, worker, and beat restart, never before.

Provider keys (Plaid, SnapTrade, Google sign-in and so on) are not in the wizard. After setup, enter them in the web app
under **Settings → Server → Providers**. See [Integrations](integrations.md#provider-keys).

List fields, such as web app addresses, are one value per line.

## Where the file is stored

| How you run it | Path |
| -------------- | ---- |
| Docker Compose | `/data/config.yaml` on the `config_data` volume, mounted on `init`, `api`, `worker`, and `beat` |
| From source, or any run that does not set `CONFIG_PATH` | `runtime/config.yaml` in the project directory |

`runtime/` is gitignored. In production, set `CONFIG_PATH` to a path outside the application directory.
Compose already sets `CONFIG_PATH=/data/config.yaml`. `python manage.py check --deploy` warns with
`lokconfig.W003` when the file is still inside the project tree.

Back up `config.yaml` with the database. If the file is removed, the service returns to first-run setup and
the API answers **409** until the wizard is saved again.

## Set up in the web app

This needs the web app 3.29.0 or later, and `FRONTEND_URLS` with its address set before the first start. Without that
address the server refuses the browser's requests (CORS), so use the server's own pages below.

1. Open the link that `init` prints (`docker compose logs init`), `https://<your-web-app>/setup#token=...`.
2. Create the administrator. If one exists already, for example from `ADMIN_USERNAME`, open the web app and select
   **Sign in as administrator** instead. An account with two-factor authentication has to use `/admin/setup/`.
3. Go through the settings, or keep the values shown, and check them.
4. Select **Finish setup**. The server creates the administrator, writes `config.yaml` and restarts. The web app waits
   for it and then shows the sign-in screen.

Nothing is saved before the last step. If a value is wrong, nothing is saved either, and the web app shows which one. It
also refuses values that would shut the web app out, such as web app addresses without its own.

Setup can't be opened again in the web app, and the one-time link stops working. Change the settings later under
**Settings → Server settings**, or at `/admin/setup/`.

## Set up on the server's own pages

1. Set the environment values from the table above and start the service. [Docker Compose](../../../install/docker-compose.md)
   runs migrations in `init` before the API starts. A source install runs `python manage.py migrate` yourself.
2. Create the administrator with the one-time `/admin/claim/` link that `init` prints (`docker compose logs init`), or
   set `ADMIN_USERNAME` and `ADMIN_PASSWORD` before the first start. See [Quick Start](../../../install/first-run.md).

3. When admin two-factor is required (the default), enrollment continues at `/admin/2fa/`. That path stays
   open during setup.
4. Open `/admin/setup/`, go through the groups, and open **Review setup**. The review lists any settings that
   wait for a restart. **Complete setup** writes `config.yaml`.
5. If the confirmation page says a restart is required, select **Restart application** and confirm. See
   [Restart from the admin](#restart-from-the-admin).

The API, Swagger UI, and every other non-admin route stay closed until that save. They respond with **409**
and this body:

```json
{"code": "setup_incomplete", "message": "Initial setup must be completed before the application can be used."}
```

Other `/admin/` pages redirect to the wizard. `/admin/login/`, `/admin/logout/`, and `/admin/2fa/` stay open,
so the container health check (a request to `/admin/login/`) stays healthy while setup is unfinished.

## Existing environment variables

If `FRONTEND_URLS`, `SERVER_URL`, `SSL_ENABLED`, and the other operator variables are already set, leave them
in place for the first start. While `config.yaml` is absent, each non-empty value is copied into the wizard
as its default. Comma-separated URL lists become one entry per line.

An explicit `LOKCONFIG_` variable with the same meaning wins over the older name. You do not need to set
those names yourself. The service fills them in.

Saving the wizard writes the values you confirm, including any edits. Later starts ignore both the original
variables and the `LOKCONFIG_` copies. Change those settings by opening `/admin/setup/` again, not by editing
the environment and restarting.

The file is not written at startup. The service keeps the seeded values in memory and still requires the
wizard save.

## Change settings later

In the web app (3.29.0 or later), server admins open **Settings → Server settings**. Saving there checks the changes,
refuses values that would shut that page out, and restarts the API, the worker, and beat. People can't use the server
for a few seconds. An admin with two-factor authentication confirms it first.

Or sign in as a superuser and open `/admin/setup/` again. Saving replaces the stored configuration.
The changes take effect after a [restart](#restart-from-the-admin).

The same page can export the YAML file and import a `.yaml` file. Import still has to be saved.

## Restart from the admin

**Restart application** on `/admin/setup/` restarts the API, the worker, and beat, so every saved setting takes
effect. Saving on that page alone never restarts anything. The page lists the processes it is still waiting for. Reload it to
check again.

- The API reloads its Gunicorn workers. The worker finishes its current tasks and exits, and beat exits.
  Something must then start them again: both Compose files do this with `restart: unless-stopped`, and
  Kubernetes does it by default.
- All processes must share the directory that holds `config.yaml` (`/data` in the images). The request is
  recorded there.
- In the lite stack the whole container restarts, and the page can keep waiting for beat for about 30 seconds
  after everything is back.
- A source install without a process supervisor stops and has to be started by hand.

To restart from the command line instead:

```bash
docker compose restart api worker beat
```
