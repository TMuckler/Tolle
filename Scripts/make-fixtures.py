#!/usr/bin/env python3
"""Small original fixtures; no book text fetched at runtime."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
root = Path(__file__).resolve().parents[1] / 'TestBooks'
container = '<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/book.opf"/></rootfiles></container>'
chapter = '''<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" lang="en"><head><title>Reading specimen</title></head><body><h1>Take up and read</h1><p>Polytonic Greek: Ἐν ἀρχῇ ἦν ὁ λόγος. Pointed Hebrew: <span lang="he" dir="rtl">בְּרֵאשִׁית בָּרָא אֱלֹהִים</span>. Ĕlōhîm and Theos.</p><p>A note<a epub:type="noteref" href="notes.xhtml#n1"><sup>1</sup></a> and a <a href="chapter.xhtml#end">cross-reference</a>.</p><p><img src="map.svg" alt="A simple specimen map"/></p>''' + ''.join(f'<p>Passage {i}. Take up and read. The quiet reader follows the words across the page, pausing to consider their meaning. A book remains a file, and its words remain before the reader.</p>' for i in range(120)) + '<p id="end">The last passage.</p></body></html>'
for name, version, extra in [('MixedScripts', '3.0', ''), ('EPUB2', '2.0', ''), ('FixedLayout', '3.0', '<meta property="rendition:layout">pre-paginated</meta>'), ('MissingTOC', '3.0', '')]:
    with ZipFile(root / (name+'.epub'), 'w', ZIP_DEFLATED) as z:
        z.writestr('mimetype', 'application/epub+zip', compress_type=0)
        z.writestr('META-INF/container.xml', container)
        z.writestr('OEBPS/book.opf', f'''<package xmlns="http://www.idpf.org/2007/opf" version="{version}" unique-identifier="uid"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Reader specimen</dc:title><dc:creator>Test Author</dc:creator><dc:language>en</dc:language><dc:identifier id="uid">urn:tolle:test:{name}</dc:identifier>{extra}</metadata><manifest><item id="c" href="chapter.xhtml" media-type="application/xhtml+xml"/><item id="n" href="notes.xhtml" media-type="application/xhtml+xml"/><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="{'nav' if name not in ('MissingTOC','EPUB2') else ''}"/><item id="ncx" href="toc.ncx" media-type="{'application/x-dtbncx+xml' if name != 'MissingTOC' else 'text/plain'}"/></manifest><spine toc="{'ncx' if name != 'MissingTOC' else ''}"><itemref idref="c"/><itemref idref="n"/></spine></package>''')
        z.writestr('OEBPS/chapter.xhtml', chapter)
        z.writestr('OEBPS/notes.xhtml', '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><body><h1>Notes</h1><aside id="n1" epub:type="footnote"><p>This is a note, with λόγος and אֱלֹהִים. <a href="chapter.xhtml">↩</a></p></aside></body></html>')
        z.writestr('OEBPS/nav.xhtml', '<html xmlns:epub="http://www.idpf.org/2007/ops"><body><nav epub:type="toc"><ol><li><a href="chapter.xhtml">Reading specimen</a><ol><li><a href="chapter.xhtml#end">Last passage</a></li></ol></li><li><a href="notes.xhtml">Notes</a></li></ol></nav></body></html>')
        z.writestr('OEBPS/toc.ncx', '<ncx><navMap><navPoint id="c"><navLabel><text>EPUB 2 specimen</text></navLabel><content src="chapter.xhtml"/></navPoint></navMap></ncx>')
        z.writestr('OEBPS/map.svg', '<svg xmlns="http://www.w3.org/2000/svg" width="400" height="180"><rect width="400" height="180" fill="#d8c7a0"/><path d="M0 90 Q100 0 200 90 T400 90" fill="none" stroke="#46738b" stroke-width="20"/><text x="20" y="160">A river through the land</text></svg>')
(root/'Broken.epub').write_bytes(b'This is deliberately not a ZIP archive.')

# Encryption fixtures use deterministic dummy font bytes, not redistributed fonts.
import hashlib
for name, algorithm, identifier, target in [
    ('IDPFFont', 'http://www.idpf.org/2008/embedding', 'urn:test:font', 'font.otf'),
    ('AdobeFont', 'http://ns.adobe.com/pdf/enc#RC', 'urn:uuid:12345678-1234-5678-9abc-def012345678', 'font.otf'),
    ('EncryptedChapter', 'http://www.idpf.org/2008/embedding', 'urn:test:font', 'chapter.xhtml'),
    ('Protected', 'http://www.w3.org/2001/04/xmlenc#aes128-cbc', 'urn:test:drm', 'chapter.xhtml'),
]:
    with ZipFile(root/'MixedScripts.epub') as source, ZipFile(root/(name+'.epub'),'w',ZIP_DEFLATED) as out:
        for item in source.infolist():
            content = source.read(item.filename)
            if item.filename == 'OEBPS/book.opf':
                content = content.decode().replace('urn:tolle:test:MixedScripts',identifier).replace('</manifest>','<item id="font" href="font.otf" media-type="font/otf"/></manifest>').encode()
            out.writestr(item.filename,content)
        out.writestr('META-INF/encryption.xml',f'<encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><EncryptedData xmlns="http://www.w3.org/2001/04/xmlenc#"><EncryptionMethod Algorithm="{algorithm}"/><CipherData><CipherReference URI="OEBPS/{target}"/></CipherData></EncryptedData></encryption>')
        if target == 'font.otf':
            data=bytearray(range(256))*8
            key = hashlib.sha1(identifier.encode()).digest() if name == 'IDPFFont' else bytes.fromhex(identifier.removeprefix('urn:uuid:').replace('-',''))
            for i in range(1040 if name == 'IDPFFont' else 1024): data[i] ^= key[i%len(key)]
            out.writestr('OEBPS/font.otf',data)
with ZipFile(root/'MixedScripts.epub') as source,ZipFile(root/'Rights.epub','w',ZIP_DEFLATED) as out:
    for item in source.infolist():out.writestr(item.filename,source.read(item.filename))
    out.writestr('META-INF/rights.xml','<rights/>')

with ZipFile(root/'MixedScripts.epub') as source, ZipFile(root/'Scripture.epub','w',ZIP_DEFLATED) as out:
    for item in source.infolist():
        content=source.read(item.filename)
        if item.filename=='OEBPS/book.opf':content=content.replace(b'urn:tolle:test:MixedScripts',b'urn:tolle:test:Scripture')
        if item.filename=='OEBPS/chapter.xhtml':
            content='''<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" lang="en"><head><title>Scripture references</title></head><body>
            <h1>Scripture references</h1><p id="simple">John 3:16</p>
            <p id="formatted">See <strong>Romans</strong> 8:1, 4, 28.</p>
            <p id="linked"><a epub:type="noteref" href="notes.xhtml#n1">Matt 17:21</a></p>
            <p id="collision">Mark my words. This is 5. Mark 3:16.</p>
            <p>Gen 3 and Ps 23.</p><p>Rom 8:1 (vv. 5–7)</p><p>John 3:16–4:2.</p>
            </body></html>'''.encode()
        out.writestr(item.filename,content)

# Reproduce a common cover wrapper whose publisher deliberately disables aspect preservation.
with ZipFile(root/'MixedScripts.epub') as source, ZipFile(root/'PortraitCover.epub','w',ZIP_DEFLATED) as out:
    for item in source.infolist():
        content=source.read(item.filename)
        if item.filename=='OEBPS/book.opf':
            content=content.replace(b'urn:tolle:test:MixedScripts',b'urn:tolle:test:PortraitCover').replace(b'</manifest>',b'<item id="cover" href="portrait.svg" media-type="image/svg+xml"/></manifest>')
        if item.filename=='OEBPS/chapter.xhtml':
            content=b'<html xmlns="http://www.w3.org/1999/xhtml"><head><title>Portrait cover</title></head><body><div><svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="100%" height="100%" viewBox="0 0 470 700" preserveAspectRatio="none"><image width="470" height="700" xlink:href="portrait.svg"/></svg></div></body></html>'
        out.writestr(item.filename,content)
    out.writestr('OEBPS/portrait.svg','<svg xmlns="http://www.w3.org/2000/svg" width="470" height="700" viewBox="0 0 470 700"><rect width="470" height="700" fill="#171f28"/><text x="235" y="300" text-anchor="middle" font-size="42" fill="#f8f1e3">A Portrait Cover</text></svg>')

# Original text with the numbered-file/backlink structure used by older commentary EPUBs.
with ZipFile(root/'MixedScripts.epub') as source, ZipFile(root/'LegacyNotes.epub','w',ZIP_DEFLATED) as out:
    for item in source.infolist():
        content=source.read(item.filename)
        name=item.filename
        if name=='OEBPS/book.opf':
            content=content.replace(b'urn:tolle:test:MixedScripts',b'urn:tolle:test:LegacyNotes').replace(b'notes.xhtml',b'part0020.html')
        if name=='OEBPS/chapter.xhtml':
            content=content.replace(b'<a epub:type="noteref" href="notes.xhtml#n1"><sup>1</sup></a>',b'<a id="Ref-FTN-799" href="part0020.html#FTN-799"><sup>799</sup></a>')
        if name=='OEBPS/notes.xhtml':
            name='OEBPS/part0020.html'
            content=b'<html xmlns="http://www.w3.org/1999/xhtml"><body><div class="fmtx1"><a id="FTN-799" href="chapter.xhtml#Ref-FTN-799">799</a><div class="tx2">The complete original note, including its explanation.</div></div><div><a id="FTN-800" href="chapter.xhtml#Ref-FTN-800">800</a><div>The following note must not appear.</div></div></body></html>'
        out.writestr(name,content)
