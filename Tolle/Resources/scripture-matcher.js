/* Pure, DOM-independent matcher. The same code runs in WebKit and JavaScriptCore tests. */
(() => {
'use strict';
const separators = '[^\\p{L}\\p{N}]*';
const escape = s => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
function normalizeAlias(value) {
    return value.trim()
        .replace(/^(III|II|I)\s+(?=\p{L})/iu, (_, roman) => ({i:'1',ii:'2',iii:'3'})[roman.toLowerCase()])
        .replace(/^(first|second|third)/iu, (_, word) => ({first:'1',second:'2',third:'3'})[word.toLowerCase()])
        .replace(/[^\p{L}\p{N}]/gu, '').toLowerCase();
}
function create(catalog, verseIndex, collisionRules) {
    const aliases = new Map(), fullNames = new Set();
    for (const book of catalog.books) {
        fullNames.add(normalizeAlias(book.name));
        for (const alias of book.aliases) aliases.set(normalizeAlias(alias), book.id);
        aliases.set(normalizeAlias(book.name), book.id);
    }
    const collisions = new Set(collisionRules.requireCapitalAndChapterVerse.map(normalizeAlias));
    const chapterExceptions = new Set((collisionRules.chapterOnlyAliases || []).map(normalizeAlias));
    function aliasPattern(alias) {
        const rest = Array.from(alias).map(escape).join(separators);
        if (!/^[123]/.test(alias)) return rest;
        const numeral = alias[0], roman = ['', 'I', 'II', 'III'][Number(numeral)];
        const ordinal = ['', 'First', 'Second', 'Third'][Number(numeral)];
        const tail = Array.from(alias.slice(1)).map(escape).join(separators);
        // Ordinals are normalized before punctuation is removed. Roman forms require whitespace.
        return `(?:${numeral}${separators}|${ordinal}${separators}|${roman}\\s+)${tail}`;
    }
    const patterns = [...aliases.keys()].sort((a,b) => b.length-a.length).map(aliasPattern);
    const explicit = new RegExp(`(?<![\\p{L}\\p{N}])(${patterns.join('|')})[.\\s]*(\\d{1,3})(?!\\d)(?:\\s*:\\s*(\\d{1,3})(?!\\d))?`, 'giu');
    const explicitStart = new RegExp(`^(?:${patterns.join('|')})[.\\s]*\\d{1,3}(?!\\d)`, 'iu');
    const chapterVerses = (bookID, chapter) => verseIndex.books[bookID]?.chapters[String(chapter)];
    function valid(bookID, range) {
        const start = chapterVerses(bookID, range.chapter);
        if (!start) return false;
        if (range.startVerse === null) return true;
        const endChapter = range.endChapter ?? range.chapter, endVerse = range.endVerse ?? range.startVerse;
        return start.includes(range.startVerse) && !!chapterVerses(bookID,endChapter)?.includes(endVerse)
            && endChapter >= range.chapter && (endChapter !== range.chapter || endVerse >= range.startVerse);
    }
    function rangeSuffix(text, end, chapter, verse, limit = text.length) {
        const tail=text.slice(end, limit);
        const match=/^\s*[-–]\s*(?:(\d{1,3})\s*:\s*)?(\d{1,3})(?!\d)/u.exec(tail);
        if (!match) return {end,range:{chapter,startVerse:verse,endChapter:chapter,endVerse:verse},invalid:/^\s*[-–]\s*\d/u.test(tail)};
        return {end:end+match[0].length,range:{chapter,startVerse:verse,endChapter:match[1]?Number(match[1]):chapter,endVerse:Number(match[2])},invalid:false};
    }
    function continuation(text, end, bookID, ranges, limit = text.length) {
        let lastChapter=ranges.at(-1).endChapter ?? ranges.at(-1).chapter;
        while (ranges.length<256 && end<limit) {
            const next=/^\s*([;,])\s*(\d{1,3})(?!\d)(?:\s*:\s*(\d{1,3})(?!\d))?/u.exec(text.slice(end, limit));
            if (!next || (next[1]===';' && !next[3])) break;
            if (!next[3]) {
                const numberOffset = next[0].indexOf(next[2]);
                if (explicitStart.test(text.slice(end + numberOffset))) break;
            }
            const chapter=next[3]?Number(next[2]):lastChapter, verse=Number(next[3]||next[2]);
            const parsed=rangeSuffix(text,end+next[0].length,chapter,verse,limit);
            if (parsed.invalid || !valid(bookID,parsed.range) || /[\p{L}\p{N}:]/u.test(text[parsed.end]||'')) break;
            ranges.push(parsed.range);end=parsed.end;lastChapter=parsed.range.endChapter;
        }
        return end;
    }
    function isCollision(raw, normalized) {
        return collisions.has(normalized) || (collisionRules.romanOnePlusSingleLetter && /^i\s+/i.test(raw) && /^1\p{L}$/u.test(normalized));
    }
    function find(text) {
        const results=[];explicit.lastIndex=0;let match;
        while ((match=explicit.exec(text))) {
            const raw=match[1], normalized=normalizeAlias(raw), bookID=aliases.get(normalized);
            if (!bookID) continue;
            const chapter=Number(match[2]), verse=match[3]?Number(match[3]):null;
            const collision=isCollision(raw,normalized), firstLetter=raw.match(/\p{L}/u)?.[0];
            if (collision && (verse===null || !firstLetter || firstLetter===firstLetter.toLowerCase())) continue;
            const letterCount=(normalized.match(/\p{L}/gu)||[]).length;
            if (verse===null && !fullNames.has(normalized) && letterCount<3 && !chapterExceptions.has(normalized)) continue;
            let parsed=verse===null ? {end:explicit.lastIndex,range:{chapter,startVerse:null,endChapter:null,endVerse:null},invalid:/^\s*[-–:]\s*\d/u.test(text.slice(explicit.lastIndex))} : rangeSuffix(text,explicit.lastIndex,chapter,verse);
            if (parsed.invalid || !valid(bookID,parsed.range) || /[\p{L}\p{N}:]/u.test(text[parsed.end]||'')) continue;
            const ranges=[parsed.range];
            const end=verse===null?parsed.end:continuation(text,parsed.end,bookID,ranges);
            results.push({start:match.index,end,text:text.slice(match.index,end),reference:{bookID,ranges}});
            explicit.lastIndex=end;
        }
        // v./vv. only inherit across punctuation/whitespace immediately after an identified reference.
        const relative=[];
        for(let i=0;i<results.length;i++) {
            const source=results[i], limit=results[i+1]?.start ?? text.length;
            let end=source.end, chapter=source.reference.ranges.at(-1).endChapter ?? source.reference.ranges.at(-1).chapter;
            while(end<limit) {
                const next=/^([\s()[\]{}.,:;]*)(vv?\.)\s*(\d{1,3})(?!\d)/iu.exec(text.slice(end,limit));
                if (!next) break;
                const start=end+next[1].length, parsed=rangeSuffix(text,end+next[0].length,chapter,Number(next[3]),limit);
                if(parsed.invalid || !valid(source.reference.bookID,parsed.range) || /[\p{L}\p{N}:]/u.test(text[parsed.end]||'')) break;
                const ranges=[parsed.range];end=continuation(text,parsed.end,source.reference.bookID,ranges,limit);
                relative.push({start,end,text:text.slice(start,end),reference:{bookID:source.reference.bookID,ranges}});
                chapter=ranges.at(-1).endChapter;
            }
        }
        return results.concat(relative).sort((a,b)=>a.start-b.start);
    }
    return {find};
}
globalThis.ScriptureReferenceFinder={create,normalizeAlias};
})();
