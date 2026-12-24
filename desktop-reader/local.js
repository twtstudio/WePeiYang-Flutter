// SPDX-License-Identifier: GPL-3.0
let library=null,libraryTimer,libraryRequest=0;
function libraryLabel(){
 return '本地库 · '+library.posts+' 帖 · '+library.comments+' 评论 · '+library.replies+' 楼中楼'
}
function stopLibrary(){
 clearTimeout(libraryTimer);libraryRequest++;library=null;$('#indexBar').hidden=true
}
async function refreshLibrary(action='status'){
 clearTimeout(libraryTimer);
 const ticket=++libraryRequest;
 try{
  const state=await call('archive',{action});
  if(ticket!==libraryRequest)return;
  library=state;
  if(!state.ready){if(state.phase)toast(state.phase);return}
  if(action==='clear'){
   resetVisits();recent=[];
   if(query)$('#leaveSearch').click()
  }
  if(query)localProgress(query);
  if(sheet.open&&$('#dbPanel'))libraryMenu();
 }catch(e){if(ticket===libraryRequest)toast(e.message)}
 finally{
  if(ticket===libraryRequest&&library?.ready)libraryTimer=setTimeout(()=>refreshLibrary(),5000)
 }
}
function libraryMenu(){
 if(!library?.ready){toast(library?.phase||'本地库尚未就绪');return}
 const a=library,panel=el('div');panel.id='dbPanel';
 const stats=el('div','dbStats');
 for(const [n,t] of [[a.posts,'帖子'],[a.comments,'评论'],[a.replies,'楼中楼']]){
  const cell=el('div');cell.append(el('strong','',n.toLocaleString()),el('span','',t));stats.append(cell)
 }
 panel.append(stats,el('b','',a.phase),el('p','','历史列表已查 '+a.page+' 页 · 待查任务 '+a.pending+' · 跳过 '+a.skipped),
  el('p','',a.last?'上次收录 '+a.last:'正在准备首次收录'));
 const e=a.estimate;
 if(e&&!a.paused&&!a.blocked&&e.ended===0){
  const pace=e.pagesPerMinute>0?'近期每分钟 '+e.pagesPerMinute+' 次请求 · 已合批 '+e.batchCalls+' 次':'正在测量收录速度';
  const eta=e.hours>0?'按连续运行估算，约剩 '+(e.hours<=72?Math.ceil(e.hours)+' 小时':Math.ceil(e.hours/24)+' 天'):
   e.historyPages?'正在统计评论和回复页数':'历史总量暂未确定';
  const line=el('div','dbPace');
  line.append(el('p','',pace),el('strong','',eta));
  line.title='历史进度仍按每页 10 帖折算。大页请求最多取 40 条。预估含评论和楼中楼，休眠、网络和新增内容都会影响耗时。';
  panel.append(line)
 }
 const toggle=btn(a.paused||a.blocked?'开启自动收录':'暂停自动收录',()=>refreshLibrary(a.paused||a.blocked?'resume':'pause'),'link');
 const clear=btn('清空当前账号的本地库',()=>menu('清空本地搜索库？',[
  el('p','prompt','将移除本账号的本地索引、帖子副本、联网搜索和收录进度，并暂停收录。不会删除论坛上的内容。'),
  btn('取消',libraryMenu),action('确认清空',()=>refreshLibrary('clear'),'danger')
 ]),'danger');
 menu('本地搜索库',[panel,el('small','','后台收录在下次登录时继续。联网搜索和作者主页在再次打开时续查，各保留最近 24 组进度。'),toggle,action('清除联网搜索进度',clearTracks),clear])
}
function localProgress(q){
 const s=q.local?.[q.scope];
 $('#indexBar').hidden=!library?.ready||!s;
 if(!s||!library?.ready)return;
 $('#indexDetails').textContent=s.error?'本地查询失败 · 查看进度':
  (s.loading?'正在查本地库':'本地命中 '+s.n+' 条'+(s.more?'＋':''))+' · '+library.posts+' 帖已入库';
 $('#indexMore').hidden=!s.error;
 $('#indexMore').disabled=s.loading
}
$('#indexDetails').onclick=libraryMenu;
$('#indexMore').onclick=()=>loadLocal(query,query.scope);
function startLocal(q){
 q.local={};
 for(const scope of new Set([q.scope,'posts','comments','replies'])){
  q.local[scope]={offset:0,n:0};loadLocal(q,scope)
 }
}
async function loadLocal(q,scope){
 const s=q.local[scope],d=q.talk;
 if(s.loading||!d)return;
 s.loading=true;s.error=false;localProgress(q);
 const live=()=>query===q&&q.local?.[scope]===s&&q.talk===d;
 try{
  const data=await call('archive',{action:'search',key:q.key,scope,offset:s.offset,board:q.filters.type});
  if(!live())return;
  s.more=data.more&&data.offset>s.offset;s.offset=data.offset;
  for(const h of data.items){
   const p=h.entry,f=q.filters;
   if(scope==='posts'){
    if(!accepts(p,h.terms,f))continue;
    if(q.authorName&&!d.matches.has(p.id))d.matches.set(p.id,p);
    if(!q.items.has(p.id)){q.items.set(p.id,p);q.hits.set(p.id,h.terms)}
   }else{
    const date=time(p).slice(0,10);
    if(f.start&&date<f.start||f.end&&date>f.end||f.author&&!normalizeSearch(p.author).includes(f.author)||f.pic&&!p.images.length)continue;
    if(!d.results.has(p.id)){d.results.set(p.id,h);d.index?.add(h)}
   }
   s.n++
  }
  if(scope==='posts'&&s.n){
   q.autoOpen=false;paintQuery(q)
  }
  renderDiscussion(q)
 }catch(e){if(live())s.error=true}
 finally{if(live()){s.loading=false;localProgress(q);q.check()}}
}
// Never wait for an HTTP page before displaying known posts from this author.
async function localVisit(v){
 const id=ver,serial=v.localSerial=(v.localSerial||0)+1;
 let offset=0;
 do{
  const data=await call('archive',{action:'search',key:'@'+v.name,scope:'posts',offset,board:0});
  if(id!==ver||visiting!==v||serial!==v.localSerial)return;
  for(const {entry:p} of data.items)if(sameWriter(v,p)&&!v.posts.has(p.id))v.posts.set(p.id,p);
  offset=data.offset;v.localCount=offset;
  paintVisit(v);
  if(!data.more)return
 }while(visiting===v)
}
