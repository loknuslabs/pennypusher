# Update and go back

## Update

=== "Linux and macOS"

    ```bash
    bash /opt/pennypusher/update.sh
    ```

    On macOS, the folder is `~/Library/Application\ Support/PennyPusher`.

=== "Windows"

    ```powershell
    powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\PennyPusher\update.ps1"
    ```

PennyPusher is away for a few minutes. The script:

1. shows which version you have and which one you'd get
2. downloads the new version, while the old one keeps running
3. closes PennyPusher, makes a backup and checks that it can be read
4. starts the new version and waits until it works
5. **puts everything back** if it doesn't: the old version, your data, documents and settings

`--check` only tells you whether there's a newer version. `--yes` doesn't ask anything, for example in a scheduled task.

The script never moves you from a stable version to a beta by itself.

### The script updates itself

The install and update scripts get better too. At the start, they ask GitHub for the newest version of themselves. If there is one, they offer to go on with it. You don't have to start again.

- With `--yes`, they use the newest one without asking. To stay with the one you have, for example because you read it first, add `--keep-script`. On Windows, that's `-KeepScript`.
- If PennyPusher itself is up to date, the script still renews its files in PennyPusher's folder. Did something change in how the parts of PennyPusher work together? Then it's away for a moment. If it doesn't work with the new files, the old ones come back.
- A `compose.yml` or `nginx.conf.template` that you changed is left alone. The new one is put next to it, as `compose.new.yml` or `nginx.conf.new.template`.
- If you stopped PennyPusher, its files are only renewed when you run the script while it runs again. An update to a new version does start it, because that needs a backup first.
- Without `--yes` and with nobody to ask, for example in a scheduled task, nothing is renewed.
- GitHub sees the address of your computer, as with every download. The script sends nothing about you or your license there.
- Going back to an older version never looks for a newer script, so it also works without internet.

### If your scripts are version 1.0.2 or older

Those don't look for a newer one yet. They get it with your next update. To have it now, download the update script once and run it:

=== "Linux and macOS"

    ```bash
    curl -fsSLO https://github.com/loknuslabs/pennypusher/releases/latest/download/update.sh
    bash update.sh
    ```

=== "Windows"

    ```powershell
    irm https://github.com/loknuslabs/pennypusher/releases/latest/download/update.ps1 -OutFile update.ps1
    powershell -ExecutionPolicy Bypass -File update.ps1
    ```

Is PennyPusher in a folder of your own? Add `--dir` and that folder, or `-Dir` on Windows.

## Go back

Is something wrong after an update? This brings back the version from before, with the data from just before the update:

```bash
bash /opt/pennypusher/update.sh --rollback
```

If going back was interrupted, run the same command again. Everything added or changed **since the update** is lost. You can go back until the next update.

If you use [a database of your own](../install/database.md#your-own-database), the script first asks before it changes anything there.

## Updating by hand

For people who use [Docker Compose](../install/docker-compose.md) without the script. If Docker says "permission denied", put `sudo` in front of it.

1. Read the [release notes](https://pennypusher.net/docs/server/latest/reference/release-notes).
2. Make a backup, and copy `.env` somewhere safe:

    ```bash
    docker compose exec api python manage.py backup
    ```

3. Set `SERVER_IMAGE_TAG` and `WEB_IMAGE_TAG` in `.env` to [two versions that go together](../reference/versions.md).
4. Run:

    ```bash
    docker compose pull
    docker compose up -d
    ```

## Going back by hand

Changes since the backup are lost.

1. Stop everything: `docker compose down`
2. Put the old versions back in `.env`.
3. Start only the database and the queue. Leave out `database` if you use SQLite or a database somewhere else:

    ```bash
    docker compose up -d --wait database redis
    ```

4. Put the data back. This deletes PennyPusher's tables, and any table that was added to the database since the backup. It then makes PennyPusher's tables again and fills them. Backups that the update script made are in `/backups/updates`:

    ```bash
    docker compose run --rm --no-deps --entrypoint python api manage.py restore /backups/<file> --rebuild
    ```

5. Start everything: `docker compose up -d`
