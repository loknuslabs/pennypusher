# Uninstall

=== "Linux and macOS"

    ```bash
    bash /opt/pennypusher/uninstall.sh
    ```

    On macOS, the folder is `~/Library/Application\ Support/PennyPusher`.

=== "Windows"

    ```powershell
    powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\PennyPusher\uninstall.ps1"
    ```

The script asks what to do with your data.

**Keep it** (the usual choice). PennyPusher is removed and your data stays where it is. Run the install script again with the same folder and everything is back.

**Delete it too.** The script offers a last backup outside the folder. Then you type `delete my data`. This can't be undone.

| | Keep the data | Delete the data |
| --- | --- | --- |
| Containers and PennyPusher's images | Removed | Removed |
| Records, documents, backups, settings | Stay | Deleted |
| Your license | Still counts this computer | Can be used on another one |

It never removes Docker, images that other programs may use, a database of your own, or files in S3 or R2.

## After that

Your license and your account on the license portal still exist. See [Your account](../account/account.md) to delete them.

## By hand

If you use Docker Compose without the script, `docker compose down` removes the containers and keeps the data. With `--volumes` it deletes the data in Docker's volumes too. Data in folders stays until you delete those.
