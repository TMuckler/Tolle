/* Adds interactive spans to the displayed DOM; no EPUB bytes or text offsets change. */
(() => {
'use strict';
globalThis.installScriptureLinks = (catalog, verseIndex, collisions) => {
    let finder=ScriptureReferenceFinder.create(catalog,verseIndex,collisions);
    const references=new Map(), anchorTabIndices=new Map();
    let root=null, enabled=false, decorated=false, hoverTimer=null;
    const post=(type,payload={})=>window.webkit.messageHandlers.reader.postMessage({type,...payload});
    function clear() {
        clearTimeout(hoverTimer);
        if(root) {
            root.querySelectorAll('[data-tolle-scripture]').forEach(span=>span.replaceWith(...span.childNodes));
            root.normalize();
        }
        for(const [anchor,tabIndex] of anchorTabIndices) {
            if(tabIndex===null)anchor.removeAttribute('tabindex');else anchor.setAttribute('tabindex',tabIndex);
        }
        anchorTabIndices.clear();references.clear();decorated=false;
    }
    function bookLink(anchor) {
        if(!anchor)return null;
        const cls=(anchor.className||'')+' '+(anchor.parentElement?.className||'');
        const cs=getComputedStyle(anchor);
        const sup=!!anchor.querySelector('sup')||!!anchor.closest('sup')||/\bsup(?:erscript)?\b|\bfootnote|\bnoteref|\bfnref\b|\benref\b|\benote\b|\bnotesbodyref\b|\bnote-nums\b|\bapnf\b/i.test(cls)||cs.verticalAlign==='super'||cs.verticalAlign==='top'||(cs.position==='relative'&&parseFloat(cs.top)<-1);
        const prev=anchor.previousElementSibling;
        const prevId=(prev && !prev.textContent.trim())?(prev.id||prev.getAttribute('name')):null;
        return {href:anchor.href,linkType:anchor.getAttribute('epub:type')||anchor.getAttribute('role')||'',superscript:sup,sourceFragment:anchor.id||anchor.getAttribute('name')||prevId||anchor.closest('[id]')?.id||'',label:anchor.textContent};
    }
    function block(node) {return node.parentElement.closest('p,li,h1,h2,h3,h4,h5,h6,td,th,dt,dd,figcaption,blockquote,div,section,article,main')||root;}
    function decorate() {
        if(!root || decorated)return;
        decorated=true;
        const nodes=[],walker=document.createTreeWalker(root,NodeFilter.SHOW_TEXT|NodeFilter.SHOW_ELEMENT,{acceptNode(node){
            if(node.nodeType===Node.ELEMENT_NODE){
                if(node.matches('script,style,noscript,textarea,select,svg,math,[contenteditable=true]'))return NodeFilter.FILTER_REJECT;
                return node.tagName.toLowerCase()==='br'?NodeFilter.FILTER_ACCEPT:NodeFilter.FILTER_SKIP;
            }
            return NodeFilter.FILTER_ACCEPT;
        }});
        let node,length=0,previousBlock=null;const textPieces=[];
        while((node=walker.nextNode())){
            if(node.nodeType===Node.ELEMENT_NODE){textPieces.push('\n');length++;previousBlock=null;continue;}
            const currentBlock=block(node);
            if(previousBlock!==null&&previousBlock!==currentBlock){textPieces.push('\n');length++;}
            nodes.push({node,start:length,end:length+node.length,block:currentBlock});
            textPieces.push(node.data);length+=node.length;previousBlock=currentBlock;
        }
        const text=textPieces.join('');
        const matches=finder.find(text);
        // Work backwards so splitting a text node cannot invalidate earlier offsets in that node.
        for(let m=matches.length-1;m>=0;m--){
            const match=matches[m],pieces=nodes.filter(item=>item.end>match.start&&item.start<match.end);
            if(!pieces.length || pieces.some(piece=>piece.block!==pieces[0].block))continue;
            const id=`scripture-${match.start}-${match.end}`;
            const anchor=pieces.map(piece=>piece.node.parentElement.closest('a[href]')).find(Boolean);
            references.set(id,{reference:match.reference,originalLink:bookLink(anchor)});
            for(let i=pieces.length-1;i>=0;i--){
                const piece=pieces[i],start=Math.max(0,match.start-piece.start),end=Math.min(piece.node.length,match.end-piece.start);
                if(end<=start)continue;
                const range=document.createRange();range.setStart(piece.node,start);range.setEnd(piece.node,end);
                const span=document.createElement('span');span.dataset.tolleScripture=id;
                span.className='tolle-scripture-reference';
                if(i===0){
                    span.setAttribute('role','link');span.tabIndex=0;
                    const name=catalog.books.find(book=>book.id===match.reference.bookID)?.name||match.reference.bookID;
                    const label=match.reference.ranges.map(r=>r.startVerse===null?String(r.chapter):`${r.chapter}:${r.startVerse}${r.endVerse!==r.startVerse||r.endChapter!==r.chapter?`–${r.endChapter!==r.chapter?r.endChapter+':':''}${r.endVerse}`:''}`).join('; ');
                    span.setAttribute('aria-label',name+' '+label);
                }
                range.surroundContents(span);
                const original=span.closest('a[href]');
                if(original&&!anchorTabIndices.has(original)){anchorTabIndices.set(original,original.getAttribute('tabindex'));original.tabIndex=-1;}
            }
        }
    }
    function element(target){return target instanceof Element?target.closest('[data-tolle-scripture]'):null;}
    function activate(span,pinned,point){
        if(!enabled || !span)return;
        const data=references.get(span.dataset.tolleScripture);if(!data)return;
        const rects=Array.from(span.getClientRects());
        const rect=rects.find(r=>point&&point.x>=r.left&&point.x<=r.right&&point.y>=r.top&&point.y<=r.bottom)
            ||rects.find(r=>r.right>0&&r.left<innerWidth&&r.bottom>0&&r.top<innerHeight)||span.getBoundingClientRect();
        const position={x:rect.x,y:rect.y,width:rect.width,height:rect.height};
        post('scripture',{id:span.dataset.tolleScripture,reference:data.reference,pinned,rect:position,originalLink:data.originalLink?{...data.originalLink,rect:position}:null});
    }
    document.addEventListener('pointerover',event=>{
        const span=element(event.target);if(!span || event.buttons)return;
        if(element(event.relatedTarget)?.dataset.tolleScripture===span.dataset.tolleScripture)return;
        clearTimeout(hoverTimer);hoverTimer=setTimeout(()=>activate(span,false,{x:event.clientX,y:event.clientY}),400);
    },true);
    document.addEventListener('pointerout',event=>{
        const span=element(event.target);if(!span)return;
        if(element(event.relatedTarget)?.dataset.tolleScripture===span.dataset.tolleScripture)return;
        clearTimeout(hoverTimer);post('scriptureLeave');
    },true);
    document.addEventListener('click',event=>{
        const span=element(event.target);if(!span || !enabled)return;
        if(getSelection()?.toString())return;
        event.preventDefault();event.stopImmediatePropagation();clearTimeout(hoverTimer);activate(span,true,{x:event.clientX,y:event.clientY});
    },true);
    document.addEventListener('keydown',event=>{
        const span=element(event.target);if(!span || !enabled)return;
        if(event.key==='Enter'||event.key===' '){event.preventDefault();event.stopImmediatePropagation();activate(span,true);}
    },true);
    globalThis.scriptureLinks={
        configure(value,content){
            if(root!==content){clear();root=content;}
            if(enabled!==value){clear();enabled=value;}
            if(enabled)decorate();
        },
        updateIndex(index){
            clear();finder=ScriptureReferenceFinder.create(catalog,index,collisions);
            if(enabled)decorate();
        },
        count(){return references.size;}
    };
};
})();
