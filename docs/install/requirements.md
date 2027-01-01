# What you need

## A computer that stays on

PennyPusher is a small server. Other devices can only reach it while it's running. [Starting it](../manage/start.md) together with the computer takes one setting on macOS and Windows.

| | Minimum | Better |
| --- | --- | --- |
| System | 64-bit Linux, macOS, or Windows 10 or 11 with the latest updates | |
| Raspberry Pi | 3 or newer, with the **64-bit** Raspberry Pi OS | 4 or 5 |
| Memory | 2 GB | 4 GB or more |
| Free space | 4 GB | 10 GB or more, for documents and backups |

Both Intel/AMD (x86-64) and ARM (arm64) processors work.

## Docker

PennyPusher runs in [Docker](https://docs.docker.com/get-started/docker-overview/), which keeps it apart from the rest of your computer. The install script helps with this:

- **Linux and Raspberry Pi:** the script can install Docker for you, with Docker's own script.
- **macOS and Windows:** you need [Docker Desktop](https://docs.docker.com/desktop/). It has [terms of its own](https://www.docker.com/legal/docker-subscription-service-agreement), which you accept when you first open it. Windows also needs WSL 2, and may have to restart.

## A license key

The beta is for invited people. See [Your license](../account/license.md) for how to get a key and where to find it.

## Internet access

The server needs to reach these addresses:

| Address | Why |
| --- | --- |
| `api.lokstep.net` | Checks your license |
| `ghcr.io`, `docker.io`, `github.com` | Downloads and updates |
| `app.termly.io` | The newest text of the policies. Without it, the server shows the copy it came with |

Services you connect yourself, such as a bank, need more. See [What leaves your server](../trust/data.md).

You don't have to open any port to the internet.
