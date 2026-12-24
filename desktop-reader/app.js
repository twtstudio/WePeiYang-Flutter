'use strict';
const art=window.art, $=s=>document.querySelector(s);
function el(tag,cls='',text=''){const n=document.createElement(tag);n.className=cls;n.textContent=text;return n}
function btn(label,action,cls='',title=''){
  const b=el('button',cls,label);b.type='button';b.onclick=action;if(title)b.title=title;return b
}
function pic(src,cls='',alt=''){
  const img=el('img',cls);img.alt=alt;img.loading='lazy';img.src=art[src]||src;img.onerror=()=>img.remove();return img
}
const paths={
  search:'M17 10a7 7 0 1 0-14 0 7 7 0 0 0 14 0m-2 5 6 6',
  eye:'M2 12Q12-4 22 12 12 28 2 12M15 12a3 3 0 1 1-6 0 3 3 0 1 1 6 0',
  back:'M20 12H4m7-7-7 7 7 7',left:'M15 4l-8 8 8 8',
  mail:'M2 4h20v16H2zM2 5l10 7 10-7',plus:'M5 12h14M12 5v14',
  group:'M5 10a3 3 0 1 1 6 0 3 3 0 1 1-6 0M2 20v-2q6-7 12 0v2zM15 8a3 3 0 1 1 0 5M16 16q6-1 6 4h-5'
};
function icon(k){
  const svg=document.createElementNS('http://www.w3.org/2000/svg','svg'),path=document.createElementNS(svg.namespaceURI,'path');
  for(const [a,v] of Object.entries({viewBox:'0 0 24 24',fill:'none',stroke:'currentColor','stroke-width':2,'stroke-linecap':'round','stroke-linejoin':'round'}))svg.setAttribute(a,v);
  path.setAttribute('d',paths[k]);svg.append(path);return svg
}
for(const [id,k] of Object.entries({find:'search',eye:'eye',back:'back',mail:'mail',fab:'plus'}))$('#'+id).append(icon(k));
$('#logo').src=art.ic_launcher;
let seq=0,waiting=new Map(),timer;
function call(op,params={}){return new Promise((resolve,reject)=>{
 const id=++seq;waiting.set(id,{resolve,reject});window.chrome.webview.postMessage({op,seq:id,...params});
})}
window.chrome.webview.addEventListener('message',({data:r})=>{
 if(r.published){toast((demo?'示例 · ':'')+'本机助手已'+({publish:'发帖',comment:'评论',reply:'回复'}[r.published]||'发布'));return}
 const q=waiting.get(r.seq);if(!q)return;waiting.delete(r.seq);
 if(r.error)q.reject(new Error(r.error));else q.resolve(r.data)
});
async function read(...args){
 const session=ver,data=await call('read',{args:args.map(String)});
 if(session===ver)rememberVisiblePosts(args[0],data);
 return data
}
function toast(text){$('#toast').textContent=text;clearTimeout(timer);timer=setTimeout(()=>$('#toast').textContent='',2600)}
function empty(node,text,retry){
 const m=el('div','empty',text);if(retry)m.append(btn('重试',retry,'link'));node.replaceChildren(m)
}
let demo,sharing,me,tabs=[],unread=[],banners=[],suggest='',ver=0,feedVer=0,sideVer=0,detailVer=0,commentVer=0;
let section,sort=1,collapsed=new Set(),current,comments=[],official=[],order=0,owner=0,mode='lake',channel=0;
let single=false,hiddenId=true,posterIndex=0;
const main=$('main'),article=$('article'),feed=$('#feed'),other=$('#other'),detail=$('#detail'),sheet=$('#sheet');
const wide=()=>!single && matchMedia('(min-width: 990px)').matches;
const names={0:'全部',1:'校务',2:'湖底',3:'学习',4:'交往',5:'二次元',6:'摆摊',10:'Bugs',13:'美食',14:'深圳'};
const tabName=id=>tabs.find(x=>x.id===id)?.shortname||names[id]||tabs.find(x=>x.id===id)?.name||'湖底';
const time=x=>(x.time||'').replace('T',' ').slice(0,19);
const greeting=()=>{const h=new Date().getHours();return h<5||h>=19?'晚上好':h<12?'早上好':h<14?'中午好':h<17?'下午好':'傍晚好'};
const colors=['#5ec05b','#5b96de','#9f69ed','#ff87b2','#f8be19','#205b4e','#4c4d71','#361b6b','#821439','#f77511'];
function badge(level){
 const n=el('span','level',level?'LV'+level:'');n.hidden=!level;n.style.backgroundColor=colors[Math.min(9,Math.floor(level/10))]+'cf';return n
}
function avatar(p){
 const a=el('div','avatar'),who=p.author||'匿名',l=p.look||{};
 a.style.backgroundColor=colors[who.charCodeAt(0)%colors.length];a.append(who.match(/[\u4e00-\u9fa5]/)?.[0]||Array.from(who)[0]);
 if(l.avatar)a.append(pic(l.avatar,'photo'));if(l.frame)a.append(pic(l.frame,'frame'));return a
}
function byline(p){
 const row=el('div','byline'),person=el('div','person'),name=el('div','name');
 name.append(el('span','',p.author||'匿名'),badge(p.look?.level));person.append(name,el('time','',time(p)));
 row.append(profileAvatar(p),person,el('span','ref','#MP'+p.id));return row
}
function reactions(p,full=false,comment=false,root=0){
 const n=el('div','reactions');n.dataset.target=(comment?'floor':'post')+p.id;
 n.model=p;n.render=()=>{
  const l=p.look||{},add=(key,on,value,label)=>{
   const b=btn('',e=>{e.stopPropagation();react(p,comment,key)},'hit '+key,(on?'取消':'')+label);
   b.setAttribute('aria-pressed',!!on);b.setAttribute('aria-label',b.title);
   b.append(pic(key+'_'+(on?'filled':'outlined'),'react'));if(value!=null)b.append(el('b','',String(value)));n.append(b)
  };
  n.replaceChildren();
  if(!full&&!comment)n.append(pic('uil_comment-alt-dots','react'),el('b','',p.comments));
  add('like',l.liked,p.likes,'点赞');if(full)add('favorite',l.fav,l.favorites||0,'收藏');add('dislike',l.disliked,null,'踩');
  if(comment)n.append(btn('回复',()=>compose('reply',p,root||p.id),'replyBtn'));
  if(!full)n.append(el('span','views',comment?time(p):p.views+'次浏览'));
 };
 n.render();return n
}
let gallery=[],photoIndex;
function zoom(images,i){
 gallery=images;photoIndex=(i+images.length)%images.length;
 const v=$('#viewer');v.querySelector('img').src=images[photoIndex];v.querySelector('span').textContent=(photoIndex+1)+' / '+images.length;
 if(!v.open)v.showModal()
}
$('#viewer img').onclick=()=>zoom(gallery,photoIndex+1);
$('#viewer button').onclick=()=>$('#viewer').close();
$('#viewer').onclose=()=>{$('#viewer img').removeAttribute('src');gallery=[]};
// Local drawings for the offline gallery. Online cards only display forum images.
function samples(){
 return [['#f5be7b','#d78054','#943f2f','晨光'],['#79b2cb','#3d7fa1','#123952','晴日'],['#9d9fc7','#666aaa','#2d2e5b','暮色']].map(([sky,wall,ink,label],i)=>{
  const svg='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 340 340">'+
   '<rect width="340" height="340" fill="'+sky+'"/><circle cx="'+(257-60*i)+'" cy="'+[148,88,138][i]+'" r="53" fill="#fff6ce"/>'+
   '<path fill="'+wall+'" d="M0 220L0 172H94V141H122V100H149V78H193V100H218V141H246V172H340V240H0Z"/>'+
   '<path fill="'+ink+'" d="M0 239V202H112V155H132V141H208V155H228V202H340V239Z"/>'+
   '<path stroke="'+sky+'" stroke-width="56" stroke-dasharray="14 12" d="M120 194H228"/>'+
   '<circle cx="170" cy="119" r="14" fill="#fff6ce"/><path d="M170 109v11l8 4" stroke="'+ink+'" stroke-width="3" fill="none"/>'+
   '<path fill="'+ink+'" opacity=".55" d="M0 245H340L340 289H232V315H108V289H0Z"/>'+
   '<path stroke="#fff6ce" stroke-width="4" d="M20 267h72m55 11h72m48-10h48M47 301h124m82 8h33"/>'+
   '<text x="23" y="55" fill="#fff" font-family="Microsoft YaHei" font-weight="bold" font-size="31">'+label+'</text></svg>';
  return 'data:image/svg+xml;charset=utf-8,'+encodeURIComponent(svg)
 })
}
function pictures(row,p,full=false){
 const imgs=demo&&p.id===8001?samples():(p.images||[]).map(src=>demo?demoImages.get(src.split('/').pop()):src).filter(Boolean);if(!imgs.length)return;
 const grid=el('div','photos '+(imgs.length===1?'one':imgs.length===2?'two':'three'));
 imgs.slice(0,full?imgs.length:3).forEach((src,i)=>{
   const b=btn('',e=>{e.stopPropagation();zoom(imgs,i)},'tile','放大图片');
   const img=pic(src,'','查看原图');img.onerror=()=>b.classList.add('failed');b.append(img);
   if(!full&&i===2&&imgs.length>3)b.append(el('span','extra','+'+(imgs.length-3)));grid.append(b)
 });row.append(grid)
}
function content(node,p,full=false){
 const title=el(full?'h1':'h3','title'),labels={top:'置顶',recommend:'精华',activity:'活动'};
 if(labels[p.look?.label])title.append(el('span','pin',labels[p.look.label]));
 title.append(p.title);if(title.textContent)node.append(title);
 if(p.text){
  const text=el('p','bodytext',p.text);node.append(text);
  if(full && (p.text.length>170||p.text.split('\n').length>8)){
    text.classList.add('short');const expand=btn('全文   共'+Array.from(p.text).length+'字',()=>{
      expand.textContent=text.classList.toggle('short')?'全文   共'+Array.from(p.text).length+'字':'收起'
    },'link');node.append(expand)
  }
 }
 if(full)for(const option of p.poll||[])node.append(el('div','poll',option.text+'　'+option.votes+' 票'));
 pictures(node,p,full)
}
function card(p){
 const row=el('section','item');row.tabIndex=0;row.setAttribute('role','button');row.dataset.id=p.id;
 if(p.look?.label==='top')row.classList.add('pinned');
 row.append(byline(p));content(row,p);row.append(reactions(p));row.onclick=()=>show(p);
 row.onkeydown=e=>{if(e.target===row&&e.key==='Enter')show(p)};return row
}
let remembered=false,signingIn=false;
async function login(example,restore=false){
 if(signingIn)return;
 signingIn=true;
 const allow=!restore&&$('#consent').checked;
 $('#resuming').hidden=!restore;$('#signin').hidden=restore;$('#signin').inert=true;
 $('#enter').disabled=$('#sample').disabled=true;$('#error').textContent='';$('#enter').textContent='正在登录…';
 try{
  const task=restore?call('restore'):example?call('demo',{allow}):call('login',{account:$('#account').value,password:$('#password').value,allow,remember:$('#remember').checked});
  $('#password').value='';$('#password').type='password';
  const result=await task;
  if(!example)$('#recovery').hidden=true;
  if(!result.signedIn){$('#error').textContent=result.warning||'';return}
  $('#signin').reset();remembered=result.remember;
  demo=example;sharing=result.sharing;showPublishing(false);$('.demo').hidden=!demo;
  $('#welcome').hidden=true;main.hidden=false;
  if(result.warning)toast(result.warning);
 }catch(e){
  if(restore)$('#recovery').hidden=false;
  $('#error').textContent=e.message;return
 }finally{
  signingIn=false;$('#signin').inert=false;$('#resuming').hidden=true;$('#signin').hidden=false;
  $('#enter').disabled=$('#sample').disabled=false;$('#enter').textContent='登录'
 }
  const id=++ver;me=null;unread=[];tabs=[];banners=[];suggest='';sort=1;collapsed.clear();posterIndex=0;
  startAcademics();
  if(!demo)refreshLibrary();
  openFeed('list',2);
  for(const op of ['tabs','me','unread','banners','recommend']){
    if(id!==ver)return;
    try{
      const data=await read(op);if(id!==ver)return;
      if(op==='tabs'){tabs=data.filter(x=>x.id>0);navigation()}
      if(op==='me'){me=data;welcome();if(mode==='my')profileHeader();if($('#campusName'))$('#campusName').textContent=me.author||'北洋人'}
      if(op==='unread'){unread=data;mailCount()}
      if(op==='banners'){banners=data;poster()}
      if(op==='recommend'){suggest=data;$('#keyword').placeholder='搜索帖子、评论、楼中楼    Ctrl+K'}
    }catch(e){if(op==='tabs'&&id===ver)toast('分区加载失败，暂用默认分区')}
  }
}
$('#retryLogin').onclick=()=>login(false,true);
$('#forget').onclick=async()=>{
 try{await call('forget');$('#recovery').hidden=true;$('#error').textContent='';$('#account').focus()}
 catch(e){$('#error').textContent=e.message}
};
$('#eye').onclick=()=>{const p=$('#password');p.type=p.type==='password'?'text':'password';$('#eye').title=p.type==='password'?'显示密码':'隐藏密码'};
$('#signin').onsubmit=e=>{e.preventDefault();login(false)};$('#sample').onclick=()=>login(true);
async function logout(){
 stopAcademics();
 postBuffers.clear();
 stopLibrary();
 resetVisits();
 resetSearch();
 drafts.clear();demoImages.clear();editing=null;
 sheet.close();++ver;++sideVer;++feedVer;closeDetail();
 try{await call('logout')}catch(e){$('#error').textContent=e.message;$('#recovery').hidden=false}
 remembered=false;main.hidden=true;$('#welcome').hidden=false;me=null;other.replaceChildren();
 for(const id of ['#tabs','#greet','#list','#poster','#actions','#detailbar'])$(id).replaceChildren();
 $('#keyword').value='';$('#keyword').placeholder='搜索帖子或输入 #MP 帖号';sharing=false;showPublishing(false);hiddenId=true;$('#account').focus()
}
function mailCount(){
 const mail=$('#mail');mail.replaceChildren(icon('mail'));const num=unread.reduce((a,b)=>a+b,0);
 if(num)mail.append(el('sup','',num>99?'99+':num))
}
function welcome(){$('#greet').textContent=greeting()+'，'+(me?.author||'北洋人')}
function poster(){
 const box=$('#poster');box.replaceChildren();
 const ad=banners[posterIndex];
 if(ad){
  const img=pic(ad.image,'banner',ad.title);img.onerror=()=>{banners=banners.filter(x=>x!==ad);posterIndex=0;poster()};
  const b=btn('',()=>zoom(banners.map(x=>x.image),posterIndex),'bannerbtn','查看活动海报');b.append(img);
  if(ad.title)b.append(el('span','adname',ad.title));box.append(b);
  if(banners.length>1){
   const dots=el('div','dots');banners.forEach((x,i)=>dots.append(btn('',()=>{posterIndex=i;poster()},i===posterIndex?'active':'','第 '+(i+1)+' 张')));box.append(dots)
  }
 }else{
  const b=btn('',()=>openFeed('featured',0),'promo','阅读精华帖');
  b.append(el('strong','','青年湖底'),el('b','','一起逛逛精华帖！'),el('em','','TWT'),el('span','','#微北洋'),el('i','','“'));box.append(b)
 }
}
function dock(){
 const bar=$('#dock');bar.replaceChildren();
 const buttons=[['home','校园首页 · 课表与服务',campusHome],['lake','青年湖底',()=>mode==='home'?returnFeed():openFeed('list',2)],['ai',publishing?'Codex 自动发布已开启':'Codex 助手',()=>settings(true)],['my','我的',()=>side('my')]];
 for(const [key,label,action] of buttons){
  const b=btn('',action,'',label);b.id='go-'+key;b.append(pic(key+(mode===key?'':'_grey'),'',label));bar.append(b)
 }
}
function navigation(){
 const bar=$('#tabs');bar.replaceChildren();
 const items=tabs.length?tabs:[2,1,3,10,4,13,6,14,5].map(id=>({id}));
 function add(label,cmd,key){
   const sel=section.cmd===cmd&&section.key===key,b=btn(label,()=>openFeed(cmd,key),sel?'on':'');
   if(cmd==='list'&&key===1){
     b.classList.add('school');const tri=el('span','triangle');tri.title='按部门查看';b.append(tri);
     b.onclick=e=>sel||e.target===tri?departments():openFeed('list',1)
   }
   bar.append(b);if(sel)requestAnimationFrame(()=>{bar.scrollLeft=Math.max(0,b.offsetLeft-bar.offsetLeft-(bar.clientWidth-b.offsetWidth)/2)})
 }
 if(section.cmd==='search')add('搜索','search',section.key);
 if(section.cmd==='list'&&!section.key)add('全部','list',0);
 add('精华','featured',0);
 for(const x of items)add(tabName(x.id),'list',x.id);
 add('公告','notices',0)
}
$('#tabs').onwheel=e=>{if(Math.abs(e.deltaY)>Math.abs(e.deltaX)&&$('#tabs').scrollWidth>$('#tabs').clientWidth){$('#tabs').scrollLeft+=e.deltaY;e.preventDefault()}};
async function departments(){
 const row=el('div','dept');menu('校务专区',[row]);row.append(action('全部校务',()=>openFeed('list',1)),action('校务公告',()=>openFeed('notices',0)));
 try{const list=await read('departments');for(const d of list)row.append(action(d.name,()=>openFeed('list',1,d)))}
 catch(e){row.append(el('small','',e.message))}
}
function openFeed(cmd,key,dept=null){
 postBuffers.delete(other);
 configureSearch(cmd,key);
 ++sideVer;other.hidden=true;feed.hidden=false;other.replaceChildren();$('#fab').hidden=false;
 mode='lake';section={cmd,key,dept};$('#keyword').value=cmd==='search'?key:'';
 $('#deptName')?.remove();
 if(dept){const b=btn(dept.name+'  ×',()=>openFeed('list',1));b.id='deptName';$('#tabs').after(b)}
 dock();navigation();welcome();poster();mailCount();
 $('#poster').hidden=$('#greet').hidden=cmd!=='list'||key!==2;$('.sort').hidden=cmd==='notices'||cmd==='search';
 loadFeed(1)
}
function fold(){
 const nodes=$('#list').querySelectorAll('.pinned'),hide=collapsed.has(section.key);
 for(const n of nodes)n.hidden=hide;
 $('#fold').hidden=!nodes.length;$('#fold').textContent=hide?'展开置顶帖':'折叠置顶帖'
}
$('#fold').onclick=()=>{const k=section.key;collapsed.has(k)?collapsed.delete(k):collapsed.add(k);fold()};
$('#normal').onclick=()=>{sort=1;loadFeed(1)};$('#latest').onclick=()=>{sort=0;loadFeed(1)};
// One sequential page pipeline per post list. Ignore old responses after navigation.
const postBuffers=new Map();
function nearPostEnd(view,box){
 if(view.scrollHeight-view.scrollTop-view.clientHeight<=3*view.clientHeight)return true;
 const marker=box.children[box.childElementCount-12];
 return view.scrollTop>0&&marker&&!marker.hidden&&marker.getBoundingClientRect().top<=view.getBoundingClientRect().bottom
}
function bufferPosts(view,box,more,valid,fetchPage,onPage){
 const state={page:0,target:5,busy:false,failed:false,ended:false};
 const ids=new Set();
 postBuffers.set(view,state);
 const live=()=>valid()&&postBuffers.get(view)===state;
 const visible=()=>!view.hidden&&view.clientHeight>0&&!document.hidden&&!$('dialog[open]');
 const retry=()=>{if(!live()||state.busy)return;state.failed=false;more.hidden=true;fill()};
 async function fill(){
  if(!live()||state.busy||state.failed||state.ended)return;
  if(state.page&&!visible())return;
  if(state.page===state.target){
   if(!nearPostEnd(view,box))return;
   state.target+=3
  }
  state.busy=true;
  try{
   while(live()&&state.page<state.target){
    if(state.page){
     // Leave time for clicks and comments between background requests.
     await new Promise(resolve=>setTimeout(resolve,200));
     if(!live()||!visible())return
    }
    const page=state.page+1,rows=await fetchPage(page);
    if(!live())return;
    // The forum may report just the current page size as its total.
    const fresh=[],fragment=document.createDocumentFragment(),batch=new Set();
    for(const p of rows){
     if(ids.has(p.id)||batch.has(p.id))continue;
     batch.add(p.id);fresh.push(p);fragment.append(card(p))
    }
    if(!fresh.length){
     state.ended=true;
     if(page===1)empty(box,'暂时没有相关内容',()=>{state.ended=false;retry()});
     return
    }
    if(page===1)box.replaceChildren();
    box.append(fragment);state.page=page;
    for(const id of batch)ids.add(id);
    onPage?.(fresh,page);
    if(demo){state.ended=true;return}
   }
  }catch(e){
   if(!live())return;
   state.failed=true;
   if(!state.page)empty(box,e.message,retry);
   else{more.textContent='加载失败，点击重试';more.title=e.message;more.onclick=retry;more.hidden=false}
  }finally{
   state.busy=false;
   if(live()&&state.page===state.target&&visible()&&view.scrollTop>0)state.check()
  }
 }
 let scheduled=false;
 state.check=()=>{
  if(scheduled||state.busy||state.failed||state.ended||!live())return;
  scheduled=true;requestAnimationFrame(()=>{scheduled=false;fill()})
 };
 fill()
}
const postViewport=new ResizeObserver(entries=>{
 for(const entry of entries)postBuffers.get(entry.target)?.check()
});
for(const view of [feed,other]){
 postViewport.observe(view);
 view.addEventListener('scroll',()=>postBuffers.get(view)?.check(),{passive:true})
}
function resumePosts(){for(const state of postBuffers.values())state.check()}
document.addEventListener('visibilitychange',resumePosts);
for(const dialog of document.querySelectorAll('dialog'))dialog.addEventListener('close',resumePosts);
async function loadFeed(page){
 postBuffers.delete(feed);
 const box=$('#list'),more=$('#more');
 more.hidden=true;more.removeAttribute('title');more.onclick=null;
 if(section.cmd==='search')return searchBatch(page,true);
 more.classList.remove('queryMore');
 const v=++feedVer,{cmd,key,dept}=section,order=sort;
 $('#normal').classList.toggle('on',!!order);$('#latest').classList.toggle('on',!order);
 closeDetail();feed.scrollTop=0;empty(box,'加载中…');$('#fold').hidden=true;
 if(cmd==='notices'){
  try{
   const rows=await read(cmd);if(v!==feedVer)return;
   if(!rows.length){empty(box,'暂时没有相关内容',()=>loadFeed(1));return}
   box.replaceChildren(...rows.map(noticeCard));
   if(wide()&&!feed.hidden&&!current&&article.hidden)show(rows[0],true)
  }catch(e){if(v===feedVer)empty(box,e.message,()=>loadFeed(1))}
  return
 }
 bufferPosts(feed,box,more,()=>v===feedVer,
  async n=>(await (cmd==='featured'?read(cmd,n,order):read(cmd,key,n,order,...(dept?[dept.id]:[])))).items,
  (fresh,n)=>{
   if(n===1||fresh.some(p=>p.look?.label==='top'))fold();
   if(n===1&&wide()&&!feed.hidden&&!current&&article.hidden){
    const p=fresh.find(x=>x.look?.label!=='top'||!collapsed.has(key));if(p)show(p)
   }
  })
}
function closeDetail(){
 returnVisit=null;
 discussionBuffers.clear();
 closeInside();
 ++detailVer;++commentVer;article.hidden=true;main.classList.remove('split');detail.replaceChildren();current=null;comments=[];official=[];
}
$('#back').onclick=leaveStory;
// Scrolling, Ctrl+F and retries share one cursor per thread. Schedule just
// one background reply page at a time, even when many previews are visible.
const discussionBuffers=new Set();
let discussionFrame=0,replyBusy=false;
function checkDiscussion(){
 if(discussionFrame||!discussionBuffers.size)return;
 discussionFrame=requestAnimationFrame(()=>{
  discussionFrame=0;
  if(document.hidden||!detail.clientHeight||$('dialog[open]'))return;
  for(const pager of discussionBuffers)pager.check()
 })
}
detail.addEventListener('scroll',checkDiscussion,{passive:true});
new ResizeObserver(checkDiscussion).observe(detail);
document.addEventListener('visibilitychange',checkDiscussion);
for(const dialog of document.querySelectorAll('dialog'))dialog.addEventListener('close',checkDiscussion);

