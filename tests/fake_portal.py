"""
A stand-in for the license portal, for tests of the scripts. It answers like LokSTEP's two endpoints for installers.

    python3 tests/fake_portal.py 33090 portal.log

Keys: the one that ends in 1 allows beta, 2 allows stable only, 3 gets "too many tries", 4 a server error. All others are
refused. What was asked is written to the log, so a test can look at it.
"""

import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

APP = '9959acd2-75d7-46ee-8327-e2f6e1c7a6cf'
KEY = '00000000-0000-4000-8000-00000000000'
SERVER = [('2.65.0', 'beta'), ('2.64.0', 'beta'), ('2.63.0', 'beta'), ('2.63.0', 'stable'), ('2.62.0', 'dev')]
CLIENT = [('3.42.0', 'beta'), ('3.41.0', 'beta'), ('3.40.0', 'beta'), ('3.40.0', 'stable')]
# 3.42.0 is newer than any version that was recorded as working.
PAIRS = [('2.65.0', '3.41.0'), ('2.64.0', '3.41.0'), ('2.63.0', '3.40.0')]


class Portal(BaseHTTPRequestHandler):
    hidden = set()  # versions that aren't published yet; a test posts to /hide

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers['Content-Length'])) or '{}')
        if self.path == '/hide':
            Portal.hidden = set(body)
            return self.answer(200, {})
        self.server.log.write(json.dumps({'path': self.path, **body}) + '\n')
        self.server.log.flush()
        key = body.get('license_key', '')
        if key == KEY + '3':
            return self.answer(429, {'detail': 'Request was throttled.'})
        if key == KEY + '4':
            return self.answer(500, {})
        if body.get('app') != APP or key not in (KEY + '1', KEY + '2'):
            return self.answer(400, {'error': 'LICENSE_INVALID'})
        if self.path.endswith('/release/'):
            return self.answer(200, {'released': 1})
        channels = ['stable', 'beta'] if key.endswith('1') else ['stable']

        def listed(versions):
            return [
                {'version': version, 'channel': channel, 'released_at': '2026-12-31T00:00:00Z', 'image_digest': ''}
                for version, channel in versions
                if channel in [*channels, 'dev'] and version not in Portal.hidden
            ]

        pairs = [{'server': server, 'client': client} for server, client in PAIRS]
        self.answer(200, {'channels': channels, 'server': listed(SERVER), 'client': listed(CLIENT), 'pairs': pairs})

    def answer(self, status, body):
        payload = json.dumps(body, indent=1).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, *_):
        pass


if __name__ == '__main__':
    server = ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1])), Portal)
    server.log = open(sys.argv[2], 'a', encoding='utf-8')
    server.serve_forever()
