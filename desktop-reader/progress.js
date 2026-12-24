// SPDX-License-Identifier: GPL-3.0
// These operations are window-only. The database and its lifetime belong to the current login.
function canResume(){return !demo&&library?.ready&&!clearingTracks}
let clearingTracks=false,progressWarned=false;
function progressFailure(){
 if(!progressWarned){toast('联网进度读写失败，本次仍可查找');progressWarned=true}
}
async function progress(action,kind,key,extras={}){
 if(!canResume())return null;
 const session=ver;
 try{return await call('progress',{action,kind,key,...extras})}
 catch{if(session===ver)progressFailure();return null}
}
async function loadSavedHits(kind,key,live,add){
 for(let offset=0;live();offset+=40){
  const batch=await progress('rows',kind,key,{offset});
  if(!live()||!batch)return;
  for(const row of batch.rows)add(row);
  if(!batch.more)return
 }
}
function postKey(q){
 const f=q.filters;
 return JSON.stringify([q.key,q.order,f.type,f.field,f.author,f.pic,f.comment,f.start,f.end,f.when])
}
function updateResumeBar(q){
 const bar=$('#resumeBar');bar.hidden=!canResume()||!q;
 if(!bar.hidden)$('#resumeNote').textContent=q.resumed?'已接续上次搜索 · 缓存可能过期':'按账号自动保存联网进度'
}
function savePostBatch(q,rows,reset){
 if(!canResume()||query!==q)return;
 const {page,pages,scanned,filters,order}=q;
 progress('save','posts',postKey(q),{term:q.key,state:{term:q.key,page,pages,scanned,filters,order},rows,reset})
}
async function restorePosts(q,latest,live){
 const saved=await progress('load','posts',postKey(q),{term:q.key,latest});
 if(!saved||!live())return false;
 if(latest){
  q.filters={...saved.filters};q.order=saved.order;
  if(+q.filters.when){
   const date=new Date();date.setDate(date.getDate()-Number(q.filters.when)+1);
   q.filters.start=dayKey(date);
   if(q.filters.start!==saved.filters.start)return false
  }
 }
 q.page=saved.page;q.pages=saved.pages;q.scanned=saved.scanned;
 q.autoOpen=false;q.resumed=true;
 await loadSavedHits('posts',postKey(q),live,h=>{
  q.items.set(h.entry.id,h.entry);q.hits.set(h.entry.id,h.terms)
 });
 return true
}
async function restoreDiscussion(q,live,reset=false){
 const board=q.filters.type,key=board+'/'+q.key;
 const saved=await progress('load','talk',key,{term:q.key,board,reset});
 if(!live()||!saved)return;
 const d={...saved,board,track:key,results:new Map(),matches:new Map(),running:false};
 if(saved.steps||saved.pause||saved.stopped){
  q.resumed=true;
  await loadSavedHits('talk',key,live,h=>{
   if(h.postId)d.results.set(h.entry.id,h);
   else d.matches.set(h.entry.id,h.entry)
  })
 }
 if(!live())return;
 q.talk=d;
 if(q.stop){d.pause=true;setTalkFlag(d,1)}
 updateResumeBar(q);
 if(d.pause||d.done||d.stopped||feed.hidden)renderDiscussion(q);
 else scanDiscussion(q)
}
function setTalkFlag(d,flags){
 if(d?.track)progress('flag','talk',d.track,{flags})
}
$('#restartSearch').onclick=()=>{
 if(!query||!canResume())return;
 pauseDiscussion(query.talk);query.talk=null;query.resumed=false;query.local=null;
 $('#talkList').replaceChildren();renderDiscussion(query);
 searchBatch(1,true,false,true)
};
function clearTracks(){
 menu('清除联网搜索进度？',[
  el('p','prompt','将清除当前账号保存的关键词搜索、作者主页进度和对应结果。已收录的论坛资料会保留。'),
  btn('取消',libraryMenu),action('确认清除',async()=>{
   clearingTracks=true;
   try{
    if(query)$('#leaveSearch').click();
    resetVisits();recent=[];
    await call('progress',{action:'clear'});
    toast('联网搜索进度已清除')
   }catch(e){toast(e.message)}finally{clearingTracks=false}
  },'danger')
 ])
}
function saveVisit(v,signature='',rows=[],reset=false){
 if(!canResume()||!v.loaded||visiting!==v)return;
 const {author,look}=v.writer;
 const writer={author,look:{authorKey:look?.authorKey||0,level:look?.level,avatar:look?.avatar,frame:look?.frame}};
 const state={writer,page:v.page,end:v.end||'',paused:!!v.paused,order:v.order};
 return progress('save','visit',v.key,{state,signature,rows:rows.map(entry=>({entry})),reset})
}
async function beginVisit(v){
 const ticket=++visitVersion;
 const live=()=>visiting===v&&ticket===visitVersion&&visitor.open;
 v.loading=true;visitStatus(v);
 const state=await progress('load','visit',v.key);
 if(!live())return;
 if(state){
  await loadSavedHits('visit',v.key,live,h=>{
   if(sameWriter(v,h.entry)&&!v.posts.has(h.entry.id))v.posts.set(h.entry.id,h.entry)
  });
  if(!live())return;
  for(const block of state.marks)for(const sig of block.split(';'))if(sig)v.signatures.add(sig);
  v.page=state.page;v.paused=state.paused;v.order=state.order;v.end=state.end;v.resumed=true
 }
 v.loaded=true;v.loading=false;paintVisit(v);
 if(!v.end&&!v.paused)scanVisit(v)
}
async function savedSearches(){
 hideHints();keyword.blur();
 const slot=el('div','savedSearches','正在读取进度…');
 menu('继续上次查找',[slot,btn('清除联网搜索进度',clearTracks,'danger')]);
 const results=await progress('recent');
 if(!sheet.open||!slot.isConnected)return;
 if(!results?.length){slot.textContent=results?'暂无进度。搜索关键词或打开作者主页后会自动保存。':'进度暂不可用';return}
 slot.replaceChildren();
 for(const r of results){
  const row=action('',()=>r.writer?openVisit(r.writer):startQuery(r.term),'savedTrack');
  const label=r.writer?'主页 · '+r.writer.author:r.term;
  const detail=r.writer?'已查 '+r.page+' 页':(r.board?tabName(r.board):'全站')+' · 帖子第 '+r.page+' 页 · 讨论第 '+r.discussion+' 页';
  row.append(el('strong','',label),el('span','',detail+(r.paused?' · 已暂停':r.done?' · 本轮结束':'')));
  slot.append(row)
 }
}