function discussionPager(box,button,root=null){
 const post=current,v=detailVer,sortOrder=order,only=owner;
 const list=root?root.replies:comments,seen=new Set(list.map(c=>c.id));
 const pager={page:0,target:5,failed:false,ended:false};
 let pending=null,timer=0;
 const live=()=>v===detailVer&&button.isConnected&&button.pager===pager;
 function stop(){
  discussionBuffers.delete(pager);
  clearTimeout(timer)
 }
 pager.check=()=>{
  if(!live())return stop();
  if(timer||pending||pager.failed||pager.ended)return;
  if(root){
   if(replyBusy)return;
   const rect=box.getBoundingClientRect(),view=detail.getBoundingClientRect();
   if(rect.bottom<view.top||rect.top>view.bottom+view.height)return;
   if(pager.page>=pager.target){
    const marker=box.children[box.childElementCount-12];
    if(rect.bottom-view.bottom>3*view.height&&(!marker||marker.getBoundingClientRect().top>view.bottom))return;
    pager.target+=3
   }
   replyBusy=true;
   load().finally(()=>setTimeout(()=>{replyBusy=false;checkDiscussion()},200));
   return
  }
  if(pager.page>=pager.target){
   if(!nearPostEnd(detail,box))return;
   pager.target+=3
  }
  load()
 };
 async function fetchNext(){
  const n=pager.page+1;
  try{
   const {items}=await (root?read('replies',root.id,n):read('comments',post.id,n,sortOrder,only));
   if(!live())return;
   const fresh=[],fragment=document.createDocumentFragment(),batch=new Set();
   for(const c of items){
    if(seen.has(c.id)||batch.has(c.id))continue;
    batch.add(c.id);fresh.push(c);fragment.append(commentRow(c,v,!!root,root?.id))
   }
   if(n===1&&!root)box.replaceChildren();
   // A fast scroll can pass this thread while a page is on the wire.
   // Compensate only for movement not already handled by scroll anchoring.
   const above=root&&box.getBoundingClientRect().bottom<=detail.getBoundingClientRect().top;
   const priorHeight=above?box.offsetHeight:0,priorScroll=detail.scrollTop;
   box.append(fragment);list.push(...fresh);pager.page=n;
   if(above)detail.scrollTop=priorScroll+box.offsetHeight-priorHeight;
   for(const id of batch)seen.add(id);
   if(!list.length&&!root)empty(box,only?'楼主还没有评论':'暂无评论');
   // Reply page one can be identical to the inline preview.
   if(items.length<10||(!fresh.length&&n>1)||(root&&list.length>=root.replyCount)){
    pager.ended=true;stop();delete button.dataset.pending;
    if(root)button.remove()
   }
  }catch(e){
   if(!live())return;
   pager.failed=true;stop();
   if(!root&&n===1)empty(box,e.message,load);
   else{button.textContent='加载失败，点击重试';button.title=e.message;button.hidden=false}
  }finally{
   pending=null;
   if(button.pager===pager)box.removeAttribute('aria-busy');
   if(!live())stop();
   else if(!pager.failed&&!pager.ended)timer=setTimeout(()=>{timer=0;checkDiscussion()},200);
   if(v===detailVer&&box.isConnected&&button.pager===pager)scanInside(false)
  }
 }
 function load(){
  if(!live()||pager.ended)return;
  if(pending)return pending;
  clearTimeout(timer);timer=0;
  discussionBuffers.add(pager);pager.failed=false;button.hidden=true;
  box.setAttribute('aria-busy','true');
  if(!root&&!pager.page)empty(box,'正在加载评论…');
  pending=fetchNext();return pending
 }
 button.dataset.pending='';button.pager=pager;button.onclick=load;
 if(root){
  button.hidden=true;
  discussionBuffers.add(pager);checkDiscussion()
 }
 return load
}
function commentRow(c,v,sub=false,root=0,isOfficial=false){
 const row=el('div','comment'),body=el('div','words'),head=el('div','name');
 row.dataset.floor=c.id;
 head.append(el('b','',c.author||'匿名'),badge(c.look?.level));
 const label=sub?'回复':'评论';
 head.append(btn('•••',()=>menu(label+'选项',[
  action('复制'+label,()=>copyText(c.text)),...deleteActions(c,label,isOfficial)
 ]),'dotsbtn',label+'选项'));
 body.append(head,el('p','',(c.to?'回复 '+c.to+'：':'')+c.text));pictures(body,c,true);
 if(isOfficial){if(current.look?.owner)body.append(btn('回复校务部门',()=>compose('officialReply',c),'replyBtn'))}
 else body.append(reactions(c,false,true,root));
 row.append(isOfficial?avatar(c):profileAvatar(c),body);
 if(!sub&&(c.replies.length||c.replyCount)){
  const box=el('div','replies'),b=btn('加载失败，点击重试',null,'more');
  box.append(...c.replies.map(x=>commentRow(x,v,true,c.id)));body.append(box);
  if(c.replyCount>c.replies.length){body.append(b);discussionPager(box,b,c)}
 }
 return row
}
function floors(){
 const rows=$('#floors'),next=$('#nextComments');
 if(!current||!rows)return;
 ++commentVer;comments=[];$('#locatedBanner')?.remove();
 $('#popular').classList.toggle('on',order===2);$('#chrono').classList.toggle('on',order!==2);
 $('#chrono').textContent='时间 '+['↓','↑','⇅'][order];$('#owner').classList.toggle('on',!!owner);next.hidden=true;
 return discussionPager(rows,next)()
}
async function show(summary,notice=false,match=null){
 closeDetail();const v=detailVer;
 article.hidden=false;main.classList.add('split');$('#detailbar').replaceChildren();$('#detailbar').hidden=true;
 $('article h2').textContent=notice?'公告':'冒泡';empty(detail,'加载中…');
 try{
  const p=notice?summary:await read('post',summary.id);if(v!==detailVer)return;
  current=p;detail.replaceChildren();detail.scrollTop=0;const body=el('div','story');
  if(notice){body.append(el('h1','title',p.title),el('time','',(p.author||p.sender||'')+'　'+time(p)),el('p','bodytext',p.text));detail.append(body);return}
  body.append(byline(p));content(body,p,true);markStory(body,p);
  const meta=el('div','meta');meta.append(btn('# '+(p.tag||p.department||tabName(p.type)),()=>openFeed('list',p.type),'link'),el('span','views',p.views+'次浏览'));body.append(meta);
  const insideBtn=btn('',openInside,'insideBtn','帖内查找 · Ctrl+F');insideBtn.append(icon('search'));meta.insertBefore(insideBtn,meta.lastChild);
  const area=el('div'),tools=el('div','sort commentsort'),rows=el('div'),next=btn('加载失败，点击重试',null,'more');
  const popular=btn('默认',()=>{order=2;floors()}),chrono=btn('时间 ↓',()=>{order=order===0?1:0;floors()}),only=btn('只看楼主',()=>{owner=1-owner;floors()});
  popular.id='popular';chrono.id='chrono';only.id='owner';rows.id='floors';next.id='nextComments';next.hidden=true;owner=0;order=0;
  tools.append(popular,chrono,only);detail.append(body,area,tools,rows,next);
  const bottom=$('#detailbar');bottom.hidden=false;bottom.append(btn('友善回复，真诚沟通',()=>compose('comment'),'jump','写评论'),reactions(p,true));
  syncPost(p);
  if(p.type===1){
   try{const off=await read('official',p.id);if(v!==detailVer)return;official=off;
    for(const c of off){const o=el('div','official');o.append(el('b','','校务回复'),commentRow(c,v,false,0,true));area.append(o)}
   }catch{if(v!==detailVer)return;area.textContent='校务回复暂时无法加载'}
  }
  if(match&&match.kind!=='official')await focusDiscussion(match,v,tools,rows);
  else{
   await floors();
   if(match&&v===detailVer)highlightDiscussion(match)
  }
 }catch(e){if(v===detailVer)empty(detail,e.message,()=>show(summary,notice))}
}
function plain(){
 const p=current,out=[demo?'【离线虚构示例】':'青年湖底',p.title,p.type==null?'公告':'#MP'+p.id,(p.author||p.sender||'')+' '+time(p),p.text,...(p.images||[])];
 for(const o of p.poll||[])out.push(o.text+' '+o.votes+' 票');
 function add(c,prefix){out.push(prefix+(c.author||'匿名')+' '+time(c)+'  '+c.text,...c.images);for(const x of c.replies)add(x,'    ↳ ')}
 if(p.type!=null)out.push('\n已加载的回复和评论');
 for(const c of official)add(c,'[校务] ');for(const c of comments)add(c,'');return out.join('\r\n')
}
async function copyText(text){
 if(!text)return;try{await call('copy',{text});toast('已复制')}catch(e){toast(e.message)}
}
function noticeCard(p){
 const b=btn('',()=>show(p,true),'notice');b.append(el('strong','',p.title),el('time','',time(p)),el('p','',p.text));return b
}
const inboxNames=['点赞','评论','校务回复','湖底通知'];
function mailboxItem(x,i){
 if(channel===3)return noticeCard(x);
 const b=selectableRow('message',()=>x.post?show(x.post):toast('原帖已不可用')),head=el('div','msghead'),who=el('div');
 const f=channel===2?x.reply:x.floor,p=x.post;
 const circle=el('div','group');circle.append(icon('group'));
 head.append(channel===1&&f?profileAvatar(f):circle,who);
 if(channel===0){
  const count=(x.kind===1?f:p)?.likes;
  const label=el('div');label.append(el('b','',count?'共计 '+count+'名用户 ':'有人 '),'为你点赞');who.append(label)
 }else who.append(el('b','',channel===2?'校务回复':(f?.author||'匿名')+(x.kind===0?' 回复了你的冒泡':' 回复了你的评论')));
 who.append(el('time','',time(f||x)||'某时某刻'));
 const box=el('div','quote');
 if((channel!==0||x.kind===1)&&f)box.append(el('p','',(channel===0&&f.author?f.author+'：':'')+f.text));
 if(p){
  const post=el('div','origin');
  if(p.images?.length)post.append(pic(p.images[0],'thumb'));
  post.append(el('p','',p.title||p.text),el('div','',p.likes+' 点赞  ·  '+p.comments+' 评论  ·  '+(p.look?.favorites||0)+' 收藏'));box.append(post)
 }
 if(channel===0?i<(unread[0]||0):!x.read)box.classList.add('unread');
 b.append(head,box);return b
}
let previous='lake';
function profileHeader(){
 const target=$('#profile');if(!target)return;
 const user=me||{author:'微北洋',look:{}},head=el('div','sky'),row=el('div','identity');
 const mailbox=btn('',()=>side('inbox'),'','消息中心'),gear=btn('',()=>settings(false),'','设置');
 mailbox.append(icon('mail'));gear.append(pic('setting'));head.append(mailbox,gear);
 const line=el('div','name');line.append(el('b','',user.author||'微北洋'),badge(user.look?.level));head.append(line);
 const info=el('div','info');
 const ids=btn((user.school?(hiddenId?'••••••'+user.school.slice(-4):user.school)+'　':'')+(user.mp?'MPID: '+String(user.mp).padStart(6,'0'):''),()=>{hiddenId=!hiddenId;profileHeader()},'ids','显示或隐藏学号');
 info.append(ids);
 if(user.next){
  const progress=el('progress');progress.max=Math.max(1,user.next-user.start);progress.value=Math.max(0,user.points-user.start);
  info.append(progress,el('small','', '还需 '+Math.max(0,user.next-user.points)+' 点经验升至下一级 ('+user.points+'/'+user.next+')'))
 }
 row.append(avatar(user),info);const shortcuts=el('div','shortcuts');
 for(const [op,src,title] of [['inbox','mymsg','消息中心'],['history','history','历史浏览'],['fav','myfav','我的收藏']]){
  const b=btn('',()=>side(op));b.append(pic(src),title);shortcuts.append(b)
 }
 target.replaceChildren(head,row,shortcuts)
}
async function side(key,page=1){
 postBuffers.delete(other);
 pauseDiscussion(query?.talk);
 const v=++sideVer;
 if(page===1){
  closeDetail();if(key==='inbox'&&mode!=='inbox')previous=mode;
  mode=key;feed.hidden=true;other.hidden=false;other.replaceChildren();$('#fab').hidden=true;dock();
  if(key==='my'){
   const p=el('div');p.id='profile';other.append(p);profileHeader();
  }else{
   const top=el('div','subtop'),header=el('header'),back=btn('',()=>key!=='inbox'||previous==='my'?side('my'):returnFeed(),'','返回');
   back.append(icon('left'));header.append(back,el('h2','',({inbox:'消息中心',history:'历史浏览',fav:'我的收藏'})[key]),btn('刷新',()=>side(key),'refresh'));
   top.append(header);
   if(key==='inbox'){
    const bar=el('nav','channels');
    inboxNames.forEach((name,i)=>{
      const b=btn(name,()=>{channel=i;side('inbox')},channel===i?'on':'');if(unread[i])b.append(el('sup','',unread[i]));bar.append(b)
    });top.append(bar)
   }other.append(top)
  }
  const rows=el('div'),b=btn('加载更多',null,'more');rows.id='sideRows';b.id='sideMore';other.append(rows,b);other.scrollTop=0;
  empty(rows,'加载中…')
 }
 const rows=$('#sideRows'),next=$('#sideMore');next.hidden=true;
 try{
  if(key==='my'&&!me){me=await read('me');if(v!==sideVer)return;profileHeader()}
  if(key==='my')return bufferPosts(other,rows,next,()=>v===sideVer,async n=>(await read('mine',n)).items);
  const result=await (key==='inbox'?read('inbox',channel,page):read(key,page));if(v!==sideVer)return;
  if(page===1)rows.replaceChildren();
  if(!result.items.length&&page===1){empty(rows,'暂时没有内容');return}
  const index=rows.childElementCount;
  for(const [i,x] of result.items.entries())rows.append(key==='inbox'?mailboxItem(x,index+i):card(x));
  next.hidden=!result.items.length||(result.total?page>=result.total:result.items.length<(key==='inbox'?20:10));next.onclick=()=>side(key,page+1);
 }catch(e){if(v===sideVer){if(page===1)empty(rows,e.message,()=>side(key));else{toast(e.message);next.hidden=false}}}
}
function returnFeed(){
 postBuffers.delete(other);
 ++sideVer;closeDetail();mode='lake';other.hidden=true;other.replaceChildren();feed.hidden=false;$('#fab').hidden=false;dock()
}
$('#mail').onclick=()=>side('inbox');
function menu(title,actions){
 $('#sheet h2').textContent=title;$('#actions').replaceChildren(...actions);if(!sheet.open)sheet.showModal()
}
function action(label,fn,cls=''){return btn(label,()=>{sheet.close();fn()},cls)}
$('#close').onclick=()=>sheet.close();
sheet.onclick=e=>{if(e.target===sheet&&!deleting)sheet.close()};
let deleting=false;
sheet.oncancel=e=>{if(deleting)e.preventDefault()};
function deleteActions(target,label,isOfficial=false){
 const post=label==='帖子',p=current,v=detailVer;
 if(!target?.look?.owner||!p?.id||p.type==null||!target.id)return [];
 const count=post?p.comments:target.replyCount;
 const preview=Array.from(target.title||target.text||'图片').slice(0,80).join('');
 return [action('删除'+label,()=>{
  if(v!==detailVer||p!==current)return;
  const confirm=btn('确认删除',async()=>{
   if(deleting||v!==detailVer||p!==current)return;
   deleting=true;confirm.textContent='正在删除…';confirm.disabled=cancel.disabled=$('#close').disabled=true;
   try{
    await call('interact',{payload:{kind:post?'deletePost':'deleteFloor',id:target.id,postId:p.id}});
   }catch(e){sheet.close();toast(e.message);return}
   finally{deleting=false;$('#close').disabled=false}
   sheet.close();if(v!==detailVer||p!==current)return;
   for(const [k,d] of drafts)if(d.postId===p.id&&(post||d.id===target.id||d.root===target.id))drafts.delete(k);
   toast(label+'已删除');
   if(query?.talk)removeDiscussionHit(p.id,post?0:target.id);
   if(post){
    forgetVisiblePost(p.id);
    document.querySelectorAll('.item[data-id="'+p.id+'"]').forEach(n=>n.remove());
    closeDetail();
    if(feed.hidden)side(mode);else loadFeed(1);
    return
   }
   if(isOfficial){show(p);return}
   await floors();
   try{const fresh=await read('post',p.id);if(v===detailVer){p.comments=fresh.comments;syncPost(p)}}
   catch{if(v===detailVer)toast('已删除，评论数暂未刷新')}
  },'danger');
  const cancel=action('取消',()=>{});
  const warning=count?'下方还有 '+count+' 条评论或回复，删除可能影响它们的显示。':'';
  menu('删除这条'+label+'？',[el('p','prompt deletion','#MP'+p.id+' · '+preview),
   el('p','deleteWarning',warning+'删除后无法恢复。'),cancel,confirm]);
  cancel.focus()
 },'danger')];
}
let publishing=false;
function showPublishing(on){
 publishing=on;$('#dock').classList.toggle('publishing',on);
 const b=$('#go-ai');
 if(b){b.title=on?'自动发布已开启，点击管理':'Codex 助手';b.setAttribute('aria-label',b.title)}
}
function publishingSwitch(ai){
 const change=async (allow,button)=>{
  button.disabled=true;
  try{
   showPublishing(await call('allowPublishing',{allow}));
   if(sheet.open && button.isConnected)settings(ai);
  }catch(e){toast(e.message)}finally{button.disabled=false}
 };
 const toggle=btn('自动发帖和评论',()=>{
  if(publishing)return change(false,toggle);
  const confirm=btn('本次开启',()=>change(true,confirm),'danger');confirm.id='confirmPublishing';
  menu('允许自动发布？',[
   el('p','prompt',demo?'当前是离线示例，发布只会影响示例数据。':'开启后，Codex 和此 Windows 账号下的其他本地程序都能用你的身份直接发帖、评论和回复，发送前不会再弹窗确认。'),
   el('small','','仅在可信电脑上开启。关闭读取、退出登录或关闭客户端后自动失效。已提交的内容不会撤回。'),
   btn('取消',()=>settings(ai)),confirm
  ])
 },'toggle');
 toggle.id='allowPublishing';toggle.disabled=!sharing;toggle.setAttribute('role','switch');toggle.setAttribute('aria-checked',String(publishing));
 return toggle
}
function settings(ai,warning=''){
 const toggle=btn('Codex 读取',async()=>{
  toggle.disabled=true;
  try{
   const result=await call('share',{allow:!sharing});
   sharing=result.sharing;showPublishing(false);remembered=result.remember;
   if(sheet.open && toggle.isConnected)settings(ai,result.warning)
  }catch(e){sheet.close();toast(e.message)}
  finally{toggle.disabled=false}
 },'toggle');toggle.id='share';toggle.setAttribute('role','switch');toggle.setAttribute('aria-checked',String(sharing));
 const exit=action(demo?'退出示例':'退出登录',logout,'danger');exit.id='exit';
 const items=[toggle,el('small','', '开启后，当前 Windows 账号下的本地程序可读取帖子、评论和校务公告。个人页与消息中心仅在本窗口显示。')];
 items.push(publishingSwitch(ai),el('small',publishing?'danger':'',publishing?
  '本次已开启，本机程序可直接发布。用完请关闭。':sharing?'允许助手发文字帖、评论和楼中楼回复，仅本次登录有效。':'请先开启 Codex 读取。'));
 if(warning)items.push(el('small','danger',warning));
 if(!demo){
  const keep=btn('记住登录状态',async()=>{
   keep.disabled=true;
   try{
    remembered=await call('remember',{enable:!remembered});
    if(sheet.open && keep.isConnected)settings(ai)
   }catch(e){note.textContent=e.message}
   finally{keep.disabled=false}
  },'toggle');
  const note=el('small','',remembered?
   (sharing?'下次自动登录时会开启 Codex 读取。退出登录会清除授权。':'下次自动登录时，Codex 读取保持关闭。'):
   '开启后会同时记住 Codex 读取开关。仅建议在个人电脑上开启。');
  keep.id='keepSession';keep.setAttribute('role','switch');keep.setAttribute('aria-checked',String(remembered));
  items.push(keep,note,action('本地搜索库',libraryMenu))
 }
 if(ai){
  const prompt=current?.type!=null?'请总结微北洋 #MP'+current.id+' 的正文和评论，区分校务回复与同学意见。':'请整理微北洋近期的热门话题，附上帖号和日期。';
  items.push(el('p','prompt',prompt),action('复制提问，前往 Codex 粘贴',()=>copyText(prompt)))
 }
 items.push(action(single?'使用宽屏双栏':'切换为单栏阅读',()=>{single=!single;main.classList.toggle('single',single);if(single)closeDetail()}),exit);menu(ai?'Codex 助手':'设置',items)
}
$('#options').onclick=()=>menu('阅读选项',[
 action('帖内查找   Ctrl+F',openInside),
 action('复制正文和已加载评论',()=>current&&copyText(plain())),
 action('另存为文本',async()=>{try{if(current&&await call('save',{text:plain(),id:current.id}))toast('已保存文本')}catch(e){toast(e.message)}}),
 action('复制帖号',()=>current?.type!=null?copyText('#MP'+current.id):toast('该内容没有帖号')),
 action('Codex 助手',()=>settings(true)),...deleteActions(current,'帖子')
]);
$('#fab').onclick=()=>compose('publish');
$('#quick').onclick=()=>menu('快捷操作',[action('发帖',()=>compose('publish')),action('返回顶部',()=>feed.scrollTo({top:0,behavior:'smooth'})),action('刷新帖子',()=>loadFeed(1)),action('校务公告',()=>openFeed('notices',0)),...demo?[]:[action('本地搜索库',libraryMenu)],action('设置',()=>settings(false))]);
document.addEventListener('keydown',e=>{
 if(main.hidden)return;
 if($('#viewer').open){if(e.key.startsWith('Arrow'))zoom(gallery,photoIndex+(e.key==='ArrowLeft'?-1:1));return}
 if(sheet.open||$('#editor').open||$('#visitor').open)return;
 if(e.ctrlKey&&e.key.toLowerCase()==='f'&&current){e.preventDefault();openInside();return}
 if(e.ctrlKey&&e.key.toLowerCase()==='k'){e.preventDefault();returnFeed();feed.scrollTop=0;$('#keyword').focus();$('#keyword').select();searchHints();return}
 if(e.key==='Escape'&&!$('#insideFind').hidden){e.preventDefault();closeInside();return}
 if(e.key==='Escape'&&!$('#searchHints').hidden){e.preventDefault();hideHints();$('#keyword').blur();return}
 if(e.key==='Escape'&&!$('#filters').hidden){toggleFilters(false);return}
 if(e.key==='Escape'){if(!article.hidden)leaveStory();else if(mode==='home'&&!$('#campusName'))campusHome();else if(feed.hidden)returnFeed()}
});

