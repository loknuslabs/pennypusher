# Which versions go together

The server and the web client have their own version numbers. These pairs were tested together. The install and update scripts choose them for you.

| Server | Web client |
| --- | --- |
| 2.63.1 | 3.39.1 |

An older web client usually works with a newer server, but new features may be missing. If it's too old, it says so.

## Beta and stable

| | Beta | Stable |
| --- | --- | --- |
| For | Invited testers | Everyone with a license |
| Name | Ends in `-beta`, such as `2.63.1-beta` | Only the number, such as `2.63.1` |
| Expect | Newer features, and more mistakes | Fewer surprises |

There is no stable version yet.

A beta that works well becomes the stable version with the same number. You can't go from a beta to an older stable version, except by restoring a backup.

## The images

| | Address |
| --- | --- |
| Server | `ghcr.io/loknuslabs/pennypusher-background-services` |
| Web client | `ghcr.io/loknuslabs/pennypusher-web-client` |

Both are for Intel/AMD and ARM processors, and need no sign-in to download. The server needs a [license key](../account/license.md) to run.

What changed in each version is in the [release notes](https://pennypusher.net/docs/server/latest/reference/release-notes).
