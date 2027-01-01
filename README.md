<p align="center">
  <img src="docs/images/logo.png" alt="PennyPusher logo" width="112">
</p>

<h1 align="center">PennyPusher</h1>

<p align="center">
  Budgeting by paycheck, on a computer of your own.<br>
  <a href="https://pennypusher.net">Website</a> ·
  <a href="https://pennypusher.net/docs">Documentation</a> ·
  <a href="https://discord.gg/SEZXe2Dgaq">Discord</a> ·
  <a href="mailto:support@pennypusher.net">Email</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/dashboard-dark.webp">
    <img src="docs/images/dashboard-light.webp" alt="The PennyPusher dashboard with budgets, bills and accounts of a made-up household" width="820">
  </picture>
</p>

PennyPusher divides every paycheck over your budgets and savings, in the order you choose. It keeps track of bills, subscriptions, loans, goals and the documents that belong to them. Your records stay on your own computer.

This repository has everything to install it: scripts, Docker Compose files, a Kubernetes setup and the documentation.

> **PennyPusher is beta software for invited people.** It can have mistakes, so keep backups. You need a [license key](docs/account/license.md).

## Install

You need a 64-bit computer that stays on, with 2 GB of memory and 4 GB of free space. See [what you need](docs/install/requirements.md).

**Linux, Raspberry Pi and macOS**

```bash
curl -fsSLO https://github.com/loknuslabs/pennypusher/releases/latest/download/install.sh
bash install.sh
```

**Windows**, in PowerShell

```powershell
irm https://github.com/loknuslabs/pennypusher/releases/latest/download/install.ps1 -OutFile install.ps1
powershell -ExecutionPolicy Bypass -File install.ps1
```

The script checks your license, shows the terms, helps with Docker, and asks before it does anything. [Step by step](docs/install/first-run.md).

Prefer to do it yourself? Use [Docker Compose](docs/install/docker-compose.md) or [Kubernetes](docs/install/kubernetes.md).

## Documentation

Everything is at **[pennypusher.net/docs](https://pennypusher.net/docs)**, and here as files:

| | |
| --- | --- |
| **Start here** | [What you need](docs/install/requirements.md) · [Install](docs/install/first-run.md) · [Start and open it](docs/manage/start.md) · [HTTPS and other devices](docs/install/https.md) |
| **Other ways to install** | [Docker Compose](docs/install/docker-compose.md) · [Databases](docs/install/database.md) · [Kubernetes](docs/install/kubernetes.md) |
| **Look after it** | [Update and go back](docs/manage/update.md) · [Backups](docs/manage/backup.md) · [Uninstall](docs/manage/uninstall.md) · [Common problems](docs/manage/troubleshooting.md) |
| **Your account** | [License](docs/account/license.md) · [Accounts and deleting them](docs/account/account.md) · [Report a problem](docs/account/feedback.md) |
| **Trust** | [Security](docs/trust/security.md) · [What leaves your server](docs/trust/data.md) |
| **Reference** | [Which versions go together](docs/reference/versions.md) · [Questions](docs/reference/faq.md) |

## Images

| | |
| --- | --- |
| Server | `ghcr.io/loknuslabs/pennypusher-background-services` |
| Web client | `ghcr.io/loknuslabs/pennypusher-web-client` |

Beta versions end in `-beta`. Stable ones have no suffix.

## Help

- Something doesn't work: [common problems](docs/manage/troubleshooting.md), then [tell us](docs/account/feedback.md)
- A security problem: [report it privately](SECURITY.md)

We don't use GitHub issues, so nobody posts financial details in public by accident.

## License and policies

- The scripts, Compose files and Kubernetes files here are under the [MIT license](LICENSE).
- PennyPusher itself, in the images, has the [PennyPusher license agreement](https://pennypusher.net/eula).
- The documentation, and the PennyPusher name and logo, belong to Loknus Labs LLC. All rights reserved.

[Terms](https://pennypusher.net/terms) · [Privacy](https://pennypusher.net/privacy) · [Acceptable use](https://pennypusher.net/acceptable-use) · [Disclaimer](https://pennypusher.net/disclaimer)

Made by [Loknus Labs](https://loknuslabs.io) in West Michigan.
