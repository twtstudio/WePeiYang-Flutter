// SPDX-License-Identifier: GPL-3.0
// Show cached posts immediately, then reopen the account's saved chronological walk.
const visitor=$('#visitor'),recentPosts=new Map(),visits=new Map(),visitPages=new Map();
let visiting=null,returnVisit=null,visitVersion=0;
function selectableRow(cls,open){
 const row=el('div',cls);
 row.setAttribute('role','link');row.tabIndex=0;row.onclick=open;
 row.onkeydown=e=>{
  if(e.target===row&&(e.key==='Enter'||e.key===' ')){e.preventDefault();open()}
 };
 return row
}
function visibleWriter(p){
 const name=normalizeSearch(p.author);
 return !!name&&!p.look?.anonymous&&!/^(匿名(用户|同学)?|已注销(用户)?|用户已注销|已删除|未知用户|anonymous)$/.test(name)
}
function profileAvatar(p){
 const face=avatar(p);
 if(!visibleWriter(p))return face;
 const b=btn('',e=>{e.stopPropagation();openVisit(p)},'visitLink','查看 '+p.author+' 的主页');
 b.setAttribute('aria-label',b.title);b.append(face);return b
}
function sameWriter(profile,p){
 if(!visibleWriter(p)||profile.name!==normalizeSearch(p.author))return false;
 const a=profile.writer.look?.authorKey,b=p.look?.authorKey;
 return !a||!b||a===b
}
function cacheVisitPage(page,ids){
 visitPages.delete(page);visitPages.set(page,{ids,until:Date.now()+120000});
 if(visitPages.size>200)visitPages.delete(visitPages.keys().next().value)
}
function rememberVisiblePosts(op,data){
 let rows;
 if(op==='post')rows=[data];
 else if(op==='discuss'){
  rows=data.postHits;
  if(data.historyRows?.length){
   cacheVisitPage(data.historyPage,data.historyRows.map(p=>p.id));
   rows=rows.concat(data.historyRows)
  }
 }
 else if(['list','featured','find','search','fav','history','mine'].includes(op))rows=data.items;
 if(!rows)return;
 for(const p of rows){
  if(!p?.id)continue;
  recentPosts.delete(p.id);
  if(visibleWriter(p))recentPosts.set(p.id,p);
  if(recentPosts.size>3500)recentPosts.delete(recentPosts.keys().next().value);
  for(const v of visits.values()){
   if(sameWriter(v,p))v.posts.set(p.id,p);
   else v.posts.delete(p.id)
  }
 }
}
function forgetVisiblePost(id){
 recentPosts.delete(id);visitPages.clear();
 for(const v of visits.values())v.posts.delete(id)
}
function resetVisits(){
 dismissVisit();returnVisit=null;visits.clear();recentPosts.clear();visitPages.clear()
}
function dismissVisit(){
 ++visitVersion;
 if(visiting)visiting.scroll=$('#visitScroll').scrollTop;
 visiting=null;
 if(visitor.open)visitor.close();
 $('#visitList').replaceChildren();$('#visitIdentity').replaceChildren()
}
function leaveStory(){
 const back=returnVisit;closeDetail();
 if(back)openVisit(back.writer,true)
}
function openVisit(writer,back=false){
 if(!visibleWriter(writer))return;
 const name=normalizeSearch(writer.author),key=JSON.stringify([name,writer.look?.authorKey||0]);
 const v=visits.get(key)||{key,name,posts:new Map(),page:0,signatures:new Set(),order:'new',limit:30};
 visits.delete(key);visits.set(key,v);
 if(visits.size>8)visits.delete(visits.keys().next().value);
 visiting=v;v.writer=writer;
 for(const p of recentPosts.values())if(sameWriter(v,p))v.posts.set(p.id,p);
 // Include the clicked post even if a long session has evicted its list page.
 if(Array.isArray(writer.poll)&&!v.posts.has(writer.id))v.posts.set(writer.id,writer);
 const info=el('div'),nameLine=el('div','name'),title=el('b','',writer.author);
 title.id='visitName';nameLine.append(title,badge(writer.look?.level));
 info.append(nameLine,el('small'));$('#visitIdentity').replaceChildren(avatar(writer),info);
 paintVisit(v);
 if(!visitor.open)visitor.showModal();
 if(library?.ready)localVisit(v).catch(()=>{if(visiting===v)toast('本地查询失败，仍可联网查找')});
 $('#visitScroll').scrollTop=back?v.scroll||0:0;
 if(canResume()&&!v.loaded)beginVisit(v);
 else if(!v.paused&&!v.end&&!v.error)scanVisit(v)
}
function visitPost(p,v){
 const row=selectableRow('visitPost',()=>{
  dismissVisit();show(p);returnVisit=v
 });
 row.dataset.id=p.id;
 const lead=el('div','visitLead');
 lead.append(el('span','resultType',tabName(p.type)),el('time','',time(p)),el('span','ref','#MP'+p.id));
 row.append(lead);
 if(p.title)row.append(el('h3','title',p.title));
 if(p.text)row.append(el('p','bodytext',p.text.replace(/\s+/g,' ')));
 pictures(row,p,false);
 const stats=el('div','visitStats');
 stats.append(pic('uil_comment-alt-dots','react'),el('span','',p.comments),pic('like_outlined','react'),el('span','',p.likes),el('span','views',p.views+'次浏览'));
 row.append(stats);return row
}
function visitStatus(v){
 const status=v.loading?'读取进度中':v.error||v.end||(v.paused?'已暂停':'正在查找历史帖');
 $('#visitStatus').textContent=(v.resumed?'已接续 · ':v.localCount?'本地已查 · ':'')+status+(v.page?' · 已查 '+v.page+' 页':'');
 const toggle=$('#visitToggle');
 toggle.disabled=$('#visitRefresh').disabled=!!v.loading;
 toggle.hidden=!!v.end;toggle.textContent=v.error?'重试':v.paused?'恢复':'暂停';
 $('#visitCount').textContent=v.posts.size;
 const fallback=!v.writer.look?.authorKey||[...v.posts.values()].some(p=>!p.look?.authorKey);
 $('#visitIdentity small').textContent=fallback?'按显示昵称匹配，可能有同名用户':'仅展示当前账号可见的帖子'
}
function paintVisit(v){
 visitStatus(v);
 $('#visitNew').classList.toggle('on',v.order==='new');
 $('#visitPopular').classList.toggle('on',v.order==='likes');
 const list=$('#visitList'),scroll=$('#visitScroll');
 const rows=[...v.posts.values()].sort((a,b)=>(v.order==='likes'?b.likes-a.likes:0)||time(b).localeCompare(time(a))||b.id-a.id);
 $('#visitMore').hidden=rows.length<=v.limit;
 if(!rows.length){
  const box=el('div','qEmpty');
  box.append(el('strong','','已查范围内暂未找到帖子'),el('span','',v.end?'论坛未返回更多匹配内容。':'这里只查发帖，评论和楼中楼请用 @昵称 搜索。'));
  list.replaceChildren(box);return
 }
 const y=scroll.scrollTop;
 list.replaceChildren(...rows.slice(0,v.limit).map(p=>visitPost(p,v)));
 scroll.scrollTop=y
}
// The feed reports this page's length as total. Continue until empty or repeated.
// Share recently checked list pages across profiles, never load comment threads here.
async function scanVisit(v){
 const ticket=++visitVersion;
 const live=()=>visiting===v&&ticket===visitVersion&&visitor.open;
 v.paused=false;v.error='';visitStatus(v);
 try{
  while(live()){
   const page=v.page+1,cached=visitPages.get(page);
   const reuse=cached&&cached.until>Date.now()&&cached.ids.every(id=>recentPosts.has(id));
   const before=v.posts.size;
   const rows=reuse?cached.ids.map(id=>recentPosts.get(id)):(await read('list',0,page,0)).items;
   if(!live())return;
   if(!rows.length){v.end='已到列表末尾';saveVisit(v);break}
   const ids=rows.map(p=>p.id),signature=ids.slice().sort().join(',');
   if(v.signatures.has(signature)){v.end='列表重复，已停止';saveVisit(v);break}
   v.signatures.add(signature);v.page=page;
   const matches=rows.filter(p=>sameWriter(v,p));
   for(const p of matches)v.posts.set(p.id,p);
   if(v.loaded)await saveVisit(v,signature,matches);
   if(!live())return;
   if(!reuse)cacheVisitPage(page,ids);
   if(v.posts.size!==before||page===1)paintVisit(v);else visitStatus(v);
   if(!reuse&&!demo)await call('discussionDelay')
  }
 }catch(e){if(live())v.error=e.message}
 finally{if(live())paintVisit(v)}
}
$('#visitBack').append(icon('back'));$('#visitBack').onclick=dismissVisit;
visitor.oncancel=e=>{e.preventDefault();dismissVisit()};
visitor.onclick=e=>{if(e.target===visitor)dismissVisit()};
paths.refresh='M20 11a8 8 0 1 0-2 6M20 4v7h-7';
$('#visitRefresh').append(icon('refresh'));
$('#visitRefresh').onclick=()=>{
 const v=visiting;v.page=0;v.end='';v.resumed=false;v.paused=false;
 v.signatures.clear();visitPages.clear();saveVisit(v,'',[],true);scanVisit(v)
};
$('#visitToggle').onclick=()=>{
 const v=visiting;
 if(v.paused||v.error){v.paused=false;saveVisit(v);scanVisit(v)}
 else{++visitVersion;v.paused=true;saveVisit(v);paintVisit(v)}
};
for(const [id,order] of [['visitNew','new'],['visitPopular','likes']])$('#'+id).onclick=()=>{
 visiting.order=order;saveVisit(visiting);$('#visitScroll').scrollTop=0;paintVisit(visiting)
};
function moreVisitPosts(){
 if(!visiting||$('#visitMore').hidden)return;
 visiting.limit+=30;paintVisit(visiting)
}
$('#visitMore').onclick=moreVisitPosts;
const visitScroll=$('#visitScroll');
visitScroll.addEventListener('scroll',()=>{
 if(visitor.open&&visiting&&visitScroll.scrollTop>0&&!$('#visitMore').hidden&&nearPostEnd(visitScroll,$('#visitList')))moreVisitPosts()
},{passive:true});
