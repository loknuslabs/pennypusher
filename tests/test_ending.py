"""What the installers say about starting after a restart. The other tests never reach the end on a Mac or on Windows."""

import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SETTING = 'Start Docker Desktop when you sign in to your computer'


def function(path, name):
    """One function out of a script, up to the brace that closes it at the start of a line."""
    text = (ROOT / path).read_text(encoding='utf-8')
    return re.search(rf'^(?:function )?{re.escape(name)}(?:\(\))? {{\n.*?^}}$', text, re.M | re.S)[0]


def bash(system, web):
    script = f'''
        set -eu
        BOLD='' PLAIN='' DOCS=https://docs.test WEB_TAG={web}
        is_mac() {{ [ {system} = mac ]; }}
        note() {{ printf '%s\\n' "$1"; }}
        {function('installer/bash/install.sh', 'how_it_starts')}
        how_it_starts'''
    return subprocess.run(['bash', '-c', script], check=True, capture_output=True, text=True).stdout


def powershell(shell, windows, web):
    script = f'''
        Set-StrictMode -Version 2; $ErrorActionPreference = 'Stop'
        $OnWindows = ${windows}; $script:WebTag = '{web}'; $Docs = 'https://docs.test'
        function Note($Text) {{ Write-Host $Text }}
        {function('installer/powershell/install.ps1', 'Show-HowItStarts')}
        Show-HowItStarts'''
    command = [shell, '-NoProfile', '-NonInteractive', '-Command', script]
    return subprocess.run(command, check=True, capture_output=True).stdout.decode('utf-8', 'replace')


def main():
    if os.name != 'nt':
        assert SETTING in bash('mac', '1.0') and 'Bookmark' in bash('mac', '1.0')
        # On Linux, Docker starts by itself.
        assert 'Docker' not in bash('linux', '1.0') and '/manage/start' in bash('linux', '1.0')
        # Without the web client there is no address to open.
        assert bash('linux', '""') == '' and 'Bookmark' not in bash('mac', '""')
        print('✓ bash')
    for shell in filter(shutil.which, ('powershell', 'pwsh')):
        assert SETTING in powershell(shell, 'true', '1.0') and 'Start menu' in powershell(shell, 'true', '1.0')
        assert 'Docker' not in powershell(shell, 'false', '1.0') and 'Bookmark' in powershell(shell, 'false', '1.0')
        assert powershell(shell, 'false', '').strip() == ''
        print('✓', shell)
    # Both ends use them.
    assert '\n    how_it_starts\n' in function('installer/bash/install.sh', 'finish')
    assert '\n    Show-HowItStarts\n' in function('installer/powershell/install.ps1', 'Show-End')


if __name__ == '__main__':
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
    main()
