"""What stops install.ps1 on Windows before Docker is needed, in Windows PowerShell 5.1 and PowerShell 7."""

import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
KEY = '00000000-0000-4000-8000-00000000000'
PORT = 33190


def main():
    home = Path(tempfile.mkdtemp(prefix='pp-windows-'))
    portal = subprocess.Popen([sys.executable, ROOT / 'tests/fake_portal.py', str(PORT), str(home / 'portal.log')])
    base = {
        **os.environ,
        'PP_LICENSE_API': f'http://127.0.0.1:{PORT}',
        'PP_BUNDLE': str(ROOT / 'dist/bundle'),
        'PP_LICENSE_KEY': KEY + '1',
    }
    accept = ['-Yes', '-AcceptTerms', '-Dir', str(home / 'My Penny Pusher')]
    cases = [
        (accept, {'PP_LICENSE_KEY': ''}, 'There is no license key'),
        (accept, {'PP_LICENSE_KEY': KEY + '9'}, 'without a working license key'),
        (accept, {'PP_LICENSE_KEY': KEY + '3'}, 'Too many tries'),
        (accept, {'PP_LICENSE_KEY': KEY + '4'}, 'has a problem right now'),
        (accept, {'PP_LICENSE_API': 'http://127.0.0.1:1'}, "can't be reached"),
        (['-Yes'], {}, 'terms have to be accepted'),
        ([*accept, '-Database', 'postgres'], {}, 'postgres'),
        ([*accept, '-Port', '99999'], {}, 'from 1 to 65535'),
        # GitHub's machines have Docker for Windows containers only.
        (accept, {}, 'Docker'),
    ]
    failed = 0
    try:
        for shell in ('powershell', 'pwsh'):
            for options, environment, expected in cases:
                command = [shell, '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', str(ROOT / 'dist/install.ps1'), *options]
                done = subprocess.run(command, env={**base, **environment}, capture_output=True, stdin=subprocess.DEVNULL)
                output = (done.stdout + done.stderr).decode('utf-8', 'replace')
                fine = done.returncode == 1 and expected in output and KEY not in output
                failed += not fine
                print('✓' if fine else '✗', shell, expected)
                if not fine:
                    print(done.returncode, output[-3000:])
            done = subprocess.run([shell, '-NoProfile', '-Command', f'Get-Help "{ROOT / "dist/install.ps1"}" -Detailed'], capture_output=True)
            assert b'LicenseFile' in done.stdout
    finally:
        portal.terminate()
    return 1 if failed else 0


if __name__ == '__main__':
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
    sys.exit(main())
