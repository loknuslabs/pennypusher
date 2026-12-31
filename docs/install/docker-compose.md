# Docker Compose

Use this if you'd rather set things up yourself than run the [install script](first-run.md). The script uses the same files.

## 1. Choose a file

| File | Database | For |
| --- | --- | --- |
| [compose.sqlite.yml](https://github.com/loknuslabs/pennypusher/blob/main/compose/compose.sqlite.yml) | SQLite, one file | A Raspberry Pi or a small computer |
| [compose.mariadb.yml](https://github.com/loknuslabs/pennypusher/blob/main/compose/compose.mariadb.yml) | MariaDB, next to PennyPusher | A normal computer or home server |
| [compose.external.yml](https://github.com/loknuslabs/pennypusher/blob/main/compose/compose.external.yml) | MariaDB or MySQL somewhere else | A [database you already have](database.md) |

```bash
mkdir pennypusher && cd pennypusher
base=https://raw.githubusercontent.com/loknuslabs/pennypusher/main/compose
curl -fsSL $base/compose.sqlite.yml -o compose.yml
curl -fsSLO $base/nginx.conf.template
curl -fsSL $base/.env.example -o .env
chmod 600 .env
```

## 2. Fill in `.env`

You need at least:

- `LOKSTEP_LICENSE_KEY`: your [license key](../account/license.md)
- `SERVER_IMAGE_TAG` and `WEB_IMAGE_TAG`: [two versions that go together](../reference/versions.md)
- `DB_PASSWORD`, unless you use SQLite. Make one up: `openssl rand -hex 24`
- `SERVER_URL` and `FRONTEND_URLS`: every address you'll open PennyPusher at

The file explains the rest. By using PennyPusher you accept its [terms](https://pennypusher.net/terms), [privacy policy](https://pennypusher.net/privacy) and [license agreement](https://pennypusher.net/eula).

## 3. Start it

```bash
docker compose up -d
docker compose exec api cat /data/setup-token
```

Open `http://localhost:8080/setup#token=` with that text behind it, and make your administrator account. The link works once.

Bills on auto-pay, bank sync and backups run by themselves from now on. See [what runs by itself](../manage/scheduled.md).

## Common changes

**Another port.** Set `PORT`, and change it in `SERVER_URL` and `FRONTEND_URLS` too.

**Only the server, without the web client.** Leave `COMPOSE_PROFILES` empty and add `WEB_UPSTREAM=api:8000`.

**Data in folders instead of Docker volumes.** Uncomment the `_LOCATION` lines. On Linux, make them before the first start, for the user with number 1000: `mkdir -p data/state data/documents data/backups && sudo chown -R 1000:1000 data`. On macOS and Windows, only do this for documents and backups.

**Documents in S3, Cloudflare R2 or MinIO.** Uncomment the `DOCUMENT_` lines. Your backups then don't include the documents.

**Behind your own reverse proxy.** See [HTTPS and other devices](https.md).

!!! note "Some settings move into the app"

    Addresses and document storage are read from `.env` until you finish the setup in your browser. After that, change them in PennyPusher under **Settings → Server settings**. Passwords and keys always come from `.env`.

## Updating by hand

See [Update and go back](../manage/update.md#updating-by-hand).
