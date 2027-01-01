# Common problems

Run commands in PennyPusher's folder, such as `/opt/pennypusher`. See [where that is](../install/first-run.md#where-everything-is). If Docker says "permission denied", put `sudo` in front of it.

## While installing

### The license key doesn't work

- Copy it again from [pennypusher.net/account](https://pennypusher.net/account). It has 36 characters, with four dashes.
- Accept both sets of terms there. Until then, the key isn't active.
- It may have expired. You see the date in the portal.

### The license portal can't be reached

Check your internet connection. Company networks, ad blockers and firewalls can block `api.lokstep.net`. If the message says that the connection isn't secure, check the date and time of your computer.

### A port is already in use

Another program uses it. The script suggests a free one. To see which program it is, run `sudo ss -ltnp` on Linux, `lsof -iTCP -sTCP:LISTEN` on macOS, or `netstat -abno` on Windows as administrator.

### Docker doesn't answer

- **macOS and Windows:** open Docker Desktop and wait until it says that it's running. Accept its terms the first time.
- **Windows:** if Docker says that WSL is missing, run `wsl --install` as administrator and restart.
- **Linux:** run `sudo systemctl start docker`.

### It stopped halfway

Run the install script again. It finds what's there and goes on.

## The page doesn't open after a restart

1. **macOS and Windows:** look for the whale of Docker at the top of the screen on a Mac, or near the clock on Windows. If it isn't there, open Docker Desktop and wait until it says that it's running. [Let it start by itself](start.md#macos-and-windows) the next time.
2. **Linux:** run `sudo systemctl enable --now docker`. Docker then starts with the computer.
3. Give it a few minutes. The server starts first, and the page comes after it.
4. Still nothing? Somebody may have stopped it. In [PennyPusher's folder](../install/first-run.md#where-everything-is), run `docker compose up -d`.

## The server doesn't start

Look at what it says:

```bash
docker compose ps -a
docker compose logs --tail 50 api
```

If a container stopped with one of these numbers, the server refused to start on purpose:

| Number | What it means | What to do |
| --- | --- | --- |
| 2 | Its files were changed, or a setting it doesn't allow was added | Run `docker compose pull`, and remove `PYTHON…` and `LD_…` lines you added to `.env` |
| 3 | The license was refused | See below |
| 4 or 5 | It couldn't check itself | [Tell us](../account/feedback.md) |

### The license was refused

The script says why. To see it yourself, look for a word in capital letters behind "refused to start":

```bash
docker compose logs | grep "refused to start"
```

On Windows, use `findstr /C:"refused to start"` instead of `grep "refused to start"`.

- **`LICENSE_INVALID` or `LICENSE_EXPIRED`:** the key has expired, was switched off, or doesn't cover this version. Look at [pennypusher.net/account](https://pennypusher.net/account).
- **`ACTIVATION_LIMIT_REACHED`:** the key is already used on as many machines as it allows. Every new installation counts as one, also an earlier try on the same computer. [Uninstalling](uninstall.md) with "delete the data" frees one. For a computer you no longer have, write to [support@pennypusher.net](mailto:support@pennypusher.net).
- **`LICENSE_API_UNAVAILABLE` or `LICENSE_GRACE_EXPIRED`:** the license portal couldn't be reached. Check your internet connection and firewall.
- **`LICENSE_RESPONSE_INVALID`:** the answer can't be trusted. Check the date and time of the computer, and whether a virus scanner or proxy changes secure connections.

Your data isn't affected. PennyPusher starts again once the license works.

## Signing in

### I'm signed out right away

You open PennyPusher at an `http://` address while it's set up for `https://`. Use the `https://` one.

### The page says that the address isn't allowed

PennyPusher only answers to addresses it knows. Open it at `http://localhost:8080` on the computer itself, and add the other address under **Settings → Server settings**, both as a server address and a web app address.

### I forgot the administrator password

```bash
docker compose exec api python manage.py reset_password <name>
```

This shows a temporary password once. If the authenticator app is gone too:

```bash
docker compose exec api python manage.py reset_2fa <name>
```

### Passkeys don't work

They need an `https://` address. See [HTTPS and other devices](../install/https.md).

### The setup link doesn't work any more

It works once. If there's no administrator yet, `docker compose exec api python manage.py first_run` shows it again.

## Other devices can't connect

1. Use the computer's address, such as `http://192.168.1.20:8080`, not `localhost`.
2. Both devices have to be in the same network. Guest networks are often kept apart.
3. Allow Docker through the computer's firewall, for private networks.
4. The computer must be on, and not asleep.

## The database doesn't connect

This is about [a database of your own](../install/database.md#your-own-database).

| Message | What to do |
| --- | --- |
| No answer | Check the address and port, and that its firewall lets this computer in |
| Refused the user or password | Try the same details with another program, from this computer |
| The certificate is not valid | Use the exact address from your provider, and its certificate file |
| Not empty | Make a new, empty database for PennyPusher |

## Documents don't open

```bash
docker compose exec api python manage.py check_documents
```

This lists documents whose file is missing. Documents in a storage folder that you moved have to be moved back.

## Something else

This prints versions, checks and settings, with secrets hidden:

```bash
docker compose exec api python manage.py diagnostics
```

Read it through, then [send it to us](../account/feedback.md).
