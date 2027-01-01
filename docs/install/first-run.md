# Install PennyPusher

This takes about 10 minutes, plus the time to install Docker. Check [what you need](requirements.md) first.

## 1. Accept your invitation

Open the link in your invitation email, make an account on the license portal, and accept both sets of terms. You then get an email with your **license key**. You can also find it at [pennypusher.net/account](https://pennypusher.net/account).

No email? Look in your spam folder, then read [Your license](../account/license.md).

## 2. Run the script

=== "Linux and Raspberry Pi"

    ```bash
    curl -fsSLO https://github.com/loknuslabs/pennypusher/releases/latest/download/install.sh
    bash install.sh
    ```

=== "macOS"

    Open **Terminal** and run:

    ```bash
    curl -fsSLO https://github.com/loknuslabs/pennypusher/releases/latest/download/install.sh
    bash install.sh
    ```

=== "Windows"

    Open **PowerShell** from the Start menu and run:

    ```powershell
    irm https://github.com/loknuslabs/pennypusher/releases/latest/download/install.ps1 -OutFile install.ps1
    powershell -ExecutionPolicy Bypass -File install.ps1
    ```

You can read the script before you run it. It's plain text.

It then:

1. checks your computer and your license key
2. shows the terms and policies, and asks if you accept them
3. looks for Docker, and helps you install it
4. asks whether you want the **quick** or the **custom** installation
5. shows what it will do, and starts only after you say yes

PennyPusher is only downloaded once your key works and you accept the terms. Before that, the script only looks for [a newer version of itself](../manage/update.md#the-script-updates-itself) on GitHub, and downloads that if you want it.

**Quick** fits most people. It picks a free port, a database that suits your computer, and the newest version. **Custom** lets you choose everything: the version, folder, port, [database](database.md), where documents and backups go, and [your own https address](https.md).

## 3. Make your administrator account

At the end, the script opens a link in your browser. Choose a name and password there, go through the settings, and select **Finish setup**. The link works once.

If you chose a random password instead, the script shows it once. Sign in with it to finish the setup, then change it.

Then turn on two-factor sign-in in **Settings → Your account**. Administrators need it for the server's own admin pages.

## 4. Open it on other devices

The script shows an address such as `http://192.168.1.20:8080`. It works on every device in your home network. Read [HTTPS and other devices](https.md) before you use PennyPusher away from home.

## 5. Let it start with your computer

On macOS and Windows, PennyPusher only runs while Docker Desktop runs, and Docker Desktop doesn't start by itself unless you turn that on. See [Start and open PennyPusher](../manage/start.md). On Linux there's nothing to do.

## Where everything is

| System | Folder |
| --- | --- |
| Linux | `/opt/pennypusher` |
| macOS | `~/Library/Application Support/PennyPusher` |
| Windows | `%LOCALAPPDATA%\PennyPusher` |

In it are your settings (`.env`), documents, backups, and the scripts to [update](../manage/update.md) and [uninstall](../manage/uninstall.md). On macOS and Windows, the database is in Docker's own storage, because databases can get damaged in a shared folder there.

## Install without questions

If you choose a folder for documents or backups that has other files in it, PennyPusher makes a new folder in there for itself.

Every answer can be an option or a line in a settings file. `bash install.sh --help` lists them all. On Windows, use `-Help`.

```bash
bash install.sh --yes --accept-terms --license-file key.txt --database sqlite --port 8080
```

```bash
# settings.txt, for: bash install.sh --settings settings.txt
PP_YES=yes
PP_ACCEPT_TERMS=yes
PP_LICENSE_FILE=/root/key.txt
PP_DATABASE=mariadb
PP_HTTPS_ADDRESS=https://money.example.com
```

The license key and passwords are never options, because other programs can see those. Put them in a file.

## Only the server

Leave out the web client with `--server-only`. You then use another client, such as the phone app or a web client on another computer.
