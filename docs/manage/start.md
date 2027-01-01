# Start and open PennyPusher

Once it's set up, you open PennyPusher in a browser like any website. It has to be running on your computer first.

## Does it start by itself?

| System | After you start the computer |
| --- | --- |
| Linux and Raspberry Pi | Yes, also before anyone signs in |
| macOS and Windows | Only when Docker Desktop starts. You turn that on once |

## macOS and Windows

1. Open **Docker Desktop**.
2. Go to **Settings → General**.
3. Turn on **Start Docker Desktop when you sign in to your computer**, and apply it.

From then on, PennyPusher starts a few minutes after you sign in. Do this with the account of the person who installed it. While nobody is signed in to the computer, Docker Desktop doesn't run, and neither does PennyPusher.

!!! tip "Is it for the whole family?"
    A Raspberry Pi or another small Linux computer suits that better. It needs no one to sign in, and can stay on all day.

## Linux and Raspberry Pi

There's nothing to do when the install script installed Docker. If you installed Docker yourself and PennyPusher doesn't come back after a restart, run this once:

```bash
sudo systemctl enable --now docker
```

## Open it

- **On the computer itself:** go to `http://localhost:8080`. If you chose another port, use that one. On Windows, you also find **PennyPusher** in the Start menu.
- **On a phone or another computer at home:** use the address that the install script showed, such as `http://192.168.1.20:8080`.
- **With an address of your own:** use [your https address](../install/https.md) everywhere.

Bookmark the address, or add it to the home screen of your phone.

## Keep it awake

Other devices can't open PennyPusher while the computer sleeps. Bills that pay themselves and other [things that happen by themselves](scheduled.md) wait too. If others depend on it, turn off sleep in the power settings. The screen may turn off.

## Stop it and start it again

Run this in [PennyPusher's folder](../install/first-run.md#where-everything-is):

```bash
docker compose stop
```

It then stays stopped, also after a restart, until you start it again:

```bash
docker compose up -d
```

The page doesn't open? See [Common problems](troubleshooting.md#the-page-doesnt-open-after-a-restart).
