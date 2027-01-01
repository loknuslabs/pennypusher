"""
Runs the real scripts with real containers, against a stand-in license portal.

    python3 tests/test_scripts.py                 every scenario, at the same time
    python3 tests/test_scripts.py mariadb         one of them
    PP_REAL_SERVER=1 python3 tests/test_scripts.py     with images of the real server, made elsewhere

Each scenario has its own folder, port and Docker project, so nothing on this computer is touched. Needs Docker.
"""

import hashlib
import json
import os
import re
import signal
import shutil
import subprocess
import sys
import tempfile
import time
import traceback
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from fake_github import Releases

ROOT = Path(__file__).resolve().parent.parent
SERVER = 'ghcr.io/loknuslabs/pennypusher-background-services'
WEB = 'ghcr.io/loknuslabs/pennypusher-web-client'
KEY = '00000000-0000-4000-8000-00000000000'
REAL = bool(os.environ.get('PP_REAL_SERVER'))
# The published web client. A stand-in once hid that the proxy didn't find its files.
REAL_WEB = f'{WEB}:3.39.1-beta'
SHELL = os.environ.get('PP_TEST_SHELL', 'bash')  # bash, or pwsh for the PowerShell scripts
LINUX = sys.platform.startswith('linux')
TEMPORARY = Path(os.environ.get('PP_TEST_FOLDER') or tempfile.gettempdir()).resolve()


def sh(*command, check=True, **kwargs):
    done = subprocess.run([str(part) for part in command], capture_output=True, text=True, **kwargs)
    if check and done.returncode:
        raise AssertionError(f'{command} failed:\n{done.stdout[-3000:]}\n{done.stderr[-3000:]}')
    return done


