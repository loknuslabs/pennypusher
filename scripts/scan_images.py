#!/usr/bin/env python3
"""
Scans the newest published images with Trivy and writes the numbers into docs/trust/security.md.

    python3 scripts/scan_images.py

Needs Docker. The images are public, so it signs in nowhere. A version that isn't there yet is left out.
"""

import json
import re
import subprocess
import sys
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PAGE = ROOT / 'docs/trust/security.md'
OWNER = 'loknuslabs'
IMAGES = {'Server': 'pennypusher-background-services', 'Web client': 'pennypusher-web-client'}
# 0.77.0. By digest, because Trivy's tags were once replaced with malicious ones.
TRIVY = 'ghcr.io/aquasecurity/trivy@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36'
LEVELS = ('CRITICAL', 'HIGH', 'MEDIUM', 'LOW')
TAG = re.compile(r'(\d+)\.(\d+)\.(\d+)(-beta)?')


def get(address, token=''):
    request = urllib.request.Request(address, headers={'Authorization': f'Bearer {token}'} if token else {})
    with urllib.request.urlopen(request, timeout=30) as answer:
        return json.load(answer)


def newest_tags(package):
    """The newest beta and the newest stable version."""
    try:
        token = get(f'https://ghcr.io/token?scope=repository:{OWNER}/{package}:pull')['token']
        tags = get(f'https://ghcr.io/v2/{OWNER}/{package}/tags/list?n=1000', token)['tags']
    except urllib.error.HTTPError as error:
        if error.code in (401, 403, 404):
            return []  # not public yet
        raise
    found = {}
    for tag in tags:
        match = TAG.fullmatch(tag)
        if match:
            channel, version = match[4] or '', tuple(map(int, match.groups()[:3]))
            found[channel] = max(found.get(channel, ((0,), '')), (version, tag))
    return [tag for _, tag in sorted(found.values(), reverse=True)]


def scan(image):
    command = ['docker', 'run', '--rm', TRIVY, 'image', '--quiet', '--scanners', 'vuln', '--format', 'json', image]
    report = json.loads(subprocess.run(command, check=True, capture_output=True, text=True).stdout)
    counts, fixable = dict.fromkeys(LEVELS, 0), 0
    seen = set()
    for result in report.get('Results') or []:
        for item in result.get('Vulnerabilities') or []:
            key = (item['VulnerabilityID'], item['PkgName'])
            if key in seen or item['Severity'] not in counts:
                continue
            seen.add(key)
            counts[item['Severity']] += 1
            fixable += bool(item.get('FixedVersion')) and item['Severity'] in LEVELS[:2]
    return counts, fixable


def table():
    rows, urgent = [], []
    for name, package in IMAGES.items():
        for tag in newest_tags(package):
            counts, fixable = scan(f'ghcr.io/{OWNER}/{package}:{tag}')
            rows.append(f'| {name} {tag} | ' + ' | '.join(str(counts[level]) for level in LEVELS) + f' | {fixable} |')
            if fixable:
                urgent.append(f'{package}:{tag} has {fixable} serious vulnerabilities with a fix')
    if not rows:
        return 'There are no published versions yet.', urgent
    today = datetime.now(timezone.utc).strftime('%B %-d, %Y')
    head = '| Version | Critical | High | Medium | Low | Serious, with a fix |\n| --- | --- | --- | --- | --- | --- |\n'
    after = (
        '\n\n"Serious, with a fix" counts the critical and high ones that a newer version of that software repairs. '
        'When it is not 0, a new version of PennyPusher is on its way.'
    )
    return f'Last scan: {today}.\n\n{head}' + '\n'.join(rows) + after, urgent


def main():
    text = PAGE.read_text(encoding='utf-8')
    new, urgent = table()
    start, end = '<!-- scan:start -->', '<!-- scan:end -->'
    before, rest = text.split(start)
    PAGE.write_text(before + start + '\n' + new + '\n' + end + rest.split(end)[1], encoding='utf-8')
    print(new)
    for line in urgent:
        print(f'::warning::{line}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
