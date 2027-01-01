"""
Behaves like the server as far as the scripts can see: roles, health, the setup token, accounts, backup and restore.
Its data is one JSON document, in SQLite's place or in a table of the MariaDB or MySQL database.
"""

import io
import json
import os
import signal
import sys
import tarfile
import time
import uuid
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

VERSION, MIGRATIONS = os.environ['STUB_VERSION'], int(os.environ['STUB_MIGRATIONS'])
LOCAL = os.environ.get('LOCAL_DB') == 'true'
DATA, MEDIA, BACKUPS = Path('/data'), Path('/app/media'), Path('/backups')


class Store:
    def __init__(self):
        if not LOCAL:
            import pymysql

            sys.path.insert(0, '/app/configuration')
            from database import tls_options

            env = os.environ
            self.connection = pymysql.connect(
                host=env['DB_HOST'], port=int(env['DB_PORT']), user=env['DB_USER'], password=env['DB_PASSWORD'],
                database=env['DB_NAME'], autocommit=True, **tls_options(env),
            )

    def sql(self, text, *values):
        with self.connection.cursor() as cursor:
            cursor.execute(text, values)
            return cursor.fetchall()

    def read(self):
        if LOCAL:
            path = DATA / 'pennypusher.sqlite3'
            return json.loads(path.read_text()) if path.exists() else None
        if not self.sql("SHOW TABLES LIKE 'stub'"):
            return None
        return json.loads(self.sql('SELECT data FROM stub')[0][0])

    def write(self, data):
        if LOCAL:
            return (DATA / 'pennypusher.sqlite3').write_text(json.dumps(data))
        self.sql('CREATE TABLE IF NOT EXISTS stub (data LONGTEXT)')
        self.sql('DELETE FROM stub')
        self.sql('INSERT INTO stub VALUES (%s)', json.dumps(data))


def log(text):
    # The real server prints these to the same place as its answers.
    print(f'2026-12-31 00:00:00,000 INFO [-] stub: {text}')


def init(store):
    if os.environ.get('LOKSTEP_LICENSE_KEY', '').endswith('2') and (DATA / 'refuse').exists():
        reason = (DATA / 'refuse').read_text().strip() or 'SOMETHING_NEW'
        print(f'2026-12-31 ERROR lokstep-runtime refused to start: {reason}: a detail', file=sys.stderr, flush=True)
        sys.exit(3)
    data = store.read() or {'users': [], 'migrations': 0, 'machine': str(uuid.uuid4())}
    data['migrations'] = max(data['migrations'], MIGRATIONS)
    store.write(data)
    (Path('/app/staticfiles') / 'stub.css').write_text('body{}')
    if not data['users'] and not (DATA / 'setup-token').exists():
        (DATA / 'setup-token').write_text('stub-token-123')


class Server(BaseHTTPRequestHandler):
    def do_GET(self):
        ready = not os.environ['STUB_BROKEN']
        status, body = 200, {'status': 'ok'}
        # Like the real one, it only answers to its own names.
        names = {'localhost', '127.0.0.1', 'api', *(urlsplit(url).hostname for url in os.environ.get('SERVER_URL', '').split(','))}
        if self.headers.get('Host', '').rsplit(':', 1)[0] not in names:
            self.send_response(400)
            return self.end_headers()
        if self.path == '/api/health/ready':
            status = 200 if ready else 503
            body = {'status': 'ready' if ready else 'not_ready', 'api_version': VERSION, 'checks': {'database': 'ok'}}
        if self.path == '/ping/':
            body = {'version': VERSION}
        payload = json.dumps(body).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, *_):
        pass


def backup(store):
    data = store.read()
    archive = BACKUPS / f'pennypusher-{datetime.now(timezone.utc):%Y%m%dT%H%M%S%f}-x.tar.gz'
    manifest = {'version': VERSION, 'migrations': data['migrations']}
    kept = {key: data[key] for key in ('users', 'migrations')}
    with tarfile.open(archive, 'w:gz') as tar:
        for name, content in (('manifest.json', manifest), ('data.json', kept)):
            payload = json.dumps(content).encode()
            info = tarfile.TarInfo(name)
            info.size = len(payload)
            tar.addfile(info, io.BytesIO(payload))
        tar.add(MEDIA, arcname='media')
    print(f'Backup written to {archive}')


def restore(store, archive, rebuild):
    with tarfile.open(archive) as tar:
        data = json.load(tar.extractfile('data.json'))
        now = store.read()
        if now['migrations'] > data['migrations'] and not rebuild:
            sys.exit('This backup is older than the database. Use --rebuild.')
        if MIGRATIONS != data['migrations']:
            sys.exit('This backup was made by another version.')
        store.write({**data, 'machine': now['machine']})
        for member in tar.getmembers():
            if member.isfile() and member.name.startswith('media/'):
                target = MEDIA / member.name.removeprefix('media/')
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(tar.extractfile(member).read())


def main(command, *rest):
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    role = os.environ.get('SERVICE_ROLE', 'api')
    if command == 'start' and role in ('worker', 'beat'):
        while True:
            time.sleep(60)
    if command == 'start' and role == 'api':
        return ThreadingHTTPServer(('', 8000), Server).serve_forever()
    store = Store()
    log('Runtime configuration')
    if command == 'start':
        init(store)
        if role == 'all':
            ThreadingHTTPServer(('', 8000), Server).serve_forever()
    elif command == 'backup':
        backup(store)
    elif command == 'restore':
        restore(store, rest[0], '--rebuild' in rest)
    elif command == 'machine_id':
        print(store.read()['machine'])
    elif command == 'create_admin':
        password, again = sys.stdin.readline().strip(), sys.stdin.readline().strip()
        data = store.read()
        if rest[0] in data['users']:
            sys.exit(f'"{rest[0]}" already exists.')
        if len(password) < 12 or password != again:
            sys.exit('The passwords do not match.')
        store.write({**data, 'users': [*data['users'], rest[0]]})
        print(f'Created administrator {rest[0]}.')
    elif command == 'test_users':
        print('USERS ' + ' '.join(sorted(store.read()['users'])))
    else:
        sys.exit(f'Unknown command: {command}')


main(*sys.argv[1:])
