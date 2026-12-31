# Back up, restore and move

## What happens by itself

PennyPusher makes a backup every day and keeps the newest 7, for at most 30 days. They're in the folder `data/backups`.

A backup is one file with everything: accounts, budgets, records, settings, keys and documents.

!!! danger "Treat a backup like your bank card"

    A backup holds your financial records and bank sign-ins **without encryption**. Keep copies on an encrypted disk or in an encrypted folder.

**Copy them to another place now and then.** If this computer breaks, the backups on it are gone too.

Two things are not in a backup:

- `.env`, with your license key and database password. Copy it along.
- Documents in S3, Cloudflare R2 or MinIO. Turn on versioning or backups there.

## Make a backup now

```bash
cd /opt/pennypusher
docker compose exec api python manage.py backup
```

Does it say "permission denied"? Put `sudo` in front of `docker`, here and in the commands below.

## Restore

This replaces **everything** in PennyPusher with what's in the backup. Go to PennyPusher's folder first, and see which backups there are:

```bash
cd /opt/pennypusher
docker compose exec api python manage.py backup --list
```

Then stop PennyPusher, put the backup back, and start again. Leave out `database` if you use SQLite or a database somewhere else:

```bash
docker compose down
docker compose up -d --wait database redis
docker compose run --rm --no-deps --entrypoint python api manage.py restore <file>
docker compose up -d
```

A backup only fits the version that made it. If PennyPusher has been updated since, [go back to that version](update.md#going-back-by-hand) first, restore, and then update.

## Move to another computer

1. On the old computer, make a backup. Copy that file and `.env` to a USB drive or another safe place.
2. [Uninstall](uninstall.md) PennyPusher there and choose to delete the data. That frees your license for the new computer.
3. On the new computer, install the **same version** as before, such as `--server-version 2.63.0-beta`. Skip the setup in the browser.
4. Copy the backup into `data/backups` in PennyPusher's folder. On Linux: `sudo chown 1000:1000 <file>`
5. Restore it as above.
6. If the address has changed, sign in at the new computer itself and change it in **Settings → Server settings**.

If the old computer is broken, write to [support@pennypusher.net](mailto:support@pennypusher.net) so we can free your license.

If you ever set `SECRET_KEY` or `FERNET_KEY` in `.env` yourself, give the new computer the same ones. Otherwise authenticator apps stop working.

## Move to another database

A backup fits every kind of database, so you can go from SQLite to MariaDB or back. Follow the steps above on the same computer, and choose the other database when you install again.

## Kubernetes

```bash
kubectl -n pennypusher exec deploy/pennypusher-server -c api -- python manage.py backup
kubectl -n pennypusher cp -c api <pod>:/backups/<file> ./<file>
```

## Test your backups

A backup you never restored is a guess. Once in a while, install PennyPusher in another folder with another port, restore the newest backup there, and look around. Your license has to allow two machines for that. If it doesn't, check at least that the file opens: `tar -tzf <file>` lists `data.json`.