// Interactive controls only exist inside this local window. No pipe operation maps to interact.
const pendingHits=new Set(),drafts=new Map(),demoImages=new Map(),editor=$('#editor');
let editing=null,fileSerial=0,topicTimer,topicSerial=0;
function syncPost(p){
 for(const bar of document.querySelectorAll('.reactions[data-target="post'+p.id+'"]')){
  Object.assign(bar.model.look,p.look);bar.model.likes=p.likes;bar.model.comments=p.comments;bar.render()
 }
}
async function react(p,comment,key){
 const target=(comment?'floor':'post')+p.id,kind=comment?(key==='like'?'floorLike':'floorDislike'):key;
 if(pendingHits.has(target))return;
 const prop={like:'liked',dislike:'disliked',favorite:'fav'}[key],on=!p.look[prop],session=ver;
 const bars=()=>[...document.querySelectorAll('.reactions[data-target="'+target+'"]')];
 pendingHits.add(target);
 for(const b of bars())b.classList.add('sending');
 try{
  await call('interact',{payload:{kind,id:p.id,on}});if(session!==ver)return;
  const l=p.look;
  if(key==='like'){p.likes=Math.max(0,p.likes+(on?1:-1));if(on)l.disliked=false}
  if(key==='dislike'&&on&&l.liked){l.liked=false;p.likes=Math.max(0,p.likes-1)}
  if(key==='favorite')l.favorites=Math.max(0,l.favorites+(on?1:-1));
  l[prop]=on;
  for(const bar of bars()){
   Object.assign(bar.model.look,l);bar.model.likes=p.likes;bar.render();
   if(key==='favorite'&&!on&&mode==='fav'&&other.contains(bar))bar.closest('.item')?.remove()
  }
  if(key==='favorite'&&!on&&mode==='fav'&&!$('#sideRows .item'))empty($('#sideRows'),'暂无收藏');
  if(key==='favorite')toast(on?'已加入我的收藏':'已取消收藏')
 }catch(e){if(session===ver)toast(e.message)}
 finally{pendingHits.delete(target);for(const b of bars())b.classList.remove('sending')}
}
const counter=new Intl.Segmenter('zh',{granularity:'grapheme'});
const count=s=>[...counter.segment(s)].length;
const errorEdit=msg=>{$('#editError').textContent=msg;if(msg)$('#editError').scrollIntoView({block:'nearest'})};
function editCounts(){
 if(!editing)return;
 for(const [input,out,limit] of [['#postTitle','#titleCount',editing.poll?100:30],['#editText','#textCount',editing.post?1000:200]]){
  const len=count($(input).value);$(out).textContent=len+' / '+limit;$(out).classList.toggle('over',len>limit)
 }
}
function snapshot(){
 const d=editing;if(!d)return;
 d.title=$('#postTitle').value;d.text=$('#editText').value;d.campus=+$('#campus').value;
 if(+$('#department').value)d.department=+$('#department').value;
 d.options=[...document.querySelectorAll('#pollRows input')].map(n=>n.value);d.max=+$('#maxChoices').value||1;
}
function cancelEdit(clear=false){
 const d=editing;if(!d||d.busy||d.loading)return;
 snapshot();
 if(clear||!(d.title||d.text||d.pictures.length||d.options.some(Boolean)))drafts.delete(d.key);
 else{drafts.set(d.key,d);toast('草稿已保留至本次登录结束')}
 editing=null;editor.close();$('#attachments').replaceChildren();$('#postTitle').value=$('#editText').value='';
 $('#target').textContent='';$('#pollRows').replaceChildren();$('#topicRows').replaceChildren();
}
$('#cancelEdit').onclick=()=>cancelEdit();
editor.oncancel=e=>{e.preventDefault();cancelEdit()};
$('#discard').onclick=()=>{
 if($('#discard').textContent==='确认清空'){cancelEdit(true);return}
 $('#discard').textContent='确认清空';setTimeout(()=>$('#discard').textContent='清空草稿',3000)
};
function pollFields(){
 const d=editing,rows=$('#pollRows'),max=$('#maxChoices');rows.replaceChildren();max.replaceChildren();
 d.options.forEach((s,i)=>{
  const row=el('div','pickers'),input=el('input');input.value=s;input.placeholder='选项 '+(i+1);input.maxLength=200;
  row.append(input);
  if(d.options.length>2)row.append(btn('×',()=>{snapshot();d.options.splice(i,1);pollFields()},'','删除选项'));
  rows.append(row);max.add(new Option(i===0?'单选':'最多选 '+(i+1)+' 项',String(i+1)))
 });
 max.value=String(Math.min(d.max,d.options.length));$('#addOption').hidden=d.options.length>=8
}
$('#addOption').onclick=()=>{snapshot();editing.options.push('');pollFields();$('#pollRows .pickers:last-child input').focus()};
async function departmentChoices(){
 const d=editing,select=$('#department');select.replaceChildren(new Option('请选择校务部门','0'));
 try{
  const results=await read('departments');if(d!==editing)return;
  for(const item of results)select.add(new Option(item.name,String(item.id)));
  if(d.department)select.value=String(d.department)
 }catch(e){if(d===editing)errorEdit(e.message+' 切换分区可重新加载。')}
}
function updateBoard(){
 const d=editing,school=d.type===1;
 if(school)d.poll=false;
 $('#variant').disabled=school;$('#variant').value=d.poll?'poll':'publish';
 $('#department').hidden=!school;$('#topic').hidden=school;$('#topics').hidden=true;
 $('#topic').textContent=d.tag?'＃ '+d.tagName+'  ×':'＃ 添加话题';
 $('#pollFields').hidden=!d.poll;$('#textFields').hidden=d.poll;
 $('#postTitle').placeholder=d.poll?'请输入投票标题':'添加标题';
 if(school&&d.post)departmentChoices();
 for(const b of $('#boards').children)b.classList.toggle('on',+b.dataset.type===d.type);
 editCounts();sendNote()
}
function sendNote(){
 const d=editing;
 $('#sendNote').textContent=demo?'离线示例 · 仅在本次会话内可见':d.post?'将发布到「'+tabName(d.type)+'」'+(d.pictures.length&&!d.poll?'，发布时上传配图':''):'公开回复 · 发送后其他用户可见';
 $('#sendEdit').textContent=d.post?'发布':'发送'
}
$('#variant').onchange=()=>{const d=editing;d.poll=$('#variant').value==='poll';updateBoard()};
async function topicSearch(){
 const ticket=++topicSerial,d=editing,t=$('#topicRows');t.textContent='正在读取…';
 try{
  const items=await read('topics',$('#topicQuery').value.trim());
  if(d!==editing||ticket!==topicSerial)return;t.replaceChildren();
  for(const item of items)t.append(btn('# '+item.name,()=>{d.tag=item.id;d.tagName=item.name;updateBoard()}));
  if(!items.length)t.textContent='没有找到匹配的话题'
 }catch(e){if(ticket===topicSerial)t.textContent=e.message}
}
$('#topic').onclick=()=>{
 const d=editing;if(d.tag){d.tag=0;d.tagName='';updateBoard();return}
 const box=$('#topics');box.hidden=!box.hidden;if(!box.hidden){$('#topicQuery').value='';$('#topicQuery').focus();topicSearch()}
};
$('#topicQuery').oninput=()=>{clearTimeout(topicTimer);topicTimer=setTimeout(topicSearch,320)};
function compose(kind,reply=null,root=0){
 if(editor.open)return;
 clearTimeout(timer);$('#toast').textContent='';
 const post=kind==='publish',postId=post?0:current.id,id=post?0:kind==='reply'?reply.id:postId;
 const key=kind+'-'+postId+'-'+id,from=section.cmd==='list'&&section.key?section.key:2;
 const d=editing=drafts.get(key)||{post,kind,id,postId,root,key,title:'',text:'',pictures:[],type:from,department:section.dept?.id||0,campus:0,tag:0,tagName:'',poll:false,options:['',''],max:1};
 $('#editorTitle').textContent=post?'冒泡':kind==='comment'?'发表评论':kind==='officialReply'?'校务追问':'回复评论';
 $('#postFields').hidden=$('#maskText').hidden= !post;$('#target').hidden=post;
 $('#target').textContent=post?'':'#MP'+postId+'  ·  '+(reply?'回复 '+(reply.author||'匿名')+'：'+reply.text:current.title||current.text);
 $('#postTitle').value=d.title;$('#editText').value=d.text;$('#editText').placeholder=post?'请添加正文':reply?'回复 '+(reply.author||'匿名')+'…':'友善回复，真诚沟通';
 $('#filePicker').multiple=post;$('#campus').value=String(d.campus);$('#discard').textContent='清空草稿';
 $('#department').replaceChildren();$('#boards').replaceChildren();editor.classList.toggle('compact',!post);
 const boards=tabs.length?tabs:[2,1,3,10,4,13,6,14,5].map(id=>({id}));
 for(const x of boards){
  const b=btn(tabName(x.id),()=>{if(x.id!==d.type){d.department=0;d.type=x.id;errorEdit('');updateBoard()}});
  b.dataset.type=x.id;$('#boards').append(b)
 }
 pollFields();updateBoard();attachments();errorEdit('');editor.showModal();$('#editBody').scrollTop=0;
 if(post)$('#boards .on')?.scrollIntoView({block:'nearest',inline:'nearest'});
 (post?$('#postTitle'):$('#editText')).focus()
}
$('#editText').oninput=$('#postTitle').oninput=editCounts;
$('#maskText').onclick=()=>{
 const t=$('#editText'),i=t.selectionStart,j=t.selectionEnd;
 if(i===j){errorEdit('请先选中需要打码的文字。');t.focus();return}
 const part=t.value.slice(i,j);
 if(part.includes('<mask>')||part.includes('</mask>')){errorEdit('请检查打码标记，避免嵌套。');return}
 t.setRangeText('<mask>'+part+'</mask>',i,j,'end');t.focus();editCounts();errorEdit('')
};
function attachments(){
 const d=editing,box=$('#attachments');box.replaceChildren();
 for(const [i,file] of d.pictures.entries()){
  const frame=el('div','attachment'),view=btn('',()=>zoom(d.pictures.map(x=>x.src),i),'preview','查看图片');
  view.append(pic(file.src));frame.append(view,btn('×',()=>{d.pictures.splice(i,1);attachments()},'remove','移除图片'));
  if(d.post)frame.append(btn(file.masked?'取消遮罩':'罩住图片',()=>{file.masked=!file.masked;attachments()},'shade'));
  frame.classList.toggle('masked',file.masked);box.append(frame)
 }
 const b=$('#attach'),limit=d.post?3:1;b.disabled=d.pictures.length>=limit;
 b.replaceChildren(pic('image'),document.createTextNode('图片 '+d.pictures.length+'/'+limit));sendNote()
}
$('#attach').onclick=()=>$('#filePicker').click();
async function jpeg(file){
 if(!['image/jpeg','image/png','image/webp'].includes(file.type))throw new Error('请选择 JPG、PNG 或 WebP 图片。');
 const src=await createImageBitmap(file);
 try{
  const canvas=el('canvas'),ctx=canvas.getContext('2d');let scale=Math.min(1,4096/Math.max(src.width,src.height));
  for(let pass=0;pass<6;pass++){
   canvas.width=Math.max(1,Math.round(src.width*scale));canvas.height=Math.max(1,Math.round(src.height*scale));
   ctx.fillStyle='white';ctx.fillRect(0,0,canvas.width,canvas.height);ctx.drawImage(src,0,0,canvas.width,canvas.height);
   const value=canvas.toDataURL('image/jpeg',pass===0?.92:.84);
   if(value.startsWith('data:image/jpeg;base64,')&&value.length<2000*1024*4/3)return value;
   scale*=.78
  }
  throw new Error('图片过大，请压缩至 2 MB 以内。')
 }finally{src.close()}
}
function lockEditor(locked){
 $('#editBody').inert=locked;$('#cancelEdit').disabled=$('#sendEdit').disabled=locked
}
async function attachFiles(files){
 const d=editing;if(!d||d.busy||d.loading||d.poll||!files.length)return;
 if(d.pictures.length+files.length>(d.post?3:1)){errorEdit(d.post?'帖子最多可选 3 张图。':'评论或回复限 1 张图。');return}
 d.loading=true;lockEditor(true);errorEdit('');
 try{
  for(const file of files)d.pictures.push({key:++fileSerial,src:await jpeg(file),masked:false})
 }catch(e){errorEdit(e.message||'图片解析失败。')}
 finally{d.loading=false;lockEditor(false);attachments()}
}
$('#filePicker').onchange=e=>{const files=[...e.target.files];e.target.value='';attachFiles(files)};
editor.onpaste=e=>{if(e.clipboardData.files.length){e.preventDefault();attachFiles([...e.clipboardData.files])}};
editor.ondragover=e=>e.preventDefault();editor.ondrop=e=>{e.preventDefault();attachFiles([...e.dataTransfer.files])};
function prepare(d){
 snapshot();
 const title=d.title.trim(),text=d.text.trim(),choices=d.options.map(s=>s.trim());
 if(d.post&&(!title||count(title)>(d.poll?100:30)))throw new Error('请输入标题并检查标题字数。');
 if(d.post&&d.type===1&&!(+$('#department').value))throw new Error('请选择校务部门。');
 if(d.poll){
  if(choices.some(s=>!s||count(s)>50)||new Set(choices).size!==choices.length)throw new Error('选项须填写完整、互不重复，每项最多 50 字。')
 }else if((!text&&(d.post||!d.pictures.length))||count(text)>(d.post?1000:200))throw new Error('请填写内容并检查字数。');
 return {kind:d.poll?'poll':d.kind,id:d.id,postId:d.postId,type:d.type,campus:d.campus,department:d.type===1?d.department:0,
   tag:d.type===1?0:d.tag,tagName:d.tagName,title,text:d.poll?'':text,pictures:d.poll?[]:d.pictures,options:choices,max:d.max}
}
$('#sendEdit').onclick=async()=>{
 const d=editing;if(!d||d.busy||d.loading)return;
 let payload,result;
 try{payload=prepare(d)}catch(e){errorEdit(e.message);return}
 d.busy=true;lockEditor(true);errorEdit('');$('#sendEdit').textContent='发送中';
 try{result=await call('interact',{payload})}
 catch(e){errorEdit(e.message);return}
 finally{d.busy=false;lockEditor(false);sendNote()}
 if(demo)for(const f of payload.pictures)demoImages.set('demo-'+f.key,f.src);
 cancelEdit(true);
 if(d.post){
  sort=0;openFeed('list',d.type);
  if(result.postId>0)show({id:result.postId});
  toast(demo?'已在离线示例发布':'已提交，显示时间以论坛审核为准');return
 }
 toast(demo?'已在离线示例发送':'发送成功');
 if(current?.id!==d.postId)return;
 if(d.kind==='officialReply'){show(current);return}
 current.comments++;syncPost(current);
 if(d.kind==='comment'){
  order=0;owner=0;await floors();$('#floors')?.scrollIntoView({block:'nearest'});return
 }
 const v=detailVer,c=comments.find(x=>x.id===d.root);
 if(!c)return;
 try{
  const cv=commentVer,refreshed=await read('replies',d.root,1);
  if(v!==detailVer||cv!==commentVer)return;
  c.replies=refreshed.items;c.replyCount=Math.max(c.replyCount+1,c.replies.length);
  const row=detail.querySelector('[data-floor="'+d.root+'"]');
  if(row){const replacement=commentRow(c,v);row.replaceWith(replacement);replacement.scrollIntoView({block:'nearest'})}
 }catch{toast('回复已发送，请刷新查看。')}
};

$('#resuming img').src=art.ic_launcher;
login(false,true);
