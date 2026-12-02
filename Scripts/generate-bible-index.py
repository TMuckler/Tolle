#!/usr/bin/env python3
"""Build a text-free union of actual verse numbers; runtime need not load every translation."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TRANSLATIONS = ('KJV', 'BSB')


def main():
    books = {}
    present = {}
    for translation in TRANSLATIONS:
        source = ROOT / 'Resources/Bibles' / (translation + '.json')
        bible = json.loads(source.read_text())
        present[translation] = {}
        for book in bible['books']:
            present[translation][book['id']] = {}
            destination = books.setdefault(book['id'], {'name': book['name'], 'chapters': {}})
            for chapter in book['chapters']:
                numbers = destination['chapters'].setdefault(str(chapter['chapter']), set())
                current = {verse['verse'] for verse in chapter['verses']}
                present[translation][book['id']][str(chapter['chapter'])] = current
                numbers.update(current)
    for book in books.values():
        book['chapters'] = {chapter: sorted(numbers) for chapter, numbers in book['chapters'].items()}
    catalog = ROOT / 'Resources/BibleBooks.json'
    if catalog.exists():
        for entry in json.loads(catalog.read_text())['books']:
            if entry['id'] in books:
                books[entry['id']]['name'] = entry['name']
    missing = {}
    for translation, available in present.items():
        missing[translation] = {}
        for book_id, book in books.items():
            absent = {chapter: sorted(set(numbers) - available.get(book_id, {}).get(chapter, set())) for chapter, numbers in book['chapters'].items()}
            absent = {chapter: numbers for chapter, numbers in absent.items() if numbers}
            if absent:
                missing[translation][book_id] = absent
    target = ROOT / 'Resources/BibleVerseIndex.json'
    content = json.dumps({'books': books, 'missing': missing}, ensure_ascii=False, separators=(',', ':')) + '\n'
    if not target.exists() or target.read_text() != content:
        target.write_text(content)
    print(f'Indexed {len(books)} books across {len(TRANSLATIONS)} translations.')


if __name__ == '__main__':
    main()
