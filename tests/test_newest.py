"""
Whether a script goes on with the newest version of itself. Without Docker: the license is refused right after it.

    scripts/build.sh 0.0.0-test && python3 tests/test_newest.py
"""

import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from fake_github import ROOT, Releases

KEY = '00000000-0000-4000-8000-00000000000'
PORT = 33195
NEW, OLD = 'installer 9.0.1', 'installer 9.0.0'
REFUSED = 'without a working license key'


def main():
    home = Path(tempfile.mkdtemp(prefix='pp-newest-')).resolve()
    portal = subprocess.Popen([sys.executable, ROOT / 'tests/fake_portal.py', str(PORT), str(home / 'portal.log')])
    github = Releases(home / 'github')
    old, new = github.publish('9.0.0'), github.publish('9.0.1')
    shells = ['bash'] if os.name != 'nt' else []
    shells += filter(shutil.which, ('powershell', 'pwsh'))

    def run(shell, *options, answers=None, **environment):
        environment = {
            **{name: value for name, value in os.environ.items() if not name.startswith('PP_')},
            'PP_LICENSE_API': f'http://127.0.0.1:{PORT}', 'PP_RELEASES': github.link, 'PP_LICENSE_KEY': KEY + '9',
            'NO_COLOR': '1', **environment,
        }  # fmt: skip
        if answers:
            (home / 'answers').write_text('\n'.join(answers) + '\n')
            environment['PP_TEST_ANSWERS'] = str(home / 'answers')
        else:
            options = ('--yes', '--accept-terms', *options)
        # A name with a space and a quote, as people have.
        if shell == 'bash':
            command = ['bash', old / 'install.sh', '--dir', home / "Pat's files", *options]
        else:
            # Only for Windows, unless it is a test with a bundle.
            environment['PP_BUNDLE'] = environment.get('PP_BUNDLE') or str(ROOT / 'dist/bundle')
            renamed = [''.join(part.capitalize() for part in option[2:].split('-')) for option in options]
            command = [shell, '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', old / 'install.ps1']
            command += ['-Dir', home / "Pat's files", *('-' + name for name in renamed)]
        done = subprocess.run([str(part) for part in command], env=environment, capture_output=True, stdin=subprocess.DEVNULL, cwd=home)
        output = (done.stdout + done.stderr).decode('utf-8', 'replace')
        assert done.returncode == 1 and 'unbound' not in output, output
        return output

    def leftovers():
        return list(Path(tempfile.gettempdir()).glob('pennypusher[.-]*'))

    before = leftovers()
    try:
        for shell in shells:
            output = run(shell)
            assert 'newer version of this script: 9.0.1' in output and NEW in output and REFUSED in output, output
            # Once: the new one doesn't look again.
            assert output.count('newer version') == 1 and output.index(OLD) < output.index(NEW), output
            output = run(shell, '--keep-script')
            assert NEW not in output and 'newer version' not in output and REFUSED in output, output
            assert NEW not in run(shell, PP_KEEP_SCRIPT='yes')
            # Someone who is asked. What they type afterwards reaches the new script.
            output = run(shell, answers=['y', KEY + '9'], PP_LICENSE_KEY='')
            assert NEW in output and "key doesn't work" in output, output
            output = run(shell, answers=['n', KEY + '9'], PP_LICENSE_KEY='')
            assert NEW not in output and "key doesn't work" in output, output
            # Without an answer, or with one that isn't a version, it goes on.
            for link in ('http://127.0.0.1:1', f'{github.link}/download'):
                output = run(shell, PP_RELEASES=link)
                assert "GitHub didn't say" in output and REFUSED in output and NEW not in output, output
            # A download that isn't what was published is not used.
            name = 'install.sh' if shell == 'bash' else 'install.ps1'
            good = (new / name).read_bytes()
            (new / name).write_bytes(good + b'\necho hacked\n')
            output = run(shell)
            (new / name).write_bytes(good)
            assert 'not what was published' in output and 'hacked' not in output and NEW not in output, output
            assert REFUSED in output
            print('✓', shell)
        assert leftovers() == before, leftovers()
    finally:
        portal.terminate()
        github.close()
        shutil.rmtree(home, ignore_errors=True)


if __name__ == '__main__':
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
    main()
