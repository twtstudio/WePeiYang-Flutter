// SPDX-License-Identifier: GPL-3.0
// The suggestion list is session-only. Network checkpoints belong to this account.
const keyword=$('#keyword'),hints=$('#searchHints'),queryTools=$('#queryTools');
let recent=[],query=null,origin=null,hotTopics=null;
const normalizeSearch=s=>String(s||'').normalize('NFKC').toLowerCase().trim();
const postNumber=s=>normalizeSearch(s).match(/^(?:#\s*(?:mp)?|mp)\s*(\d{1,9})$/)?.[1];
function hideHints(){hints.hidden=true}
function resetSearch(){
 clearDiscussion();
 recent=[];hotTopics=null;query=origin=null;
 hideHints();hints.replaceChildren();queryTools.hidden=true;$('#tabs').hidden=false;
 $('#filters').reset();$('#queryChips').replaceChildren();$('#queryStatus').textContent='';
 $('#insideText').value='';toggleFilters(false);
}
function startQuery(value){
 const s=value.normalize('NFKC').trim();
 if(!s){keyword.focus();searchHints();return}
 if(s==='@'){toast('请在 @ 后输入完整昵称');keyword.focus();return}
 hideHints();keyword.blur();
 const id=postNumber(s);
 const key=id?'#MP'+id:s;
 recent=[key,...recent.filter(x=>normalizeSearch(x)!==normalizeSearch(key))].slice(0,12);
 if(id){pauseDiscussion(query?.talk);keyword.value=key;show({id:+id});return}
 openFeed('search',key)
}
function searchHints(){
 const s=keyword.value.trim(),k=normalizeSearch(s);
 const rows=recent.filter(x=>normalizeSearch(x).includes(k));
 hints.replaceChildren();hints.hidden=false;
 function chip(text,value=text){return btn(text,()=>startQuery(value),'qChip')}
 function line(label,children,extra){
  const h=el('div','hintLine');h.append(el('b','',label));if(extra)h.append(extra);
  const chips=el('div','hintChips');chips.append(...children);hints.append(h,chips)
 }
 if(postNumber(s)||/^\d{1,9}$/.test(k)){
  const key='#MP'+(postNumber(s)||k);
  hints.append(btn('直接打开 '+key,()=>startQuery(key),'qDirect'))
 }
 if(s&&!postNumber(s)){
  if(!k.startsWith('@'))hints.append(btn('搜索「'+s+'」',()=>startQuery(s),'qDirect'));
  const name=(k.startsWith('@')?s.slice(1):s).trim();
  if(name&&name.length<120)hints.append(btn('按完整昵称查发言 · @'+name,()=>startQuery('@'+name),'qDirect'))
 }else if(!s)hints.append(btn('按昵称查帖子、评论和楼中楼 · @昵称',()=>{keyword.value='@';keyword.focus();searchHints()},'qDirect'));
 if(rows.length)line('最近搜索',rows.map(x=>chip(x)),btn('清空',()=>{recent=[];searchHints()}));
 if(!s){
  if(library?.ready)hints.append(btn('继续上次查找 · 关键词和作者主页',savedSearches,'qDirect'),
    btn(libraryLabel(),()=>{hideHints();libraryMenu()},'qDirect'));
  const topics=[...new Set([suggest,...(hotTopics||[])].filter(Boolean))].slice(0,6);
  if(topics.length)line('推荐话题',topics.map(x=>chip('#'+x,x)));
  if(hotTopics===null){
   hotTopics=[];const id=ver;
   read('topics','').then(r=>{
    if(ver!==id)return;
    hotTopics=r.map(x=>x.name);
    if(!hints.hidden&&!keyword.value)searchHints()
   }).catch(()=>{})
  }
 }
 const help=el('div','qHelp');
 for(const [label,example] of [['同时包含','概率论 期末'],['排除','考研 -出书'],['任选其一','自习室 | 图书馆'],['连续短语','"选课时间"']]){
  const b=btn('',()=>{keyword.value=example;keyword.focus();searchHints()});
  b.append(el('small','',label),el('span','',example));help.append(b)
 }
 hints.append(help)
}
$('#finder').onsubmit=e=>{e.preventDefault();startQuery(keyword.value)};
keyword.onfocus=keyword.oninput=searchHints;
keyword.onkeydown=e=>{
 if(e.isComposing&&e.key==='Enter')e.stopPropagation();
 if(e.key==='ArrowDown'&&!hints.hidden){e.preventDefault();hints.querySelector('button')?.focus()}
};
document.addEventListener('pointerdown',e=>{if(!hints.contains(e.target)&&e.target!==keyword)hideHints()});
document.addEventListener('focusin',e=>{if(!hints.contains(e.target)&&e.target!==keyword)hideHints()});
function dayKey(date){return [date.getFullYear(),String(date.getMonth()+1).padStart(2,'0'),String(date.getDate()).padStart(2,'0')].join('-')}
function filterValues(){
 const from=$('#qFrom').value,until=$('#qUntil').value,when=$('#qWhen').value;
 let start='',end='';
 if(when==='custom'){
  if(from&&until&&from>until)throw new Error('起始日期不能晚于结束日期');
  start=from;end=until
 }else if(+when){
  const date=new Date();date.setDate(date.getDate()-Number(when)+1);start=dayKey(date)
 }
 return {type:+$('#qBoard').value||0,field:$('#qField').value,author:normalizeSearch($('#qAuthor').value),
  pic:$('#qPic').checked,comment:$('#qComment').checked,start,end,when}
}
function toggleFilters(open){
 $('#filters').hidden=!open;$('#filtersBtn').setAttribute('aria-expanded',String(open));
 if(!open||!query){if(!open)query?.check?.();return}
 const f=query.filters;
 $('#qBoard').replaceChildren(new Option('全部分区',0));
 for(const t of (tabs.length?tabs:Object.keys(names).map(Number).filter(Boolean).map(id=>({id}))))
  $('#qBoard').add(new Option(tabName(t.id),t.id));
 $('#qBoard').value=f.type;$('#qWhen').value=f.when;$('#qWhen').onchange();
 $('#qFrom').value=f.start;$('#qUntil').value=f.end;$('#qAuthor').value=f.author;
 $('#qField').value=f.field;$('#qPic').checked=f.pic;$('#qComment').checked=f.comment;
 feed.scrollTop=0
}
$('#filtersBtn').onclick=()=>toggleFilters($('#filters').hidden);
$('#qWhen').onchange=()=>document.querySelectorAll('.customDate').forEach(n=>n.hidden=$('#qWhen').value!=='custom');
$('#qReset').onclick=()=>{$('#filters').reset();$('#qWhen').onchange();$('#filters').requestSubmit()};
$('#filters').onsubmit=e=>{
 e.preventDefault();
 try{query.filters=filterValues()}catch(err){toast(err.message);return}
 toggleFilters(false);searchBatch(1,true)
};
$('#leaveSearch').append(icon('back'));
$('#leaveSearch').onclick=()=>openFeed(origin?.cmd||'list',origin?.key??2,origin?.dept);
$('#stopSearch').onclick=()=>{
 if(!query)return;
 query.stop=true;setTalkFlag(query.talk,1);pauseDiscussion(query.talk);
 searchControls(query)
};
$('#nextBatch').onclick=()=>{
 if(!query||query.busy)return;
 if(query.retry)return query.retry();
 query.stop=false;searchControls(query);query.check()
};
$('#jumpPage').onsubmit=e=>{e.preventDefault();searchBatch(+$('#qPage').value,true,true)};
for(const b of document.querySelectorAll('[data-order]'))b.onclick=()=>{
 if(query&&query.scope!=='posts'){query.discussionOrder=b.dataset.order;query.talkLimit=50;feed.scrollTop=0;toggleFilters(false);queryHeader(query);renderDiscussion(query);return}
 if(!query||query.order===b.dataset.order)return;
 query.order=b.dataset.order;toggleFilters(false);searchBatch(1,true)
};
function configureSearch(cmd,key){
 const scope=query?.scope||'posts';
 updateResumeBar(null);
 clearDiscussion();
 hideHints();toggleFilters(false);queryTools.hidden=cmd!=='search';$('#tabs').hidden=cmd==='search';
 if(cmd!=='search'){query=null;origin=null;return}
 if(!origin)origin=section;
 $('#filters').reset();
 const authorName=key.startsWith('@')?key.slice(1).trim():'';
 query={key,authorName,filters:filterValues(),order:authorName?'new':'best',items:new Map(),hits:new Map(),pages:1,stop:false,scope,discussionOrder:'best'};
 query.first=true;showScope(query);
}
function queryHeader(q){
 const f=q.filters,box=$('#queryChips');box.replaceChildren();
 for(const b of document.querySelectorAll('[data-order]'))b.classList.toggle('on',(q.scope==='posts'?q.order:q.discussionOrder)===b.dataset.order);
 function chip(label,fields){
  box.append(btn(label+' ×',()=>{for(const k of fields)f[k]=k==='type'?0:k==='pic'||k==='comment'?false:'';
   toggleFilters(false);searchBatch(1,true)},'qChip','移除'+label))
 }
 if(f.type)chip(tabName(f.type),['type']);
 if(f.start||f.end)chip((f.start||'不限')+' 至 '+(f.end||'今天'),['start','end','when']);
 if(f.field&&q.scope==='posts')chip(f.field==='title'?'只看标题':'只看正文',['field']);
 if(f.author)chip('@'+f.author,['author']);
 if(f.pic)chip('有图',['pic']);
 if(f.comment&&q.scope==='posts')chip('有评论',['comment']);
 box.hidden=!box.childElementCount;
 $('#filtersBtn').classList.toggle('on',!box.hidden);
}
function accepts(p,terms,f){
 const date=time(p).slice(0,10);
 if(f.type&&p.type!==f.type||f.start&&date<f.start||f.end&&date>f.end||f.pic&&!p.images.length||f.comment&&!p.comments)return false;
 if(f.author&&!normalizeSearch(p.author).includes(f.author))return false;
 return !f.field||terms.every(t=>normalizeSearch(p[f.field]).includes(normalizeSearch(t)))
}
function rankPost(p,words){
 const terms=words.map(normalizeSearch),title=normalizeSearch(p.title),tag=normalizeSearch(p.tag);
 const phrase=terms.join(''),compact=title.replace(/\s/g,'');
 const hit=terms.filter(t=>title.includes(t)).length;
 return (compact===phrase?160:compact.includes(phrase)?85:0)+65*hit/terms.length+
  (terms.some(t=>tag===t)?20:0)+Math.min(16,Math.log2(1+p.likes+p.comments)*2)
}
function sortedHits(q){
 const hits=Array.from(q.items.values());
 if(q.order==='active')return hits;
 const score=p=>q.order==='best'?rankPost(p,q.hits.get(p.id)):q.order==='new'?0:p[q.order];
 return hits.sort((a,b)=>score(b)-score(a)||time(b).localeCompare(time(a))||b.id-a.id)
}
// The feed's scroll, resize and visibility handlers wake only the current query.
// Network pages, local offsets and already found discussions advance separately.
function watchResults(q){
 postBuffers.set(feed,q);
 let timer;
 q.check=()=>{
  if(timer||query!==q)return;
  timer=setTimeout(()=>{
   timer=0;
   if(query!==q||postBuffers.get(feed)!==q||feed.hidden||!feed.clientHeight||
      document.hidden||$('dialog[open]')||!$('#filters').hidden)return;
   const scope=q.scope,posts=scope==='posts',box=$(posts?'#list':'#talkList');
   const near=nearPostEnd(feed,box);
   if(!posts&&near&&matchingEntries(q)[scope].length>q.talkLimit){
    q.talkLimit+=30;renderDiscussion(q);return
   }
   const local=q.local?.[scope];
   if(near&&local?.more&&!local.error&&!local.loading&&!(posts&&q.stop))loadLocal(q,scope);
   if(!posts||q.authorName||q.busy||q.retry||q.stop||q.page>=q.pages)return;
   if(q.page>=q.target){
    if(!near)return;
    q.target=q.page+3
   }
   searchBatch(q.page+1)
  },200)
 }
}
function searchControls(q){
 const more=$('#more'),next=$('#nextBatch');
 const hasMore=q.page<q.pages||q.local?.posts?.more;
 more.hidden=!q.retry;more.onclick=q.retry||null;
 if(q.retry){more.classList.add('queryMore');more.textContent='加载失败，点击重试'}
 next.hidden=!!q.busy||!(q.retry||q.stop&&hasMore);
 next.textContent=q.retry?'重试':'恢复';
 $('#stopSearch').hidden=!!(q.authorName||q.retry||q.stop||!q.busy&&!hasMore)
}
function resultAnchor(box){
 if(feed.scrollTop<=100||!box.clientHeight)return null;
 const top=queryTools.getBoundingClientRect().bottom;
 const node=Array.from(box.children).find(n=>n.getBoundingClientRect().bottom>top);
 return node&&{node,y:node.getBoundingClientRect().top}
}
// Retain existing nodes and keep the visible row at the same screen position
// when new high-scoring results sort ahead of it.
function syncResults(box,nodes,anchor){
 nodes.forEach((node,i)=>{
  if(box.children[i]!==node)box.insertBefore(node,box.children[i]||null)
 });
 while(box.childElementCount>nodes.length)box.lastElementChild.remove();
 if(anchor?.node.isConnected)feed.scrollTop+=anchor.node.getBoundingClientRect().top-anchor.y
}
function paintQuery(q){
 const rows=sortedHits(q),box=$('#list');
 const anchor=resultAnchor(box);
 const nodes=new Map(Array.from(box.children,n=>[+n.dataset.id,n]));
 syncResults(box,rows.map(p=>nodes.get(p.id)||resultCard(p,q.hits.get(p.id))),anchor);
 if(!rows.length){
  const no=el('div','qEmpty');no.append(el('strong','','暂未找到匹配的帖子'));
  no.append(el('span','',q.authorName?'仅匹配完整显示昵称，重名或改名会影响结果。':q.page<q.pages?'还有未检查的页。':'试试缩短关键词，或用空格分隔多个词。'));
  if(!$('#queryChips').hidden)no.append(btn('清除筛选',()=>$('#qReset').click(),'link'));
  no.append(btn('修改关键词',()=>{keyword.focus();keyword.select()},'link'));box.append(no)
 }
 searchControls(q);
 const sorted=['likes','best','comments'].includes(q.order);
 $('#queryStatus').textContent=rows.length+' 条匹配 · 已查 '+q.scanned+' 条'+(sorted&&q.page<q.pages?' · 按已查结果排序':'');
 if(q.authorName)$('#queryStatus').textContent='完整昵称 · @'+q.authorName+' · '+rows.length+' 帖';
 $('#jumpPage').hidden=q.pages<=1;
 if(document.activeElement!==$('#qPage'))$('#qPage').value=q.page;
 $('#qPage').max=q.pages;
 $('#jumpPage span').textContent='/ '+q.pages+' 页';
 discussionCounts(q);
 if(q.scope==='posts'&&!feed.hidden&&wide()&&rows.length&&article.hidden&&q.autoOpen)show(rows[0]);
 q.autoOpen=false
}
function paintAuthor(q){
 q.items.clear();q.hits.clear();
 for(const p of q.talk.matches.values())if(accepts(p,[],q.filters)){
  q.items.set(p.id,p);q.hits.set(p.id,[])
 }
 paintQuery(q)
}
// Commit each page before scheduling the next so a failed page can be retried.
async function searchBatch(page,reset=false,jumping=false,restart=false){
 const q=query;if(!q||(!reset&&q.busy))return;
 const ticket=++feedVer,live=()=>query===q&&ticket===feedVer;
 q.busy=true;q.retry=null;q.stop=false;
 if(reset){watchResults(q);q.target=page+4;q.talkLimit=50}
 try{
  await searchPage(q,page,reset,jumping,restart,live)
 }finally{
  if(live()){q.busy=false;searchControls(q);q.check()}
 }
}
async function searchPage(q,page,reset,jumping,restart,live){
 const box=$('#list'),status=$('#queryStatus');
 let f=q.filters;
 let restored=false;
 if(reset){
  q.local=null;localProgress(q);
  if(q.talk&&q.talk.board!==f.type){pauseDiscussion(q.talk);q.talk=null;$('#talkList').replaceChildren();renderDiscussion(q)}
  closeDetail();feed.scrollTop=0;q.items.clear();q.hits.clear();q.scanned=0;q.page=page-1;q.pages=page;q.autoOpen=true;
  empty(box,'正在查找…');queryHeader(q)
 }
 searchControls(q);
 if(reset)$('#jumpPage').hidden=true;
 if(reset&&canResume()&&!jumping){
  const latest=q.first;q.first=false;q.resumed=!!q.talk?.track;
  status.textContent='正在读取搜索进度…';
  if(!restart)restored=await restorePosts(q,latest,live);
  if(!live())return;
  f=q.filters;queryHeader(q);
  if(!q.talk)await restoreDiscussion(q,live,restart);
  if(!live())return;
  updateResumeBar(q)
 }
 const sort=q.order==='active'?1:0;
 if(reset&&library?.ready){
  if(!jumping){ensureDiscussion(q);startLocal(q)}
  else{q.local=null;localProgress(q)}
 }
 if(q.authorName){
  q.page=q.pages=1;q.autoOpen=false;
  if(!restored)savePostBatch(q,[],true);
  ensureDiscussion(q);paintAuthor(q);return
 }
 if(restored){
  paintQuery(q);return
 }
 const fetchPage=async n=>{
  if(!live()||q.stop)return null;
  status.textContent='正在核对第 '+n+' 页…';
  const data=await read('find',q.key,n,sort,f.type);
  return live()?data:null
 };
 try{
  let data=await fetchPage(page);
  if(!data)return;
  if(!feed.hidden&&!q.stop)ensureDiscussion(q);
  q.pages=Math.max(page,Math.min(10000,data.pages));
  // With chronological results only, seek backwards to an old date without scanning intervening posts.
  if(reset&&!jumping&&!sort&&data.groups===1&&f.end&&data.oldest>f.end&&q.pages>1){
   let lo=2,hi=q.pages;
   while(lo<hi&&!q.stop){
    const mid=Math.floor((lo+hi)/2),probe=await fetchPage(mid);
    if(!probe)return;
    if(probe.oldest&&probe.oldest>f.end)lo=mid+1;else hi=mid
   }
   if(!q.stop){page=lo;q.target=page+4;data=await fetchPage(page);if(!data)return}
  }
  q.page=page;q.scanned+=data.scanned;
  const fresh=[];
  for(const p of data.items){
   if(q.items.has(p.id)&&!q.items.get(p.id).local||!accepts(p,data.terms[p.id],f))continue;
   if(q.items.get(p.id)?.local)box.querySelector('[data-id="'+p.id+'"]')?.remove();
   q.items.set(p.id,p);q.hits.set(p.id,data.terms[p.id]);
   fresh.push({entry:p,terms:data.terms[p.id]})
  }
  if(!data.scanned||(!sort&&data.groups===1&&f.start&&data.oldest&&data.oldest<f.start))q.pages=page;
  savePostBatch(q,fresh,reset);
  paintQuery(q)
 }catch(e){
  if(!live())return;
  q.retry=()=>{if(live()&&!q.busy)searchBatch(page,reset,jumping)};
  if(q.items.size)paintQuery(q);else empty(box,e.message);
  status.textContent=e.message;
  if(!q.talk&&!feed.hidden&&!q.stop)ensureDiscussion(q)
 }
}
// Keep all forum strings as text nodes, including apparent markup and search operators.
function markText(root,words){
 if(!words?.length)return;
 const tokens=[...new Set(words.filter(Boolean))].sort((a,b)=>b.length-a.length);
 if(!tokens.length)return;
 const re=new RegExp(tokens.map(w=>w.replace(/[.*+?^$()|[\]\\]/g,'\\$&')).join('|'),'giu');
 const walker=document.createTreeWalker(root,NodeFilter.SHOW_TEXT),nodes=[];
 while(walker.nextNode())if(!walker.currentNode.parentElement.closest('mark,.pin,button,.level'))nodes.push(walker.currentNode);
 for(const node of nodes){
  const s=node.data,frag=document.createDocumentFragment();let i=0;
  for(const m of s.matchAll(re)){
   frag.append(s.slice(i,m.index),el('mark','hitWord',m[0]));i=m.index+m[0].length
  }
  if(i){frag.append(s.slice(i));node.replaceWith(frag)}
 }
}
function unmark(root){
 for(const m of root.querySelectorAll('mark.hitWord')){
  const p=m.parentNode;m.replaceWith(document.createTextNode(m.textContent));p.normalize()
 }
}
function resultCard(p,words){
 const row=card(p);row.classList.add('result');
 if(p.local){
  const bar=row.querySelector('.reactions');
  bar.replaceChildren(el('span','',p.comments+' 评论 · '+p.likes+' 赞'),el('span','views','本地记录 · 打开查看最新内容'))
 }
 const tag=el('span','resultType',tabName(p.type));row.querySelector('.byline').insertBefore(tag,row.querySelector('.ref'));
 const text=row.querySelector('.bodytext');
 if(text){
  const s=p.text.replace(/\s+/g,' '),lower=s.toLowerCase();
  const positions=words.map(t=>lower.indexOf(t.toLowerCase())).filter(i=>i>=0);
  const index=positions.length?Math.min(...positions):0;
  const start=index<38?0:index-18;
  text.textContent=(start?'…':'')+s.slice(start,start+140)+(s.length>start+140?'…':'');
  markText(text,words)
 }
 const title=row.querySelector('.title');if(title)markText(title,words);
 return row
}
function markStory(body,p){
 const words=query?.hits.get(p.id);if(!body||!words)return;
 for(const n of body.querySelectorAll('.title,.bodytext'))markText(n,words)
}
const inside=$('#insideFind'),insideText=$('#insideText'),insideLoad=$('#insideLoad');
let matchIndex=0,insideVersion=0;
function closeInside(){
 if(inside.hidden)return;
 ++insideVersion;inside.hidden=true;insideText.value='';insideLoad.disabled=false;
 unmark(detail);if(current)markStory(detail.querySelector('.story'),current)
}
function openInside(){
 if(!current)return;
 inside.hidden=false;insideText.focus();insideText.select();scanInside(false)
}
function moreDiscussion(){
 return detail.querySelector('#floors .more[data-pending],#nextComments[data-pending]')
}
function stepInside(delta,scroll=true){
 const matches=detail.querySelectorAll('mark.hitWord');
 const previous=detail.querySelector('mark.focusWord');previous?.classList.remove('focusWord');
 matchIndex=matches.length?(matchIndex+delta+matches.length)%matches.length:0;
 $('#insideCount').textContent=matches.length?(matchIndex+1)+' / '+matches.length:insideText.value?'0 条':'';
 const target=matches[matchIndex];if(!target)return;
 target.classList.add('focusWord');
 if(scroll)target.scrollIntoView({block:'center'})
}
function scanInside(scroll=true){
 if(inside.hidden)return;
 const focused=scroll?null:detail.querySelector('mark.focusWord');
 const parent=focused?.parentElement;
 const offset=parent?[...parent.querySelectorAll('mark.hitWord')].indexOf(focused):0;
 unmark(detail);
 const s=insideText.value.trim();
 if(s){
  const short=detail.querySelector('.bodytext.short');if(short)short.nextElementSibling?.click();
  for(const n of detail.querySelectorAll('.story .title,.story .bodytext,.story .poll,.words>p,.words>.name>b,.story .name>span:first-child'))markText(n,[s])
 }
 const previous=parent?.querySelectorAll('mark.hitWord')[offset];
 matchIndex=previous?[...detail.querySelectorAll('mark.hitWord')].indexOf(previous):0;
 stepInside(0,scroll);
 insideLoad.hidden=!moreDiscussion();insideLoad.textContent='继续查找未加载的评论和回复'
}
insideText.oninput=()=>{++insideVersion;insideLoad.disabled=false;scanInside()};
inside.onsubmit=e=>{e.preventDefault();stepInside(1)};
insideText.onkeydown=e=>{if(e.shiftKey&&e.key==='Enter'){e.preventDefault();stepInside(-1)}};
$('#insidePrev').onclick=()=>stepInside(-1);$('#insideClose').onclick=closeInside;
insideLoad.onclick=async()=>{
 const ticket=++insideVersion;insideLoad.disabled=true;
 const before=detail.querySelectorAll('mark.hitWord').length;
 for(let i=0;i<5;i++){
  const b=moreDiscussion();if(!b||!b.onclick)break;
  const count=detail.querySelectorAll('.comment').length;
  insideLoad.textContent='继续查找中…';
  await b.onclick();
  if(ticket!==insideVersion)return;
  if(b.pager?.failed)break;
  if(detail.querySelectorAll('.comment').length===count&&b.isConnected&&!b.hidden)break;
  if(detail.querySelectorAll('mark.hitWord').length>before)break
 }
 if(ticket!==insideVersion)return;
 insideLoad.disabled=false;scanInside(false);
 const size=detail.querySelectorAll('mark.hitWord').length;
 if(size>before){matchIndex=before;stepInside(0)}
 else toast(moreDiscussion()?'本批没有新匹配，可继续查找':'当前讨论已查完')
};

// Cross-post discussion search. Each step is a single page, so navigation,
// pausing and foreground requests can take priority between pages.
function clearDiscussion(){
 pauseDiscussion(query?.talk);
 $('#talkList').replaceChildren();$('#talkResults').hidden=true;
 $('#talkProgress').hidden=true;$('#postResults').hidden=false;$('#talkStatus').textContent='';
}
function showScope(q){
 localProgress(q);
 const posts=q.scope==='posts';
 $('#talkResults').hidden=posts;$('#postResults').hidden=!posts;$('#queryInfo').hidden=!posts;
 $('#queryTools').classList.toggle('discussionMode',!posts);
 for(const b of document.querySelectorAll('[data-scope]')){
  b.classList.toggle('on',q.scope===b.dataset.scope);b.setAttribute('aria-pressed',b.classList.contains('on'))
 }
 $('[data-order="active"]').hidden=!posts||!!q.authorName;
 $('[data-order="best"]').hidden=posts&&!!q.authorName;
 $('[data-order="comments"]').hidden=!posts;
 $('#qAuthor').parentElement.hidden=!!q.authorName;
 $('#qField').parentElement.hidden=!posts||!!q.authorName;
 $('#qComment').parentElement.hidden=!posts;
 queryHeader(q);renderDiscussion(q)
}
for(const b of document.querySelectorAll('[data-scope]'))b.onclick=()=>{
 if(!query||query.scope===b.dataset.scope)return;
 toggleFilters(false);closeDetail();feed.scrollTop=0;query.scope=b.dataset.scope;query.talkLimit=50;
 showScope(query)
};
function matchingEntries(q){
 const f=q.filters,d=q.talk,key=JSON.stringify([f.start,f.end,f.author,f.pic,q.discussionOrder]);
 if(!d)return {comments:[],replies:[]};
 if(d.index?.key===key)return d.index;
 const score=h=>q.discussionOrder==='new'?0:q.discussionOrder==='likes'?h.entry.likes:
  Math.min(16,h.entry.likes)+Math.min(10,100/(h.entry.text.length+1));
 const compare=(a,b)=>score(b)-score(a)||time(b.entry).localeCompare(time(a.entry))||b.entry.id-a.entry.id;
 const sets={key,comments:[],replies:[],add(h,sorted=true){
  const c=h.entry,date=time(c).slice(0,10);
  if((f.start&&date<f.start)||(f.end&&date>f.end)||(f.author&&!normalizeSearch(c.author).includes(f.author))||(f.pic&&!c.images.length))return;
  const rows=h.kind==='reply'?sets.replies:sets.comments;
  if(!sorted){rows.push(h);return}
  let lo=0,hi=rows.length;
  while(lo<hi){const m=(lo+hi)>>>1;if(compare(h,rows[m])<0)hi=m;else lo=m+1}
  rows.splice(lo,0,h)
 }};
 for(const h of d.results.values())sets.add(h,false);
 sets.comments.sort(compare);sets.replies.sort(compare);
 return d.index=sets
}
function discussionCounts(q,groups=matchingEntries(q)){
 for(const b of document.querySelectorAll('[data-scope]')){
  const scope=b.dataset.scope,count=scope==='posts'?q.items.size:groups[scope].length;
  b.querySelector('span').textContent=String(count)
 }
 const no=$('#list .qEmpty');
 if(no){
  no.querySelector('.seeDiscussion')?.remove();
  const n=groups.comments.length+groups.replies.length;
  if(n)no.prepend(btn('查看 '+n+' 条匹配的讨论',()=>{
   const scope=groups.comments.length?'comments':'replies';
   $('[data-scope="'+scope+'"]').click()
  },'seeDiscussion qChip'))
 }
}
function discussionCard(h){
 const c=h.entry;
 const b=selectableRow('talkCard',()=>show({id:h.postId},false,h));
 b.dataset.hit=c.id;
 const line=el('span','talkLine');
 line.append(h.kind==='official'?avatar(c):profileAvatar(c),el('b','',c.author||'匿名'),el('span','resultType',h.kind==='official'?'校务回复':h.kind==='reply'?'楼中楼':'评论'),el('time','',time(c)));
 const body=el('span','talkBody',c.text);markText(body,h.terms);
 b.append(line,body);
 if(h.parent)b.append(el('span','talkQuote','原评论  ·  '+h.parent));
 const link=el('span','talkLink');
 link.append(el('span','',tabName(h.type)+'  ·  #MP'+h.postId),el('strong','',h.title||'查看原帖'),el('span','',c.likes+' 赞  ›'));
 b.append(link);return b
}
function discussionProgress(d){
 $('#talkProgress').hidden=!d;
 if(!d)return;
 const waiting=Math.ceil((d.retryAt-Date.now())/1000);
 const label=d.stopped?'已结束':d.done?(d.repeated||d.skipped?'本轮结束':'已查完可见页'):d.pause?'已暂停':
  waiting>0&&d.running?'等待重试 '+waiting+' 秒':d.warning?'已中断':'自动查找中';
 const stats=['已查 '+(d.listed||0)+' 帖',d.scanned+' 条讨论'];
 if(d.historyPage)stats.push('历史第 '+d.historyPage+' 页');
 if(d.skipped)stats.push('跳过 '+d.skipped+' 页');
 if(d.repeated)stats.push('重复页 '+d.repeated);
 $('#talkStatus').textContent=[label,...stats].join(' · ')+(d.warning&&!d.stopped?'　'+d.warning:'');
 $('#talkStatus').title='历史页码是已读取的帖子列表进度，部分讨论仍在排队。跳过或重复的页面可能影响覆盖范围。';
 $('#talkNext').textContent=d.stopped||d.done?'重新查找':d.running?'暂停':d.warning?'重试':'恢复';
 $('#talkNext').disabled=d.running&&d.pause;
 $('#talkStop').hidden=d.stopped||d.done;
}
function renderDiscussion(q){
 const d=q.talk,groups=matchingEntries(q);discussionCounts(q,groups);
 discussionProgress(d);
 if(q.scope==='posts')return;
 const list=$('#talkList'),all=groups[q.scope];
 q.check?.();
 const anchor=resultAnchor(list);
 if(anchor?.node.dataset.hit){
  const pos=all.findIndex(h=>h.entry.id===+anchor.node.dataset.hit);
  if(pos>=q.talkLimit-12)q.talkLimit=Math.max(q.talkLimit,Math.min(all.length,pos+30))
 }
 const rows=all.slice(0,q.talkLimit);
 if(!rows.length){
  const box=el('div','qEmpty');
  box.append(el('strong','',!d||d.running?'正在跨帖查找…':'已查范围内暂无匹配'),
    el('span','','按发帖时间向前查找'+(q.filters.type?tabName(q.filters.type):'全站')+'的可见讨论。'+(q.scope==='comments'?'评论含校务回复。':'楼中楼按回复内容匹配。')));
  list.replaceChildren(box);return
 }
 const cards=new Map(Array.from(list.children,b=>[+b.dataset.hit,b]));
 syncResults(list,rows.map(h=>cards.get(h.entry.id)||discussionCard(h)),anchor)
}
function ensureDiscussion(q){
 if(q.talk){renderDiscussion(q);return}
 q.talkLimit=50;
 q.talk={board:q.filters.type,results:new Map(),matches:new Map(),cursor:'',posts:0,scanned:0,steps:0,done:false};
 scanDiscussion(q)
}
function pauseDiscussion(d,stop=false){
 if(!d)return;
 d.pause=true;if(stop)d.stopped=true;
 d.wake?.();
 if(query?.talk===d)discussionProgress(d)
}
async function discussionDelay(d){
 try{await Promise.race([call('discussionDelay'),new Promise(resolve=>d.wake=resolve)])}
 finally{d.wake=null}
}
async function scanDiscussion(q){
 const d=q.talk;
 if(!d||d.running)return;
 const live=()=>query===q&&q.talk===d;
 d.running=true;d.pause=false;d.warning='';d.failures=0;renderDiscussion(q);
 try{
  while(live()&&!d.pause&&!d.done&&!feed.hidden){
   if($('#visitor').open){await discussionDelay(d);continue}
   if(d.retryAt>Date.now()){
    discussionProgress(d);await discussionDelay(d);continue
   }
   const r=await read('discuss',q.key,d.board,d.cursor);
   if(!live())return;
   if(r.saveFailed)progressFailure();
   for(const h of r.items)if(!d.results.has(h.entry.id)){
    d.results.set(h.entry.id,h);d.index?.add(h)
   }
   for(const k of ['cursor','posts','listed','scanned','steps','done','skipped','warning','historyPage','repeated'])d[k]=r[k];
   if(q.authorName&&r.postHits.length){
    for(const p of r.postHits)d.matches.set(p.id,p);
    paintAuthor(q)
   }
   if(d.warning){
    if(!r.retryAfter)break;
    d.retryAt=Date.now()+1000*Math.max(r.retryAfter,5*2**d.failures);
    if(++d.failures>4)break
   }else{d.failures=0;d.retryAt=0}
   if(r.items.length)renderDiscussion(q);else discussionProgress(d);
   if(d.done||d.pause)break;
   if(!demo&&!d.warning)await discussionDelay(d)
  }
 }catch(e){d.warning=e.message}
 finally{d.running=false;if(live())renderDiscussion(q)}
}
$('#talkNext').onclick=()=>{
 const d=query?.talk;if(!d)return;
 if(d.running){setTalkFlag(d,1);pauseDiscussion(d);return}
 if(d.done||d.stopped){
  const q=query,board=q.filters.type;q.talk=null;q.stop=false;$('#talkList').replaceChildren();renderDiscussion(q);
  const live=()=>query===q&&q.filters.type===board;
  const start=()=>{if(!live())return;ensureDiscussion(q);if(library?.ready)startLocal(q);if(q.authorName)paintAuthor(q)};
  if(canResume())restoreDiscussion(q,live,true).then(start);else start()
 }else{setTalkFlag(d,0);scanDiscussion(query)}
};
$('#talkStop').onclick=()=>{setTalkFlag(query?.talk,2);pauseDiscussion(query?.talk,true)};
function removeDiscussionHit(postId,floorId){
 const d=query.talk;
 if(!floorId)d.matches.delete(postId);
 for(const [k,h] of d.results)if(h.postId===postId&&(!floorId||h.entry.id===floorId||h.rootId===floorId))d.results.delete(k);
 d.index=null;renderDiscussion(query)
}
function highlightDiscussion(h){
 const node=detail.querySelector('[data-floor="'+h.entry.id+'"]');
 if(!node){toast('这条讨论已不可用');return}
 markText(node.querySelector('.words>p'),h.terms);
 node.classList.add('located');node.scrollIntoView({block:'center'})
}
async function focusDiscussion(h,v,tools,rows){
 const version=++commentVer;
 const banner=el('div','locatedNote');banner.id='locatedBanner';
 banner.append(el('span','',h.kind==='reply'?'已定位到楼中楼':'已定位到评论'),btn('查看全部评论',floors,'link'));
 tools.after(banner);empty(rows,'正在核对原楼层…');
 try{
  const root=await read('locatedFloor',h.rootId,h.postId);
  if(v!==detailVer||version!==commentVer)return;
  if(h.kind==='reply'&&!root.replies.some(c=>c.id===h.entry.id)){
   const child=await read('locatedFloor',h.entry.id,h.postId);
   if(v!==detailVer||version!==commentVer)return;
   root.replies.unshift(child)
  }
  comments=[root];rows.replaceChildren(commentRow(root,v));highlightDiscussion(h)
 }catch(e){
  if(v!==detailVer||version!==commentVer)return;
  banner.firstChild.textContent='暂时无法定位';empty(rows,e.message,floors);banner.scrollIntoView({block:'center'})
 }
}
