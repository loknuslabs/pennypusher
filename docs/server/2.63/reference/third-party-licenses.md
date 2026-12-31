# Third-party licenses

PennyPusher includes software made by others, under their own licenses. Each product carries the notices for what is
in it.

| Product | Where the notices are |
| --- | --- |
| Server image | `/licenses/THIRD_PARTY_NOTICES.txt` in the image, next to `LICENSE` |
| Desktop server | The `licenses` folder of the download |
| Web app and mobile app | **Settings → About** |
| Web image | `/licenses/THIRD_PARTY_NOTICES.txt` in the image, next to `LICENSE` |

To read them without starting the server:

```bash
docker run --rm --entrypoint cat ghcr.io/loknuslabs/pennypusher-background-services:<version> /licenses/THIRD_PARTY_NOTICES.txt
```

## Source code of GPL and LGPL packages

The images contain Debian or Alpine system packages under the GNU GPL and LGPL. The notices link each package to the
exact source it was built from. If a link does not work, write to
[support@pennypusher.net](mailto:support@pennypusher.net) within three years of receiving the image, with the image
version and the package name.

## Adding a dependency

`python scripts/third_party_notices.py --check` reads the license from every installed production package and fails on
one that is not allowed, such as the GPL, the AGPL or no license at all. CI runs it on every pull request, and the image
build runs it on what it installed.

If it fails, read the license before changing `ALLOWED` or `REVIEWED` in the script. The notices are written during the
build, so there is no file to update.