class Scenario:
    def __init__(self, name, number):
        self.name = name
        self.port = 18080 + number
        self.portal_port = 33100 + number
        self.home = Path(tempfile.mkdtemp(prefix=f'pp-{name}-', dir=TEMPORARY))
        self.folder = self.home / 'My Penny Pusher'
        self.portal_log = self.home / 'portal.log'
        self.portal = subprocess.Popen(
            [sys.executable, ROOT / 'tests/fake_portal.py', str(self.portal_port), str(self.portal_log)]
        )
        self.environment = {
            **{key: value for key, value in os.environ.items() if not key.startswith('PP_')},
            'PP_LICENSE_API': f'http://127.0.0.1:{self.portal_port}',
            'PP_BUNDLE': str(ROOT / 'dist/bundle'),
            'PP_SKIP_PULL': '1',
            'PP_POLL_SECONDS': '1',
            'PP_WAIT_SECONDS': '240',
            'PP_NEED_MEGABYTES': '100',
            'PP_LICENSE_KEY': KEY + '1',
            'NO_COLOR': '1',
            'HOME': str(self.home),
            # Docker keeps its plugins and connection in the real home folder.
            'DOCKER_CONFIG': os.environ.get('DOCKER_CONFIG') or str(Path.home() / '.docker'),
        }
        for _ in range(50):
            try:
                self.hide()
                break
            except OSError:
                time.sleep(0.1)

    # --- doing things -------------------------------------------------------------------------------------------------

    def say(self, text):
        print(f'[{self.name}] {text}', flush=True)

    def command(self, name, *options, folder=None):
        path = (folder or ROOT / 'dist') / f'{name}.{"ps1" if SHELL != "bash" else "sh"}'
        if SHELL == 'bash':
            return ['bash', path, *options]
        else:  # --some-option value  ->  -SomeOption value
            renamed = [re.sub(r'^-(\w)|-(\w)', lambda m: '-' + m[1].upper() if m[1] else m[2].upper(), o[1:])
                       if str(o).startswith('--') else o for o in options]
            # PowerShell takes an option only once. The last one counts, as in bash.
            for place in range(len(renamed) - 1, -1, -1):
                if str(renamed[place]).startswith('-') and renamed[place] in renamed[place + 1 :]:
                    del renamed[place : place + 2]
            return [SHELL, '-NoProfile', '-File', path, *renamed]

    def cut_off(self, when, name, *options, folder=None, **environment):
        """Ends a script the way a power cut does, as soon as ``when`` is true."""
        environment = {**self.environment, **{key: str(value) for key, value in environment.items()}}
        running = subprocess.Popen(
            self.command(name, *options, folder=folder), env=environment, cwd=self.home, start_new_session=True,
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        end = time.time() + 120
        while not when():
            assert running.poll() is None and time.time() < end, f'{name} was over before it could be cut off'
            time.sleep(0.2)
        os.killpg(running.pid, signal.SIGKILL)
        running.wait()

    def script(self, name, *options, folder=None, ok=True, answers=None, **environment):
        command = self.command(name, *options, folder=folder)
        environment = {**self.environment, **{key: str(value) for key, value in environment.items()}}
        if answers is not None:
            file = self.home / 'answers'
            file.write_text('\n'.join(answers) + '\n')
            environment['PP_TEST_ANSWERS'] = str(file)
        done = sh(*command, check=False, env=environment, stdin=subprocess.DEVNULL, cwd=self.home)
        output = done.stdout + done.stderr
        if (done.returncode == 0) != ok:
            raise AssertionError(f'[{self.name}] {name} {options}: exit {done.returncode}\n{output[-5000:]}\n{self.logs()}')
        assert 'unbound variable' not in output, output
        return output

    def hide(self, *versions):
        """Versions that the portal doesn't have yet."""
        data = json.dumps(versions).encode()
        urllib.request.urlopen(f'http://127.0.0.1:{self.portal_port}/hide', data=data).read()

    def compose(self, *command, **kwargs):
        return sh('docker', 'compose', '--project-directory', self.folder, '-f', self.folder / 'compose.yml', *command, **kwargs)

    def manage(self, *command, **kwargs):
        return self.compose('exec', '-T', 'api', 'python', 'manage.py', *command, **kwargs).stdout

    def add_user(self, name):
        self.manage('create_admin', name, input='A-long-password-1\nA-long-password-1\n')

    def users(self):
        if not REAL:
            output = self.manage('test_users')
        else:
            code = "from django.contrib.auth import get_user_model as g; print('USERS', *sorted(g().objects.filter(is_superuser=True).values_list('username', flat=True)))"
            output = self.manage('shell', '-v0', '-c', code)
        return re.search(r'^USERS ?(.*)$', output, re.M)[1].split()

    def machine(self):
        return [line for line in self.manage('machine_id').splitlines() if re.fullmatch(r'[0-9a-f-]{36}', line)][-1]

    def document(self, text=None):
        write = f'mkdir -p /app/media/documents && echo {text} > /app/media/documents/receipt.txt' if text else 'true'
        return self.compose('exec', '-T', 'api', 'sh', '-c', f'{write}; cat /app/media/documents/receipt.txt').stdout.strip()

    def get(self, path):
        with urllib.request.urlopen(f'http://localhost:{self.port}{path}', timeout=20) as answer:
            return answer.status, answer.headers.get('Content-Type', ''), answer.read()

    def version(self):
        return json.loads(self.get('/api/health/ready')[2])['api_version']

    def check_files(self):
        """The web client and the server's admin pages both have their files at /static/."""
        page = self.get('/')[2].decode()
        files = re.findall(r'(?:src|href)="(/static/[^"]+)"', page)
        assert any(name.endswith('.js') for name in files) and any(name.endswith('.css') for name in files), page
        for name in [*files, '/config.js', '/manifest.json']:
            status, kind, body = self.get(name)
            assert status == 200 and 'html' not in kind and body, (name, status, kind)
        own = '/static/admin/css/base.css' if REAL else '/static/stub.css'
        status, kind, body = self.get(own)
        assert status == 200 and 'css' in kind, (own, status, kind)
        # Without this answer, the sign-in page asks for the address of the server.
        assert json.loads(self.get('/ping/')[2])['version']

    def settings(self):
        lines = (self.folder / '.env').read_text().splitlines()
        return dict(line.split('=', 1) for line in lines if re.match(r'[A-Z]', line))

    def logs(self):
        files = sorted((self.folder / 'logs').glob('*.log'), key=lambda path: path.stat().st_mtime)
        return files[-1].read_text()[-4000:] if files else '(no log)'

    def close(self):
        self.portal.terminate()
        if (self.folder / 'compose.yml').exists() and (self.folder / '.env').exists():
            self.compose('down', '--volumes', '--remove-orphans', '--timeout', '1', check=False)
        self.empty(self.home)

    def empty(self, folder):
        if LINUX:
            sh('docker', 'run', '--rm', '-v', f'{folder}:/x', 'python:3.13-alpine', 'find', '/x', '-mindepth', '1', '-delete', check=False)
        shutil.rmtree(folder, ignore_errors=True)


# --- the scenarios ----------------------------------------------------------------------------------------------------


def whole_life(test, *options):
    """Install, use, update, go back, a broken update, uninstall with and without the data."""
    test.hide('2.64.0', '2.65.0')
    # A disk with other files on it. PennyPusher gets a folder of its own there.
    disk = test.home / 'disk'
    disk.mkdir()
    (disk / 'taxes.txt').write_text('mine')
    test.backups = disk / 'pennypusher-backups'
    output = test.script(
        'install', '--yes', '--accept-terms', '--dir', test.folder, '--port', test.port, '--admin', 'password',
        '--backups-dir', disk, *options
    )
    assert test.settings()['BACKUPS_LOCATION'].strip("'") == str(test.backups), test.settings()
    password = re.search(r'Password:\s+(\S+)', output)[1]
    assert len(password) == 20 and test.users() == ['admin'] and test.version() == '2.63.0', output
    test.say('installed')

    # What it wrote
    settings = test.settings()
    assert settings['SERVER_IMAGE_TAG'] == '2.63.0-beta' and settings['WEB_IMAGE_TAG'] == '3.40.0-beta'
    if os.name == 'posix':
        assert (test.folder / '.env').stat().st_mode & 0o077 == 0
    secrets = [KEY + '1', password, settings.get('DB_PASSWORD', '').strip("'") or password]
    for file in (test.folder / 'logs').iterdir():
        text = file.read_text()
        assert not any(secret in text for secret in secrets), file
        assert not re.search(r'\d+\.\d+\.\d+\.\d+', text), file
        assert not re.search(r'http://(?!localhost)[\w.-]+:\d', text), file
    assert password not in (test.folder / '.env').read_text()

    # What it serves
    for path, kind in (('/', 'text/html'), ('/setup', 'text/html'), ('/api/health/live', 'json')):
        status, content, _ = test.get(path)
        assert status == 200 and kind in content, (path, status, content)
    test.check_files()
    assert 'already installed' in test.script('install', '--yes', '--accept-terms', '--dir', test.folder, ok=False)

    # An update, and going back
    test.add_user('keeper')
    test.document('first')
    machine = test.machine()
    test.hide('2.65.0')
    assert '2.63.0-beta' in test.script('update', '--check', folder=test.folder) and test.version() == '2.63.0'
    test.script('update', '--yes', folder=test.folder)
    assert test.version() == '2.64.0' and test.settings()['WEB_IMAGE_TAG'] == '3.41.0-beta'
    assert test.users() == ['admin', 'keeper'] and test.document() == 'first'
    assert 'newest version' in test.script('update', '--yes', folder=test.folder)
    test.say('updated')
    test.add_user('later')
    test.document('changed')
    reset = ['--reset-external-database'] if test.name.startswith('external') else []
    if reset:
        assert 'was not touched' in test.script('update', '--rollback', '--yes', folder=test.folder, ok=False)
    test.script('update', '--rollback', '--yes', *reset, folder=test.folder)
    assert (test.version(), test.users(), test.document()) == ('2.63.0', ['admin', 'keeper'], 'first')
    assert test.machine() == machine
    assert 'nothing to go back to' in test.script('update', '--rollback', '--yes', folder=test.folder, ok=False)
    test.say('went back')

    # An update that doesn't work
    test.hide()
    output = test.script('update', '--yes', *reset, folder=test.folder, ok=False, PP_WAIT_SECONDS=25)
    assert 'runs version 2.63.0-beta again' in output, output
    assert (test.version(), test.users(), test.document()) == ('2.63.0', ['admin', 'keeper'], 'first')
    test.say('survived a broken update')

    # What an interruption leaves is finished first, and nothing goes back to an older version by itself.
    mark = test.folder / '.pennypusher'
    mark.write_text(mark.read_text().replace('state=installed', 'state=updating'))
    test.compose('stop')
    test.hide('2.64.0', '2.65.0')
    output = test.script('update', '--yes', folder=test.folder)
    assert 'stopped halfway' in output and 'state=installed' in mark.read_text() and test.version() == '2.63.0', output
    test.hide('2.63.0', '2.64.0', '2.65.0')
    assert 'newest version' in test.script('update', '--yes', folder=test.folder)
    test.hide()
    older = ['--server-version', '2.63.0-beta']
    (test.folder / '.env').write_text((test.folder / '.env').read_text().replace('2.63.0-beta', '2.64.0-beta'))
    assert 'is older than' in test.script('update', '--yes', *older, folder=test.folder, ok=False)
    (test.folder / '.env').write_text((test.folder / '.env').read_text().replace('2.64.0-beta', '2.63.0-beta'))

    # Uninstall and keep the data, then install again
    test.script('uninstall', '--yes', folder=test.folder)
    assert not test.compose('ps', '-aq').stdout.strip()
    test.script('install', '--yes', '--accept-terms', '--dir', test.folder)
    assert (test.users(), test.document(), test.machine()) == (['admin', 'keeper'], 'first', machine)
    test.say('came back with its data')

    # Uninstall for good
    refused = test.script('uninstall', '--yes', '--delete-data', '--no-backup', folder=test.folder, ok=False)
    assert 'Nothing was removed' in refused and test.version() == '2.63.0'
    (test.folder / 'my notes.txt').write_text('mine')
    saved = test.home / 'last backup.tar.gz'
    volumes = f'name={test.settings()["COMPOSE_PROJECT_NAME"]}'
    forever = ['uninstall', '--yes', '--delete-data', '--confirm', 'delete my data', '--backup-to']
    for place in (test.folder / 'x.tar.gz', test.folder / 'data/documents/x.tar.gz', test.backups / 'x.tar.gz'):
        assert 'about to be deleted' in test.script(*forever, place, folder=test.folder, ok=False)
    test.script(
        'uninstall', '--yes', '--delete-data', '--confirm', 'delete my data', '--backup-to', saved, folder=test.folder
    )
    assert [path.name for path in test.folder.iterdir()] == ['my notes.txt']
    assert [path.name for path in disk.iterdir()] == ['taxes.txt']
    assert 'data.json' in sh('tar', '-tzf', saved).stdout and KEY in Path(f'{saved}.env').read_text()
    assert not sh('docker', 'volume', 'ls', '-q', '--filter', volumes).stdout.strip()
    asked = [json.loads(line) for line in test.portal_log.read_text().splitlines()]
    released = [line for line in asked if line['path'].endswith('/release/')]
    assert [line['installation_id'] for line in released] == [machine], released
    test.say('removed')


def sqlite(test):
    whole_life(test, '--database', 'sqlite')


def mariadb(test):
    whole_life(test, '--database', 'mariadb')


def external(test):
    """A database elsewhere, with a certificate of its own and a password full of traps."""
    name = f'pp-test-database-{test.port}'
    password = "it's $HOME \\ \"#1\""
    certificates = test.home / 'certs'
    certificates.mkdir()
    # How a container reaches a port of this computer: by name in Docker Desktop, at the address of the bridge elsewhere.
    host = 'host.docker.internal'
    if 'Desktop' not in sh('docker', 'info', '--format', '{{.OperatingSystem}}').stdout:
        host = sh('docker', 'network', 'inspect', 'bridge', '--format', '{{(index .IPAM.Config 0).Gateway}}').stdout.strip()
    kind = 'IP' if host[0].isdigit() else 'DNS'
    subject = '/CN=database.test'
    script = f'''
        cd /c && openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=ca -keyout ca.key -out ca.pem 2>/dev/null
        openssl req -newkey rsa:2048 -nodes -subj {subject} -addext subjectAltName={kind}:{host} -keyout server.key -out server.csr 2>/dev/null
        openssl x509 -req -in server.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 2 -copy_extensions copy -out server.pem 2>/dev/null
        chmod 644 /c/*'''
    sh('docker', 'run', '--rm', '-v', f'{certificates}:/c', '--entrypoint', 'sh', 'mariadb:11.4', '-c', script)
    port = test.port + 1000
    sh('docker', 'run', '-d', '--rm', '--name', name, '-p', f'{port}:3306', '-v', f'{certificates}:/c:ro',
       '-e', 'MYSQL_ROOT_PASSWORD=root-for-tests', 'mysql:8.4', '--ssl-ca=/c/ca.pem', '--ssl-cert=/c/server.pem',
       '--ssl-key=/c/server.key', '--require-secure-transport=ON')
    try:
        def sql(text):
            return sh('docker', 'exec', '-i', name, 'mysql', '-h127.0.0.1', '-uroot', '-proot-for-tests', '-N', check=False, input=text)

        for _ in range(90):
            if sql('select 1').returncode == 0:
                break
            time.sleep(1)
        quoted = password.replace('\\', '\\\\').replace("'", "\\'")
        done = sql(f"CREATE DATABASE budget; CREATE USER penny@'%' IDENTIFIED BY '{quoted}'; GRANT ALL ON budget.* TO penny@'%'; CREATE TABLE budget.old (id int);")
        assert done.returncode == 0, done.stderr
        (test.home / 'password').write_text(password)
        options = ['--database', 'external', '--db-host', host, '--db-port', port, '--db-name', 'budget',
                   '--db-user', 'penny', '--db-password-file', test.home / 'password']
        install = ['install', '--yes', '--accept-terms', '--dir', test.folder, '--port', test.port, *options]
        checked = ['--db-certificate', certificates / 'ca.pem']
        assert 'certificate' in test.script(*install, '--db-encryption', 'verify', ok=False)
        test.empty(test.folder)
        assert 'is not empty' in test.script(*install, *checked, ok=False)
        assert 'is not empty' in test.script(*install, *checked, ok=False)  # also when it goes on from there
        test.empty(test.folder)
        sql('DROP TABLE budget.old')
        whole_life(test, *options, *checked)
        assert sql("SHOW TABLES IN budget").stdout.strip(), 'the external database was emptied'
    finally:
        sh('docker', 'stop', '-t', '1', name, check=False)


def refusals(test):
    """Everything that has to stop the installation, before anything is on the computer."""
    install = ['install', '--yes', '--dir', test.folder, '--port', test.port]
    accept = [*install, '--accept-terms']
    for options, environment, expected in (
        (accept, {'PP_LICENSE_KEY': ''}, 'There is no license key'),
        (accept, {'PP_LICENSE_KEY': KEY + '9'}, 'without a working license key'),
        (accept, {'PP_LICENSE_KEY': '"}{ $(touch x)'}, 'without a working license key'),
        (accept, {'PP_LICENSE_KEY': KEY + '3'}, 'Too many tries'),
        (accept, {'PP_LICENSE_KEY': KEY + '4'}, 'has a problem right now'),
        (accept, {'PP_LICENSE_API': 'http://127.0.0.1:1'}, "can't be reached"),
        (install, {}, 'terms have to be accepted'),
        ([*accept, '--server-version', '9.9.9'], {}, "doesn't allow server version 9.9.9"),
        ([*accept, '--server-version', '2.62.0'], {}, "doesn't allow server version 2.62.0"),
        ([*accept, '--port', test.portal_port], {}, 'already used by another program'),
        ([*accept, '--port', '99999'], {}, 'from 1 to 65535'),
        ([*accept, '--database', 'postgres'], {}, 'postgres'),
        ([*accept, '--dir', test.home / 'Dropbox/x'], {}, 'synced'),
        ([*accept, '--dir', test.home], {}, "can't go in"),
        ([*accept, '--dir', '/'], {}, "can't go in"),
        ([*accept, '--https-address', 'http://x'], {}, 'https://'),
        # The PowerShell scripts know the system folders of Windows.
        *([([*accept, '--backups-dir', '/etc'], {}, "can't use"), ([*accept, '--dir', '//'], {}, "can't go in")] if SHELL == 'bash' else []),
    ):
        output = test.script(*options, ok=False, **environment)
        assert expected in output, (expected, output[-1500:])
        assert KEY not in output and not test.folder.exists(), (options, output)
    assert not (test.home / 'x').exists()
    # The key is no option. PowerShell says so by itself, bash says what to use.
    output = test.script('install', '--license-key', 'x', ok=False)
    assert ('--license-file' if SHELL == 'bash' else 'LicenseKey') in output, output
    # A stable license never gets a beta, and a dev version is never offered.
    test.say('refusals are right')

    # A settings file, a server without the web client, and a license that is refused later.
    (test.home / 'settings').write_text(
        f"PP_YES=yes\nPP_ACCEPT_TERMS=yes\nPP_DIR='{test.folder}'\nPP_PORT={test.port}\nPP_DATABASE=sqlite\n"
        'PP_SERVER_ONLY=yes\nPP_THIS_COMPUTER_ONLY=yes\nPP_BACKUP_HOUR=5\n'
    )
    output = test.script('install', '--settings', test.home / 'settings', PP_LICENSE_KEY=KEY + '2')
    settings = test.settings()
    assert settings['SERVER_IMAGE_TAG'] == '2.63.0' and settings['BACKUP_HOUR'] == '5', settings
    assert settings['SERVER_URL'] == f'http://localhost:{test.port}' and settings['LISTEN_ADDRESS'] == '127.0.0.1'
    assert '/admin/claim/?token=' in output and test.get('/api/health/live')[0] == 200
    assert 'web' not in test.compose('ps', '--services').stdout.split()
    if not REAL:
        assert 'json' in test.get('/')[1]
    assert 'newest version' in test.script('update', '--yes', folder=test.folder)
    test.say('server only works')

    (test.home / 'wrong').write_text('PP_DATABSE=sqlite\n')
    assert 'PP_DATABSE' in test.script('install', '--settings', test.home / 'wrong', ok=False)
    test.script('uninstall', '--yes', folder=test.folder)
    # The state is in a volume or folder; put the mark in it that makes the server refuse this license.
    again = ('install', '--settings', test.home / 'settings')
    for reason, expected in (
        ('', 'It says: SOMETHING_NEW'),
        ('ACTIVATION_LIMIT_REACHED', 'already in use on another machine'),
        ('LICENSE_GRACE_EXPIRED', "can't reach the license portal"),
    ):
        write = f'echo {reason} > /data/refuse'
        test.compose('run', '--rm', '--no-deps', '-T', '--entrypoint', 'sh', 'api', '-c', write)
        output = test.script(*again, ok=False, PP_LICENSE_KEY=KEY + '2')
        assert expected in output, (expected, output)
    # Once the license works, the same command finishes the installation.
    test.compose('run', '--rm', '--no-deps', '-T', '--entrypoint', 'rm', 'api', '/data/refuse')
    test.script(*again, PP_LICENSE_KEY=KEY + '2')

    # An installation that never worked goes on with the newest version. Data that was kept stays with its own.
    mark = test.folder / '.pennypusher'
    test.script('uninstall', '--yes', folder=test.folder)
    test.hide('2.65.0')
    output = test.script(*again)
    assert 'goes on with version' not in output and test.version() == '2.63.0', output
    test.compose('down')
    mark.write_text(mark.read_text().replace('state=installed', 'state=unfinished'))
    output = test.script(*again)
    assert 'goes on with version 2.64.0-beta instead of 2.63.0' in output and test.version() == '2.64.0', output
    assert test.settings()['SERVER_IMAGE_TAG'] == '2.64.0-beta'
    test.hide()
    test.script('uninstall', '--yes', folder=test.folder)
    assert 'no PennyPusher in' in test.script('uninstall', '--yes', '--dir', test.home, ok=False)
    test.say('a refused license is explained')


def questions(test):
    """The same with a person who answers, makes mistakes and changes their mind."""
    if SHELL != 'bash':
        return
    test.hide('2.64.0', '2.65.0')
    busy = str(test.portal_port)
    answers = [
        KEY + '9', KEY + '1',  # a wrong key, then the right one
        'yes',  # terms
        '2',  # custom
        str(test.home), str(test.folder),  # a folder that isn't allowed, then a good one
        '1', '1',  # server and web version
        '1',  # SQLite
        busy, str(test.port),  # a port in use, then a free one
        '2', 'http://wrong', 'https://money.example.test/',  # behind a proxy
        '1',  # documents on this computer
        '', '', '25', '4',  # places, and an hour that doesn't exist
        '1',  # administrator by link
        'y',
    ]  # fmt: skip
    output = test.script('install', answers=answers, PP_LICENSE_KEY='')
    settings = test.settings()
    assert settings['SERVER_URL'] == 'https://money.example.test' and settings['BACKUP_HOUR'] == '4', settings
    assert settings['LOKSTEP_LICENSE_KEY'] == KEY + '1' and settings['PORT'] == str(test.port)
    assert 'https://money.example.test/setup#token=' in output, output[-2500:]
    assert 'example.test' not in ''.join(path.read_text() for path in (test.folder / 'logs').iterdir())
    # Someone who changes their mind and then names a folder that is in use.
    before = (test.folder / '.env').read_text()
    second = ['1', '1', 'n', str(test.folder)]
    output = test.script('install', answers=['yes', *second], ok=False)
    assert 'already installed' in output and (test.folder / '.env').read_text() == before, output[-1500:]
    test.say('custom installation works')
    test.hide('2.65.0')
    test.script('update', answers=['n'], folder=test.folder, ok=False)
    assert test.version() == '2.63.0'
    test.script('uninstall', answers=['2', 'no'], folder=test.folder, ok=False)
    assert test.version() == '2.63.0'
    test.script('uninstall', answers=['2', 'delete my data', 'n'], folder=test.folder)
    assert not test.folder.exists()
    test.say('removed after a second thought')


def newer_scripts(test):
    """A newer release of the scripts: for the next update, and while PennyPusher itself is up to date."""
    github = Releases(test.home / 'github')
    try:
        def says(value):
            return lambda text: text.replace('server {', f'server {{\n    add_header X-Setup {value} always;', 1)

        github.publish('9.0.1', says('one'))
        github.publish('9.0.2', lambda text: text + '\nthis is not for nginx\n')
        github.publish('9.0.0')

        def newest(version):
            (github.folder / 'latest/download/VERSION').write_text(f'{version}\n')

        def header():
            with urllib.request.urlopen(f'http://localhost:{test.port}/', timeout=20) as answer:
                return answer.headers.get('X-Setup')

        # As for everyone else: the files come from the releases.
        online = {'PP_RELEASES': github.link, 'PP_BUNDLE': ''}
        kind = 'sh' if SHELL == 'bash' else 'ps1'
        first = github.folder / 'download/v9.0.0'
        script = lambda: (test.folder / f'update.{kind}').read_text(encoding='utf-8-sig')  # noqa: E731
        mark = lambda: (test.folder / '.pennypusher').read_text()  # noqa: E731
        # The stable version, because for its beta that would be an update.
        stable = ('--server-version', '2.63.0', '--web-version', '3.40.0')
        test.hide('2.64.0', '2.65.0')
        test.script(
            'install', '--yes', '--accept-terms', '--dir', test.folder, '--port', test.port, '--database', 'sqlite', *stable,
            # install.ps1 only runs on another system than Windows with a bundle.
            folder=first, **{**online, **({} if SHELL == 'bash' else {'PP_BUNDLE': first / 'bundle'})}
        )
        assert '9.0.0' in script() and 'installer=9.0.0' in mark() and header() is None

        # Nothing new anywhere: nothing is downloaded.
        asked = len(github.asked)
        output = test.script('update', '--yes', folder=test.folder, **online)
        assert 'newest version' in output and [*github.asked[asked:]] == ['/latest/download/VERSION'], github.asked[asked:]

        # The scripts are newer. Looking changes nothing, nor does a run that nobody gave --yes. An older script is allowed.
        newest('9.0.1')
        output = test.script('update', '--check', folder=test.folder, **online)
        assert 'newer version of this script: 9.0.1' in output and '9.0.0' in script(), output
        output = test.script('update', folder=test.folder, **online)
        assert 'newer version of this script: 9.0.1' in output and '9.0.0' in script(), output
        test.script('update', '--yes', '--keep-script', folder=test.folder, **online)
        assert '9.0.0' in script() and header() is None
        output = test.script('update', '--yes', folder=test.folder, **online)
        assert 'setup files are version 9.0.1' in output and '9.0.1' in script() and 'installer=9.0.1' in mark(), output
        assert header() == 'one' and test.version() == '2.63.0' and test.users() is not None
        test.check_files()
        assert 'setup files' not in test.script('update', '--yes', folder=test.folder, **online)
        test.say('new setup files while nothing else is new')

        # Setup files that don't work are put back, and aren't tried again every night.
        newest('9.0.2')
        output = test.script('update', '--yes', folder=test.folder, ok=False, **online, PP_WAIT_SECONDS=25)
        assert 'runs with the old ones again' in output and header() == 'one' and 'installer=9.0.1' in mark(), output
        test.check_files()
        output = test.script('update', '--yes', folder=test.folder, **online)
        assert "didn't work here before" in output and header() == 'one', output
        test.say('survived broken setup files')

        # The same, but the power goes off while it waits. The files that worked must still be there.
        def away():
            try:
                return 'setup=changing' in mark() and not header()
            except OSError:
                return True

        marks = test.folder / '.pennypusher'
        marks.write_text(mark().replace('setup=failed-9.0.2', 'setup=finished'))
        test.cut_off(away, 'update', '--yes', folder=test.folder, **online)
        assert 'not for nginx' in (test.folder / 'nginx.conf.template').read_text() and 'setup=changing' in mark()
        # Looking, and a way back that isn't there, leave it as it is.
        output = test.script('update', '--check', folder=test.folder, **online)
        assert 'was stopped halfway' in output and 'setup=changing' in mark() and away(), output
        output = test.script('update', '--rollback', '--yes', folder=test.folder, ok=False, **online)
        assert 'nothing to go back to' in output and 'setup=changing' in mark() and (test.folder / 'setup-before').is_dir(), output
        # The worst case: the files from before don't work either, and somebody tried to repair it. A newer version does work.
        template, old = test.folder / 'nginx.conf.template', test.folder / 'setup-before'
        template.write_text(template.read_text() + '# my repair\n')
        (old / template.name).write_text((old / template.name).read_text() + '\nnor is this\n')
        total = hashlib.sha256((old / template.name).read_bytes()).hexdigest()
        (old / marks.name).write_text(re.sub('nginx_sum=.*', f'nginx_sum={total}', (old / marks.name).read_text()))
        github.publish('9.0.3', says('three'))
        output = test.script('update', '--yes', folder=test.folder, **online, PP_WAIT_SECONDS=25)
        assert 'Putting the old ones back first' in output and "doesn't answer with the old setup files" in output, output
        assert 'setup files are version 9.0.3' in output and header() == 'three' and 'installer=9.0.3' in mark(), output
        assert '# my repair' in (test.folder / 'nginx.conf.changed.template').read_text() and not old.exists()
        test.say('survived a power cut')

        # Somebody stopped PennyPusher, for example to restore a backup, which only needs redis and the database.
        github.publish('9.0.4', says('four'))
        test.compose('down')
        test.compose('up', '-d', 'redis')
        output = test.script('update', '--yes', folder=test.folder, **online)
        assert 'stays as it is' in output and test.compose('ps', '--services').stdout.split() == ['redis'], output
        test.compose('up', '-d', '--wait')
        output = test.script('update', '--yes', folder=test.folder, **online)
        assert 'setup files are version 9.0.4' in output and header() == 'four' and 'installer=9.0.4' in mark(), output
        test.say('left a stopped PennyPusher alone')

        # A setup file that somebody changed is left alone.
        before = template.read_text()
        template.write_text(before.replace('server {', 'server {\n    add_header X-Mine yes always;', 1))
        github.publish('9.0.5', says('five'))
        output = test.script('update', '--yes', folder=test.folder, **online)
        assert 'You changed nginx.conf.template' in output and 'X-Mine' in template.read_text(), output
        assert 'five' in (test.folder / 'nginx.conf.new.template').read_text() and 'installer=9.0.5' in mark()
        template.write_text(before)

        # With a new version of PennyPusher, the new script does the whole update. Going back asks nobody.
        github.publish('9.0.6')
        test.hide('2.65.0')
        output = test.script('update', '--yes', '--server-version', '2.64.0-beta', folder=test.folder, **online)
        assert 'Going on with version 9.0.6' in output and test.version() == '2.64.0', output
        assert '9.0.6' in script() and 'installer=9.0.6' in mark() and header() is None
        asked = len(github.asked)
        test.script('update', '--rollback', '--yes', folder=test.folder, **online)
        assert test.version() == '2.63.0' and len(github.asked) == asked and header() == 'four'
        test.say('updated and went back with newer scripts')

        # An old copy of the script, somewhere else. It updates, but doesn't bring back its old files.
        test.compose('down')
        output = test.script(
            'update', '--yes', '--keep-script', '--dir', test.folder, '--server-version', '2.64.0-beta', folder=first, **online
        )
        assert 'not running. Starting it' in output and test.version() == '2.64.0', output
        assert '9.0.5' in script() and 'installer=9.0.5' in mark() and header() == 'five'

        # Another version of the database needs a backup first, so it waits for an update.
        github.publish('9.0.7', compose=lambda text: text + '\n    image: mariadb:99\n')
        output = test.script('update', '--yes', folder=test.folder, **online)
        assert 'waits for the next update' in output and 'installer=9.0.5' in mark() and header() == 'five', output
        assert 'mariadb:99' not in (test.folder / 'compose.yml').read_text()
        assert 'waits for' not in test.script('update', '--yes', folder=test.folder, **online)
        test.say('an old script and another database version')
    finally:
        github.close()


# --- getting ready ----------------------------------------------------------------------------------------------------


def tag_images():
    """The names the scripts use, on images made here."""
    versions = {'2.63.0-beta': 'base', '2.63.0': 'base', '2.64.0-beta': 'newer', '2.65.0-beta': 'broken'}
    for version, kind in versions.items():
        sh('docker', 'tag', f'pp-test-server:{kind}', f'{SERVER}:{version}')
    for version in ('3.40.0', '3.40.0-beta', '3.41.0-beta', '3.42.0-beta'):
        sh('docker', 'tag', 'pp-test-web', f'{WEB}:{version}')


def build_images():
    stub = ROOT / 'tests/stub'
    if not REAL:
        kinds = {'base': ('2.63.0', 1, ''), 'newer': ('2.64.0', 2, ''), 'broken': ('2.65.0', 3, 'yes')}
        for kind, (version, migrations, broken) in kinds.items():
            sh('docker', 'build', '-q', '-t', f'pp-test-server:{kind}', '--build-arg', f'VERSION={version}',
               '--build-arg', f'MIGRATIONS={migrations}', '--build-arg', f'BROKEN={broken}', stub)
    # Built, not only tagged: kind can't load an image for several platforms of which just one was downloaded.
    sh('docker', 'build', '-q', '--pull', '-t', 'pp-test-web', '-', input=f'FROM {REAL_WEB}\n')
    tag_images()


SCENARIOS = [sqlite, mariadb, external, refusals, questions, newer_scripts]


def main():
    wanted = sys.argv[1:] or [scenario.__name__ for scenario in SCENARIOS]
    sh(ROOT / 'scripts/build.sh', '0.0.0-test')
    build_images()

    def run(item):
        number, scenario = item
        test, started = Scenario(scenario.__name__, number), time.time()
        try:
            scenario(test)
            return f'✓ {scenario.__name__} ({time.time() - started:.0f} s)', True
        except Exception as error:  # noqa: BLE001 - every scenario has to report
            here = [f for f in traceback.extract_tb(error.__traceback__) if f.filename == __file__][-1]
            return f'✗ {scenario.__name__}, line {here.lineno}: {here.line}\n{type(error).__name__}: {error}', False
        finally:
            test.close()

    chosen = [(n, scenario) for n, scenario in enumerate(SCENARIOS) if scenario.__name__ in wanted]
    with ThreadPoolExecutor(int(os.environ.get('PP_TEST_JOBS', len(chosen)))) as pool:
        results = list(pool.map(run, chosen))
    print('\n' + '\n'.join(text for text, _ in results))
    return 0 if all(fine for _, fine in results) else 1


if __name__ == '__main__':
    sys.exit(main())
