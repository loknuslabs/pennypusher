# Your license

PennyPusher needs a license key to run. You get it from our **license portal**, LokStep, where your account and licenses are.

## Get a key

The beta is **for invited people only**. You also have to be 18 or older and in the United States.

1. You get an invitation by email. Want one? Write to [support@pennypusher.net](mailto:support@pennypusher.net).
2. Open the link in it and make an account.
3. Accept the terms of the license portal and those of PennyPusher. **Your key isn't active before that.**
4. You get your key by email. It's also at [pennypusher.net/account](https://pennypusher.net/account).

A key looks like `1a2b3c4d-1a2b-1a2b-1a2b-1a2b3c4d5e6f`.

## Use it

The [install script](../install/first-run.md) asks for it. If you set things up yourself, put it in `.env` as `LOKSTEP_LICENSE_KEY`.

To change it later, edit that line and run `docker compose up -d` in PennyPusher's folder.

## Rules

- **Don't share your key**, and don't show it in screenshots or messages. If someone else has it, write to us and we'll give you a new one.
- **One household.** People you live with can use your PennyPusher with their own accounts. They don't need a key.
- **A limited number of machines.** Each installation counts as one. The portal shows yours.

The full rules are in the [license agreement](https://pennypusher.net/eula) and the [terms](https://pennypusher.net/terms).

## Move it to another computer

[Uninstall](../manage/uninstall.md) PennyPusher on the old computer and choose to delete the data. That frees your license. If the computer is gone or broken, write to [support@pennypusher.net](mailto:support@pennypusher.net).

## When it's checked

The server checks the key when it starts and about once a day.

- **No internet?** PennyPusher goes on working for a few days. After that it stops until it can check again.
- **Expired or switched off?** PennyPusher stops. Your data stays on your computer. You can always copy your files and backups.

[What leaves your server](../trust/data.md) lists exactly what the check sends.
