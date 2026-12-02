(() => {
'use strict';
const post = (type, payload = {}) => window.webkit.messageHandlers.reader.postMessage({type, ...payload});
if (!document.head || !document.body) {
    const rootEl = document.documentElement;
    const isSVG = rootEl?.tagName?.toLowerCase() === 'svg';
    const html = document.createElementNS('http://www.w3.org/1999/xhtml', 'html');
    const head = document.createElementNS('http://www.w3.org/1999/xhtml', 'head');
    const body = document.createElementNS('http://www.w3.org/1999/xhtml', 'body');
    if (isSVG && rootEl) body.append(rootEl.cloneNode(true));
    html.append(head, body);
    if (rootEl) rootEl.replaceWith(html); else document.append(html);
}
const style = document.createElement('style'); document.head.append(style);
const viewport = document.createElement('div'); viewport.id = 'reader-viewport';
const content = document.createElement('main'); content.id = 'reader-content';
while (document.body.firstChild) content.append(document.body.firstChild);
viewport.append(content); document.body.append(viewport);
const publisherLanguage=document.documentElement.lang;
content.setAttribute('aria-label',document.title||'Book text');content.tabIndex=0;
let config = {}, configured = false, clampedMargins = false, page = 0, count = 1, columns = 1, pitch = 640, columnWidth = 600, gap = 48, anchor = 0, lastWidth = 0, lastHeight = 0;
let nodes = [], length = 0;
function collect() {
    nodes = []; length = 0;
    const walker = document.createTreeWalker(content, NodeFilter.SHOW_TEXT, {acceptNode(n) { return n.parentElement.closest('script,style') ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT; }});
    let n; while ((n = walker.nextNode())) { nodes.push({node:n, start:length}); length += n.length; }
}
function point(offset, allowEnd = false) {
    const maxOffset = allowEnd ? length : Math.max(0, length - 1);
    offset = Math.max(0, Math.min(maxOffset, offset));
    let low=0, high=nodes.length-1;
    while(low<high) { const mid=Math.ceil((low+high)/2); if(nodes[mid].start<=offset) low=mid; else high=mid-1; }
    const item=nodes[low]; return item ? [item.node, Math.min(item.node.length,offset-item.start)] : null;
}
function firstVisibleFrom(offset) {
    for (let i = Math.max(0, offset); i < length; i++) {
        const p = point(i); if (!p) return offset;
        const code = p[0].data.charCodeAt(p[1]);
        if (code >= 0xDC00 && code <= 0xDFFF) continue;
        const step = (code >= 0xD800 && code <= 0xDBFF && p[1] + 1 < p[0].length) ? 2 : 1;
        const r = document.createRange(); r.setStart(...p); r.setEnd(p[0], Math.min(p[0].length, p[1] + step));
        const rect = r.getBoundingClientRect();
        if (rect.width > 0 || rect.height > 0) return i;
    }
    return offset;
}
function rectAt(offset) {
    const i = firstVisibleFrom(offset);
    const p = point(i); if (!p) return null;
    const code = p[0].data.charCodeAt(p[1]);
    const step = (code >= 0xD800 && code <= 0xDBFF && p[1] + 1 < p[0].length) ? 2 : 1;
    const r = document.createRange(); r.setStart(...p); r.setEnd(p[0], Math.min(p[0].length, p[1] + step));
    const rect = r.getBoundingClientRect();
    return (rect.width > 0 || rect.height > 0) ? rect : null;
}
function columnAt(offset) {
    const rect=rectAt(offset); if(!rect) return 0;
    const x=rect.left+Math.min(rect.width,8)*0.5;
    return Math.max(0, Math.floor((x-content.getBoundingClientRect().left)/pitch));
}
function startOffset(target=page*columns) {
    let low=0, high=Math.max(0,length-1);
    while(low<high) { const mid=Math.floor((low+high)/2); if(columnAt(mid)<target) low=mid+1; else high=mid; }
    return firstVisibleFrom(low);
}
function report(keepAnchor=false) {
    const offset = startOffset(); if(!keepAnchor)anchor=length ? offset/length : 0;
    post('metrics', {page, count, columns, totalColumns:Math.max(1,Math.round(content.scrollWidth/pitch)), progression:anchor, visibleStart:length?offset/length:0, visibleEnd:page===count-1?1:(length?startOffset((page+1)*columns)/length:1), snippet:content.textContent.slice(offset,offset+150).replace(/\s+/g,' ').trim(), textLength:length});
}
function show(next, animate=true, keepAnchor=false, shouldReport=true) {
    viewport.scrollLeft=0;viewport.scrollTop=0;window.scrollTo(0,0);
    page=Math.max(0,Math.min(count-1,next));
    content.style.transition = animate && !config.reduceMotion ? 'transform 130ms ease-out' : 'none';
    content.style.transform = `translateX(${-page*columns*pitch}px)`;
    if (shouldReport) report(keepAnchor);
}
function paginate(progression=anchor, shouldReport=true) {
    columns = config.layout==='Two Pages' || (config.layout==='Auto' && innerWidth>=1000) ? 2 : 1;
    gap = columns===2 ? 54 : 48;
    columnWidth=Math.max(180,Math.min(640,(innerWidth-96-gap*(columns-1))/columns));
    pitch=columnWidth+gap;
    const height=Math.max(180,innerHeight-76);
    const left=Math.max(32,(innerWidth-(columns*columnWidth+(columns-1)*gap))/2);
    viewport.style.cssText=`position:fixed;left:${left}px;top:32px;width:${columns*columnWidth+(columns-1)*gap}px;height:${height}px;overflow:hidden`;
    content.style.cssText=`height:${height}px;width:${columnWidth}px;column-width:${columnWidth}px;column-gap:${gap}px;column-fill:auto;position:relative;transform:none;`;
    style.textContent=`
      :root{color-scheme:${['#FFFFFF','#F8F1E3'].includes(config.background)?'light':'dark'};background:${config.background};color:${config.foreground};}
      html,body{margin:0!important;padding:0!important;width:100%;height:100%;overflow:hidden!important;background:${config.background}!important;color:${config.foreground}!important;}
      #reader-content{font-size:${config.size}px!important;line-height:1.6!important;text-align:justify;hyphens:auto;overflow-wrap:break-word;${config.font?'font-family:'+config.font+'!important;':''}}
      #reader-content *{color:inherit!important;background-color:transparent!important;max-width:100%;box-sizing:border-box;}
      ${config.font ? "#reader-content *:not(svg):not(svg *){font-family:"+config.font+"!important;}" : ""}
      #reader-content p{font-size:inherit;line-height:inherit;orphans:2;widows:2;}
      #reader-content img,#reader-content svg{max-width:${columnWidth}px!important;max-height:${height-10}px!important;object-fit:contain!important;break-inside:avoid;cursor:zoom-in;}
      #reader-content table{max-width:${columnWidth}px!important;border-collapse:collapse;font-size:.9em;break-inside:auto;}
      #reader-content tr{break-inside:avoid;}
      #reader-content th,#reader-content td{overflow-wrap:anywhere;word-break:break-word;vertical-align:top;}
      :where(#reader-content th,#reader-content td,#reader-content pre,#reader-content code){text-align:start;hyphens:none;}
      #reader-content pre{max-width:100%!important;white-space:pre-wrap!important;overflow-wrap:break-word;}
      #reader-content h1,#reader-content h2,#reader-content h3{break-after:avoid;text-align:start;}
      #reader-content [lang|=he],#reader-content [lang|=hbo],#reader-content [dir=rtl]{hyphens:none!important;text-align:start;word-spacing:normal!important;letter-spacing:normal!important;unicode-bidi:isolate;}
      .tolle-scripture-reference{cursor:pointer;text-decoration-line:underline!important;text-decoration-style:dotted!important;text-decoration-color:${config.secondary}!important;text-underline-offset:.18em;}
      .tolle-scripture-reference:hover,.tolle-scripture-reference:focus-visible{text-decoration-style:solid!important;}
      .tolle-scripture-reference:focus-visible{outline:2px solid Highlight;outline-offset:3px;}
      a:has(.tolle-scripture-reference){text-decoration:none!important;}
      a{color:inherit;text-decoration-color:${config.secondary};} mark[data-reader]{background:${config.highlight}!important;color:${config.foreground}!important;}
      ::highlight(reader-search){background:${config.highlight};color:${config.foreground};}
      ::selection{background:Highlight;color:HighlightText;}
      @media(prefers-contrast:more){a{text-decoration:underline!important;}#reader-content{font-weight:450;}}
    `;
    // Calibre-style covers often set preserveAspectRatio="none" on a 100% × 100% SVG.
    // Fit those image wrappers using their viewBox rather than stretching the artwork.
    for(const svg of content.querySelectorAll('svg[viewBox]')) {
        const box=svg.viewBox.baseVal;
        if(!svg.querySelector('image') || box.width<=0 || box.height<=0)continue;
        const scale=Math.min(columnWidth/box.width,(height-10)/box.height);
        const w=box.width*scale,h=box.height*scale;
        svg.setAttribute('preserveAspectRatio','xMidYMid meet');
        svg.setAttribute('width',String(w));svg.setAttribute('height',String(h));
        svg.style.setProperty('width',w+'px','important');svg.style.setProperty('height',h+'px','important');
        svg.style.setProperty('display','block');svg.style.setProperty('margin-inline','auto');
        for(const image of svg.querySelectorAll('image'))image.setAttribute('preserveAspectRatio','xMidYMid meet');
    }
    for(const table of content.querySelectorAll('table')) {
        table.style.removeProperty('display');
        table.style.removeProperty('overflow-x');
        if(table.scrollWidth>columnWidth||table.getBoundingClientRect().width>columnWidth) {
            table.style.setProperty('width','100%','important');
            if(table.scrollWidth>columnWidth) {
                table.style.setProperty('display','block','important');
                table.style.setProperty('overflow-x','auto','important');
            }
        }
    }
    count=Math.max(1,Math.ceil(Math.round(content.scrollWidth/pitch)/columns));
    const target = progression>=1 ? count-1 : Math.floor(columnAt(Math.round(progression*length))/columns);
    anchor=progression;show(target,false,true,shouldReport); lastWidth=innerWidth;lastHeight=innerHeight;
}
function locate({progression,fragment,offset}) {
    if(fragment) {
        const el=document.getElementById(fragment)||document.getElementsByName(fragment)[0];
        if(el) {
            // Legacy EPUBs often put the destination on an empty anchor before the passage.
            const first=nodes.find(n=>el.contains(n.node)||(el.compareDocumentPosition(n.node)&Node.DOCUMENT_POSITION_FOLLOWING));
            const rect=el.getBoundingClientRect();
            let col;
            if(rect.width>0||rect.height>0) {
                const x=rect.left+Math.min(rect.width,8)*0.5;
                col=Math.max(0,Math.floor((x-content.getBoundingClientRect().left)/pitch));
            } else if(first) {
                col=columnAt(first.start);
            } else {
                col=0;
            }
            const position=first?first.start:startOffset(col);
            anchor=length?position/length:0;
            show(Math.floor(col/columns),false,true);
            return;
        }
    }
    const position=offset!==undefined?offset:Math.round((progression||0)*length);
    anchor=length?position/length:0;show(progression>=1?count-1:Math.floor(columnAt(position)/columns),false,true);
}
function isSuperscriptLink(a) {
    if(a.querySelector('sup')||a.closest('sup')) return true;
    const cls=(a.className||'')+' '+(a.parentElement?.className||'');
    if(/\bsup(?:erscript)?\b|\bfootnote|\bnoteref|\bfnref\b|\benref\b|\benote\b|\bnotesbodyref\b|\bnote-nums\b|\bapnf\b/i.test(cls)) return true;
    const cs=getComputedStyle(a);
    if(cs.verticalAlign==='super'||cs.verticalAlign==='top') return true;
    if(cs.position==='relative'&&parseFloat(cs.top)<-1) return true;
    return false;
}
function anchorSourceFragment(a) {
    if(a.id) return a.id;
    const name=a.getAttribute('name');
    if(name) return name;
    const prev=a.previousElementSibling;
    if(prev && !prev.textContent.trim()) {
        const pid=prev.id||prev.getAttribute('name');
        if(pid) return pid;
    }
    return a.closest('[id]')?.id||'';
}
window.reader = {
    configure(c, location) {
        config=c; configured=true;
        globalThis.scriptureLinks?.configure(!!c.scriptureEnabled,content);
        if(!publisherLanguage)document.documentElement.lang=c.language||'en';
        if(!clampedMargins) {
            clampedMargins=true;
            for(const el of content.querySelectorAll('*')) {
                const cs=getComputedStyle(el);
                if(parseFloat(cs.marginLeft)<0) el.style.setProperty('margin-left','0px','important');
                if(parseFloat(cs.marginRight)<0) el.style.setProperty('margin-right','0px','important');
            }
        }
        collect();
        if (location && (location.fragment || location.offset !== undefined)) {
            paginate(location.progression ?? anchor, false);
            locate(location);
        } else {
            paginate(location?.progression ?? anchor);
        }
    },
    locate,
    activateLink(href) {
        const a=Array.from(content.querySelectorAll('a[href]')).find(a=>a.href===href);
        if(a)a.click();else post('link',{href});
    },
    turn(delta) { post('reading');if(page+delta<0) post('boundary',{delta:-1}); else if(page+delta>=count) post('boundary',{delta:1}); else show(page+delta); },
    measure() { const saved=page;const offsets=[];for(let p=0;p<Math.max(1,Math.round(content.scrollWidth/pitch));p++){offsets.push(length?startOffset(p)/length:0);}page=saved;return offsets; },
    selection() { return getSelection()?.toString()||''; },
    highlight(query, selectedOffset) {
        CSS.highlights.delete('reader-search'); collect();
        if(!query) return;
        const fold=s=>s.normalize('NFD').replace(/\p{M}/gu,'').toLocaleLowerCase('en-US').replace(/ς/g,'σ').replace(/ß/g,'ss');const q=fold(query);
        let folded='',map=[],index=0;
        for(const char of nodes.map(n=>n.node.data).join('')) { const f=fold(char);for(let j=0;j<f.length;j++)map.push(index);folded+=f;index+=char.length; }
        const ranges=[];let start=0,hit;
        while(q && (hit=folded.indexOf(q,start))>=0) {
            const begin=point(map[hit]),end=point(map[hit+q.length]??length,true);
            if(begin&&end) { const r=document.createRange();r.setStart(...begin);r.setEnd(...end);ranges.push(r); }
            start=hit+q.length;
        }
        CSS.highlights.set('reader-search',new Highlight(...ranges));
        if(selectedOffset!==undefined)locate({offset:selectedOffset});
    }
};
document.addEventListener('keydown', e=>{
    if(e.metaKey||e.ctrlKey||e.altKey||['INPUT','TEXTAREA'].includes(e.target.tagName))return;
    if(['ArrowRight','PageDown',' ','ArrowLeft','PageUp'].includes(e.key)) { e.preventDefault(); window.reader.turn(e.key==='ArrowLeft'||e.key==='PageUp'||(e.key===' '&&e.shiftKey)?-1:1); }
    if(e.key==='Escape')post('escape');
});
document.addEventListener('click', e=>{
    const a=e.target.closest('a[href]');
    if(a) {e.preventDefault();const rect=a.getBoundingClientRect();post('link',{href:a.href,linkType:a.getAttribute('epub:type')||a.getAttribute('role')||'',superscript:isSuperscriptLink(a),sourceFragment:anchorSourceFragment(a),label:a.textContent,rect:{x:rect.x,y:rect.y,width:rect.width,height:rect.height}});return;}
    const image=e.target.closest('img,svg');
    if(image) {
        e.preventDefault();
        let src=image.src||'';
        let svg='';
        if(image.tagName.toLowerCase()==='svg') {
            const embedded=image.querySelector('image');
            const rawHref=embedded?.getAttribute('href')||embedded?.getAttributeNS('http://www.w3.org/1999/xlink','href');
            if(rawHref && !image.querySelector('path,rect,circle,polygon,polyline,ellipse,line,text')) {
                src=new URL(rawHref,document.baseURI).href;
            } else {
                svg=new XMLSerializer().serializeToString(image);
            }
        }
        post('image',{src,svg});
        return;
    }
    if(getSelection()?.toString())return;
    if(e.clientX<innerWidth*.13)window.reader.turn(-1);else if(e.clientX>innerWidth*.87)window.reader.turn(1);
});
let wheel=0, wheelTimer;
document.addEventListener('wheel',e=>{if(Math.abs(e.deltaX)>Math.abs(e.deltaY)){e.preventDefault();wheel+=e.deltaX;clearTimeout(wheelTimer);wheelTimer=setTimeout(()=>{if(Math.abs(wheel)>45)window.reader.turn(wheel>0?1:-1);wheel=0;},90);}},{passive:false});
document.addEventListener('mousemove',e=>{if(e.clientY<65)post('chrome');});
let resizeTimer;new ResizeObserver(()=>{if(!configured||(innerWidth===lastWidth&&innerHeight===lastHeight))return;clearTimeout(resizeTimer);resizeTimer=setTimeout(()=>paginate(anchor),70);}).observe(document.documentElement);
document.fonts?.addEventListener?.('loadingdone',()=>{if(configured)paginate(anchor);});
collect();
Promise.all([document.fonts.ready,...Array.from(document.images).map(i=>i.complete?Promise.resolve():new Promise(r=>{i.onload=r;i.onerror=r;}))]).then(()=>post('ready'));
})();
