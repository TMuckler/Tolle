#!/usr/bin/env python3
"""Inspect the exact staged tree and safe untracked files before a release commit.

No third-party packages. Never prints credential values.
"""
import json
import re
import subprocess
import sys
import zipfile
from io import BytesIO
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ALLOWED = {'Resources/Bibles/KJV.json': 'KJV', 'Resources/Bibles/BSB.json': 'BSB'}
FIXTURES = {'AdobeFont', 'Broken', 'EPUB2', 'EncryptedChapter', 'FixedLayout',
            'IDPFFont', 'LegacyNotes', 'MissingTOC', 'MixedScripts', 'PortraitCover',
            'Protected', 'Rights', 'Scripture'}
SECRETS = [
    ('private key', rb'-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----'),
    ('GitHub token', rb'\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{30,})\b'),
    ('cloud credential', rb'\b(?:AKIA|ASIA)[A-Z0-9]{16}\b'),
    ('Google API credential', rb'\bAIza[A-Za-z0-9_-]{30,}\b'),
]


def candidates():
    try:
        staged = subprocess.check_output(['git', 'ls-files', '--stage', '-z'], cwd=ROOT).decode().split('\0')
        tracked = set()
        for entry in staged:
            if not entry:
                continue
            header, name = entry.split('\t', 1)
            mode, oid, stage = header.split()
            if stage != '0':
                raise ValueError('Resolve merge conflicts before validating.')
            tracked.add(name)
            if mode == '120000':
                raise ValueError('Symlink is not permitted in the release tree: ' + name)
            yield name, subprocess.check_output(['git', 'cat-file', 'blob', oid], cwd=ROOT)
        untracked = subprocess.check_output(['git', 'ls-files', '--others', '--exclude-standard', '-z'], cwd=ROOT).decode().split('\0')
        for name in untracked:
            if name and name not in tracked:
                path = ROOT / name
                if path.is_symlink():
                    raise ValueError('Symlink is not permitted: ' + name)
                yield name, path.read_bytes()
    except subprocess.CalledProcessError:
        raise ValueError('Run this check inside the prepared Git repository.')


def check_json(name, data, errors):
    try:
        obj = json.loads(data)
    except (ValueError, UnicodeError):
        errors.append(name + ': malformed JSON')
        return
    if isinstance(obj, dict) and 'translation' in obj and 'books' in obj:
        if ALLOWED.get(name) != obj.get('translation'):
            errors.append(name + ': translation data is outside the two-file allowlist')
    if name == 'Resources/BibleVerseIndex.json':
        if set(obj.get('missing', {})) != set(ALLOWED.values()):
            errors.append(name + ': index contains an unexpected translation identifier')


def main():
    errors = []
    found = set()
    count = 0
    for name, data in candidates():
        found.add(name)
        count += 1
        p = Path(name)
        if any(part in {'build', '.build', 'DerivedData', 'Translations', 'Imports', 'private', 'reports'} for part in p.parts):
            errors.append(name + ': private or generated directory must not be committed')
        if p.name.startswith('.env') or p.suffix.lower() in {'.sqlite', '.sqlite3', '.db', '.pem', '.key', '.p12', '.zip', '.mobileprovision'}:
            errors.append(name + ': sensitive or generated file type')
        if name.startswith('Resources/Bibles/') and name not in ALLOWED:
            errors.append(name + ': bundled Bible directory permits only KJV.json and BSB.json')
        for label, pattern in SECRETS:
            if re.search(pattern, data):
                errors.append(name + ': possible ' + label + ' (value suppressed)')
        if p.suffix.lower() == '.json':
            check_json(name, data, errors)
        if p.suffix.lower() == '.epub':
            if name != 'TestBooks/' + p.name or p.stem not in FIXTURES:
                errors.append(name + ': book is not an original allowlisted fixture')
            elif p.stem != 'Broken':
                try:
                    with zipfile.ZipFile(BytesIO(data)) as archive:
                        for member in archive.namelist():
                            if member.lower().endswith('.json'):
                                check_json(name + '!/' + member, archive.read(member), errors)
                except zipfile.BadZipFile:
                    errors.append(name + ': invalid archive')
    for name in ALLOWED:
        if name not in found:
            errors.append('Missing required bundled file: ' + name)
    readme = ROOT / 'README.md'
    if readme.exists() and '\u2014' in readme.read_text():
        errors.append('README.md: replace em dashes')
    if errors:
        print('\n'.join(errors))
        return 1
    print(f'PASS: {count} candidate files; only KJV and BSB translation data; no detected credential patterns.')
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except ValueError as error:
        print(str(error))
        sys.exit(1)
