"""A stand-in for the releases on GitHub, made from dist/, for tests of scripts that look for a newer version."""

import hashlib
import shutil
import tarfile
import threading
import zipfile
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILT = b'0.0.0-test'


class Quiet(SimpleHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def send_head(self):
        self.server.asked.append(self.path)
        return super().send_head()


class Releases:
    def __init__(self, folder):
        self.folder = Path(folder)
        self.folder.mkdir(parents=True)
        self.server = ThreadingHTTPServer(('127.0.0.1', 0), partial(Quiet, directory=str(self.folder)))
        self.asked = self.server.asked = []
        self.link = f'http://127.0.0.1:{self.server.server_port}'
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def publish(self, version, nginx=None, latest=True, compose=None):
        """Everything that scripts/build.sh made, with this version. ``nginx`` and ``compose`` change a setup file."""
        target = self.folder / 'download' / f'v{version}'
        bundle = target / 'bundle'
        shutil.copytree(ROOT / 'dist/bundle', bundle)
        for file in bundle.iterdir():
            file.write_bytes(file.read_bytes().replace(BUILT, version.encode()))
        for name, change in (('nginx.conf.template', nginx), ('compose.sqlite.yml', compose)):
            if change:
                (bundle / name).write_text(change((bundle / name).read_text()))
        for file in [*(ROOT / 'dist').glob('*.sh'), *(ROOT / 'dist').glob('*.ps1')]:
            (target / file.name).write_bytes(file.read_bytes().replace(BUILT, version.encode()))
        with tarfile.open(target / 'pennypusher.tar.gz', 'w:gz') as archive:
            archive.add(bundle, '.')
        with zipfile.ZipFile(target / 'pennypusher.zip', 'w') as archive:
            for file in bundle.iterdir():
                archive.write(file, file.name)
        names = sorted(file.name for file in target.iterdir() if file.is_file())
        sums = [f'{hashlib.sha256((target / name).read_bytes()).hexdigest()}  {name}\n' for name in names]
        (target / 'SHA256SUMS').write_text(''.join(sums), newline='\n')
        if latest:
            (self.folder / 'latest/download').mkdir(parents=True, exist_ok=True)
            (self.folder / 'latest/download/VERSION').write_text(f'{version}\n', newline='\n')
        return target

    def close(self):
        self.server.shutdown()
