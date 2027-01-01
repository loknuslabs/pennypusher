# Release notes

Versions are `MAJOR.MINOR.PATCH`. The image of a beta version ends in `-beta`.

## Upgrading between versions

1. Read the release notes for every version between yours and the target.
2. Compare your configuration with the generated
   [Environment Variables](../configuration/environment-variables.md) reference, in particular the
   *Removed or unsupported variables* section.
3. Back up the database, media files and secrets ([Deployment](../../../manage/backup.md)).
4. Pull the new images and recreate the stack. The Compose `init` service applies migrations once. The API
   container does not migrate on startup.

## 2.63.2

**New installations work.** 2.63.1 stopped on a new, empty database with "refused to start:
INSTALLATION_ID_UNAVAILABLE", whatever the license was. Servers that already ran were not affected. There are no
migrations.

If 2.63.1 stopped like that for you, download the install script again and run it. It goes on where it stopped, with this
version, and nothing has to be deleted.

## 2.63.1

The first version for beta testers. It works the same as 2.63.0 and has everything listed there. 2.63.0 itself was never
released, because its release process stopped before it built the image. There are no migrations.

## 2.63.0

The first version for beta testers. There are no migrations.

- **Public images.** Releases are now `ghcr.io/loknuslabs/pennypusher-background-services` and need no sign-in. Beta
  versions end in `-beta`. If you set `PROJECT=pennypusher-services` in `.env`, change it.
- **Going back after an update works.** `restore` refused a backup from before an update that had changed the database.
  `restore <archive> --rebuild`, run with the older version, deletes PennyPusher's tables and any table
  added since the backup, then makes them again and loads the backup. It checks the backup before it deletes anything.
- **Moving to another machine.** A restored server used the new machine's keys for its data and then got the old keys
  back, so provider keys and bank sign-ins could not be read after the restart. That is fixed. Backups no longer hold the
  ID under which the license counts a machine.
- **Encrypted database connections.** `DB_SSL_MODE=required` or `verify`, and `DB_SSL_CA` for the certificate file of a
  database provider. Without them nothing changes.

**Rolling back:** make a backup with 2.62.0 before you update. 2.62.0 has no `--rebuild`, but this version has no
migrations, so `restore <archive>` works there. For older versions see the upgrade guide.
