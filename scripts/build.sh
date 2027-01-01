#!/usr/bin/env bash
# Makes the files of a release in dist/: the scripts as one file each, and the bundle that they download.
#
#   scripts/build.sh [version]
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:-development}"
rm -rf dist && mkdir -p dist/bundle

# Puts the shared part in the place of its #@include line.
build() { # source folder, name
    python3 -I - "$1" "$2" "$version" <<'PYTHON'
import hashlib, pathlib, re, sys
folder, name, version = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
shared = 'common.' + name.rsplit('.', 1)[1]
text = (folder / name).read_text(encoding='utf-8')
marker = f'#@include {shared}\n'
if text.count(marker) != 1:
    sys.exit(f'{name} needs one line: {marker}')
text = text.replace(marker, (folder / shared).read_text(encoding='utf-8')).replace('@VERSION@', version)
sums = re.findall(r'^[0-9a-f]{64}$', pathlib.Path('compose/nginx.sums').read_text(encoding='utf-8'), flags=re.M)
newest = hashlib.sha256(pathlib.Path('compose/nginx.conf.template').read_bytes()).hexdigest()
if newest not in sums:
    sys.exit(f'compose/nginx.sums needs the line of the new nginx.conf.template: {newest}')
text = text.replace('@NGINX_SUMS@', ' '.join(sums))
# The parts that run inside the server image are the same for both kinds of scripts.
text = re.sub(r'^#@python (\w+)$', lambda m: (folder.parent / 'python' / f'{m[1]}.py').read_text(encoding='utf-8').rstrip('\n'), text, flags=re.M)
# PowerShell 5.1 reads a file without this mark as something else than UTF-8.
mark = '\ufeff' if name.endswith('.ps1') else ''
pathlib.Path('dist', name).write_text(mark + text, encoding='utf-8', newline='\n')
PYTHON
    chmod 755 "dist/$2"
}
for name in install update uninstall; do
    build installer/bash "$name.sh"
    if [ -f "installer/powershell/$name.ps1" ]; then build installer/powershell "$name.ps1"; fi
done
cp compose/compose.*.yml compose/nginx.conf.template compose/.env.example dist/bundle/
cp dist/update.* dist/uninstall.* dist/bundle/
COPYFILE_DISABLE=1 tar -czf dist/pennypusher.tar.gz -C dist/bundle .
python3 -I -c "import shutil; shutil.make_archive('dist/pennypusher', 'zip', 'dist/bundle')"
# What the scripts ask for, to see whether they are the newest.
printf '%s\n' "$version" >dist/VERSION
cd dist && { if command -v sha256sum >/dev/null; then sha256sum -- *.sh *.ps1 *.tar.gz *.zip; else shasum -a 256 -- *.sh *.ps1 *.tar.gz *.zip; fi; } 2>/dev/null >SHA256SUMS || true
