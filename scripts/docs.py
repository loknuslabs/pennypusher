#!/usr/bin/env python3
"""
Checks the docs, and writes the list of pages that pennypusher.net/docs reads.

    python3 scripts/docs.py            check, and write docs/pages.json
    python3 scripts/docs.py --check    only check; fails when docs/pages.json is not up to date

The site can show headings, lists, tables, code, note boxes (!!! note "Title"), tabs (=== "Title"), pictures from
docs/images and links. Anything else is refused here, so it never reaches the site.
"""

import json
import re
import sys
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / 'docs'
SITE = 'https://pennypusher.net/docs'
# How the folders of the server docs are called in the menu.
SECTIONS = {'configuration': 'Server settings', 'guides': 'Server guides', 'reference': 'Server reference'}
BOXES = {'note', 'tip', 'info', 'warning', 'danger'}


def without_code(text):
    """The same text with code blanked out, so what is in it isn't checked. Lines and columns stay."""

    def blank(match):
        return re.sub(r'[^\n]', ' ', match[0])

    text = re.sub(r'^( *)(```+).*?^\1\2 *$', blank, text, flags=re.M | re.S)
    return re.sub(r'(`+)(?!`).+?(?<!`)\1(?!`)', blank, text)


def anchor(heading):
    """The same as MkDocs makes, which the server docs are written for."""
    heading = re.sub(r'\[([^\]]*)\]\([^)]*\)|[`*]', r'\1', heading)
    heading = unicodedata.normalize('NFKD', heading).encode('ascii', 'ignore').decode()
    return re.sub(r'[-\s]+', '-', re.sub(r'[^\w\s-]', '', heading).strip().lower())


class Page:
    def __init__(self, path):
        self.path = path
        self.name = path.relative_to(DOCS).as_posix()
        self.text = path.read_text(encoding='utf-8')
        self.plain = without_code(self.text)
        self.headings = []
        for match in re.finditer(r'^(#{1,4}) .*$', self.plain, re.M):
            # From the text itself: code in a heading was blanked out.
            source = self.text[match.start() : match.end()].lstrip('#').strip()
            self.headings.append((len(match[1]), re.sub(r'[`*]|\[([^\]]*)\]\([^)]*\)', r'\1', source)))

    @property
    def title(self):
        return self.headings[0][1] if self.headings else ''

    @property
    def description(self):
        """The first ordinary paragraph, for search results."""
        for block in re.split(r'\n\s*\n', self.text.split('\n', 1)[-1]):
            block = block.strip()
            if block and not re.match(r'[#|>!=`\-*\d<\[]', block):
                block = re.sub(r'\[([^\]]*)\]\([^)]*\)', r'\1', re.sub(r'[`*]', '', ' '.join(block.split())))
                return block if len(block) <= 170 else block[:167].rsplit(' ', 1)[0] + '…'
        return self.title

    def anchors(self):
        found, result = {}, set()
        for _, heading in self.headings:
            name = anchor(heading)
            found[name] = found.get(name, 0) + 1
            result.add(name if found[name] == 1 else f'{name}_{found[name] - 1}')
        return result

    def problems(self, pages, newest):
        def at(match):
            return f'{self.name}:{self.plain.count(chr(10), 0, match.start()) + 1}'

        levels = [level for level, _ in self.headings]
        if levels[:1] != [1] or levels.count(1) != 1:
            yield f'{self.name}: needs one # heading, at the top'
        for match in re.finditer(r'<(?!!-- scan:|https?://)/?[a-zA-Z!][^>\n]*>', self.plain):
            yield f'{at(match)}: HTML is not shown on the site: {match[0][:40]}'
        for match in re.finditer(r'^ *(\?\?\?|:::|\[\^|\{[%:]|--8<--)', self.plain, re.M):
            yield f'{at(match)}: the site can\'t show {match[1]}'
        for match in re.finditer(r'^ *!!! (\w+)', self.plain, re.M):
            if match[1] not in BOXES:
                yield f'{at(match)}: no such box: {match[1]}. Use one of {", ".join(sorted(BOXES))}'
        for match in re.finditer(r'(!?)\[[^\]]*\]\(([^)\s]+)\)', self.plain):
            target, _, fragment = match[2].partition('#')
            if target.startswith(SITE):
                target = target[len(SITE) :].strip('/').replace('server/latest', f'server/{newest}', 1)
                if '/' in target and target.startswith('server/None'):
                    continue  # before the first version of the server is published
                other = pages.get(f'{target}.md' if target else 'index.md')
            elif re.match(r'\w+:', target):
                continue
            elif match[1]:
                if not (self.path.parent / target).resolve().is_file():
                    yield f'{at(match)}: there is no picture {target}'
                continue
            elif not target:
                other = self
            else:
                file = (self.path.parent / target).resolve()
                other = pages.get(file.relative_to(DOCS).as_posix()) if file.is_relative_to(DOCS) else None
            if other is None:
                yield f'{at(match)}: there is no page {match[2]}'
            elif fragment and fragment not in other.anchors():
                yield f'{at(match)}: {other.name} has no heading #{fragment}'


def about(page):
    return {
        'path': page.name.removesuffix('.md').removesuffix('index').rstrip('/'),
        'title': page.title,
        'description': page.description,
        'headings': [text for level, text in page.headings if level in (2, 3)],
    }


def number(version):
    return tuple(int(part) for part in version.split('.'))


def main():
    pages = {page.name: page for page in map(Page, sorted(DOCS.rglob('*.md')))}
    menu = json.loads((DOCS / 'menu.json').read_text(encoding='utf-8'))
    folders = sorted((DOCS / 'server').glob('*/version.json'), key=lambda file: number(file.parent.name), reverse=True)
    newest = folders[0].parent.name if folders else None

    problems = [problem for page in pages.values() for problem in page.problems(pages, newest)]
    listed = [name for section in menu for name in section['pages']]
    problems += [f'menu.json: there is no page {name}' for name in listed if name not in pages]
    problems += [f'{name}: not in menu.json' for name in pages if name not in listed and not name.startswith('server/')]
    if problems:
        print('\n'.join(problems))
        return 1

    versions = []
    for file in folders:
        details, sections = json.loads(file.read_text(encoding='utf-8')), {}
        for name in details['pages']:
            page = pages[f'server/{file.parent.name}/{name}']
            sections.setdefault(SECTIONS[name.split('/')[0]], []).append(about(page))
        versions.append({
            'id': file.parent.name,
            'version': details['version'],
            'channel': details['channel'],
            'menu': [{'title': title, 'pages': items} for title, items in sections.items()],
        })  # fmt: skip
    result = {
        'menu': [{'title': section['title'], 'pages': [about(pages[name]) for name in section['pages']]} for section in menu],
        'versions': versions,
    }
    text = json.dumps(result, indent=1, ensure_ascii=False) + '\n'
    target = DOCS / 'pages.json'
    if '--check' in sys.argv:
        if not target.is_file() or target.read_text(encoding='utf-8') != text:
            print('docs/pages.json is not up to date. Run: python3 scripts/docs.py')
            return 1
    else:
        target.write_text(text, encoding='utf-8')
    print(f'{len(pages)} pages are fine.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
