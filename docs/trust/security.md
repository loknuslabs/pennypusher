# Security

You're trusting PennyPusher with your money matters, so here is what we do, what we don't, and what you do yourself.

**PennyPusher is beta software.** It has not been reviewed by an independent security company. No software is free of mistakes, and we'd rather tell you that than promise something we can't.

## The most important part

Your records are on your own computer. We have no copy and no way in. There is no central place with everyone's finances to break into.

## How your data is protected

| What | How |
| --- | --- |
| Passwords | Only a one-way hash is stored. Nobody can read them back, including the administrator |
| Bank sign-ins and keys for other services | Encrypted in the database, and never shown again after you enter them |
| Signing in | Two-factor with an authenticator app or passkey, backup codes, and a list of signed-in devices that you can sign out |
| Guessing passwords | The number of tries is limited, by address and by account |
| Administrators | Two-factor is required for the server's admin pages |
| Documents | Only sent to someone who is signed in and may see them |
| The software itself | Each server image is signed. The server checks its own files when it starts, and refuses to run if they were changed |

**What is not encrypted:** the rest of the database, your documents and your backups. Anyone who can open the disk of your computer can read them. Turn on disk encryption: FileVault on macOS, BitLocker on Windows, or LUKS on Linux.

## What we check

| When | What |
| --- | --- |
| Every change | Automated tests, a search for passwords and keys left in the code, and a scan for insecure code |
| Every week | The whole code and its history again, and the published images for known vulnerabilities |
| Before a version is published | The image is scanned. A leaked secret stops it, and so does a high or critical vulnerability that has a fix |

We've also reviewed the server and its sign-in and settings parts in depth ourselves. The web and phone apps have not had such a review.

## Known vulnerabilities in published versions

PennyPusher contains software by others, such as Python and nginx. New vulnerabilities in those are found all the time. Many can't be used against PennyPusher, or have no fix yet.

This list is made by a scan of the public images, every week and after each release. We use [Trivy](https://trivy.dev/), so you can run the same check yourself.

<!-- scan:start -->
Last scan: December 31, 2026.

| Version | Critical | High | Medium | Low | Serious, with a fix |
| --- | --- | --- | --- | --- | --- |
| Server 2.63.1-beta | 0 | 54 | 107 | 71 | 0 |
| Web client 3.39.1-beta | 0 | 0 | 0 | 0 | 0 |

"Serious, with a fix" counts the critical and high ones that a newer version of that software repairs. When it is not 0, a new version of PennyPusher is on its way.
<!-- scan:end -->

## What you do yourself

- [ ] Turn on two-factor sign-in for every account.
- [ ] [Update](../manage/update.md) soon after a new version comes out.
- [ ] Never open an `http://` address to the internet. [Use https](../install/https.md).
- [ ] Keep **Anyone can create an account** off.
- [ ] Encrypt the disk, and keep [copies of your backups](../manage/backup.md) somewhere safe and encrypted.
- [ ] Keep the computer itself up to date, and use a strong password on it.

The [server's security settings](https://pennypusher.net/docs/server/latest/configuration/security) go into more detail.

## Report a security problem

**Please don't post it in public.** Use one of these:

- [Report it privately on GitHub](https://github.com/loknuslabs/pennypusher/security/advisories/new)
- Write to [support@pennypusher.net](mailto:support@pennypusher.net) with "Security" in the subject

Tell us what you found, how to repeat it, and which version you use. Test only on your own installation and with your own data. We'll answer as soon as we can, keep you informed, and thank you by name if you like.
