// SPDX-License-Identifier: GPL-3.0
const lessonStarts=['08:30','09:20','10:25','11:15','13:30','14:20','15:25','16:15','18:30','19:20','20:10','21:00'];
const lessonEnds=['09:15','10:05','11:10','12:00','14:15','15:05','16:10','17:00','19:15','20:05','20:55','21:45'];
function campusLink(key){
 call('campusLink',{key}).catch(e=>toast(e.message))
}
function campusPage(cls){
 postBuffers.delete(other);pauseDiscussion(query?.talk);hideHints();closeDetail();++sideVer;
 mode='home';feed.hidden=true;other.hidden=false;$('#fab').hidden=true;dock();
 const page=el('section','campus '+cls);other.replaceChildren(page);other.scrollTop=0;return page
}
function campusHeader(title){
 const head=el('div','campusHeader'),back=btn('',campusHome,'campusBack','返回校园首页');
 back.append(icon('left'));head.append(back,el('strong','',title));return head
}
function campusHome(){
 const page=campusPage('campusHome'),hero=el('div','campusHero'),hello=el('h1','','HELLO, '),name=el('span','',me?.author||'北洋人');
 name.id='campusName';hello.append(name);
 const top=el('div','campusHeader');
 top.append(hello,btn('全站帖子  ›',()=>openFeed('list',0),'allPosts'));
 const card=btn('',()=>weeklySchedule(),'coursePreview','打开课程表'),text=el('div');
 text.append(el('small','','Schedule    ·    '+dayKey(new Date())),el('strong','','我的课表   ›'));
 card.append(text,pic('circle'));hero.append(top,card);
 call('campusCourses').then(local=>{
  function preview(){
  const rows=[...local||[],...schoolData.schedule?.items||[]];
  if(!card.isConnected)return;
  const now=new Date(),today=dayKey(now),clock=now.toTimeString().slice(0,5);
  const next=(rows||[]).filter(c=>c.date===today&&lessonEnds[c.end-1]>=clock).sort((a,b)=>a.start-b.start)[0];
  if(next)text.replaceChildren(el('small','',courseHours(next)+'    '+next.room),el('strong','',next.name));
  else if(rows?.length)text.replaceChildren(el('small','','Schedule    ·    今日暂无后续课程'),el('strong','','查看本周课表   ›'))
  else text.replaceChildren(el('small','','Schedule    ·    '+today),el('strong','','我的课表   ›'));
  }
  card.refreshSchool=preview;preview()
 }).catch(e=>{if(card.isConnected)toast(e.message)});
 hero.append(schoolBar());
 const content=el('div','campusPaper'),tools=el('div','campusTools');
 page.append(hero,content);content.append(tools);
 for(const [key,img,en,cn] of [
  ['course','kpw','Course Review','课评网'],['news','news','News','新闻网'],
  ['maps','mapIcon','Map · Calendar','地图·校历'],['wiki','wiki','Wiki','北洋维基'],
  ['grades','gpa','GPA','成绩'],['exams','daily','Exam Detail','考试安排'],
  ['library','building','Library','图书馆'],['eams','sample2','EAMS','教务系统']
 ]){
  const inline=['grades','exams'].includes(key);
  const button=btn('',key==='maps'?campusMaps:key==='grades'?gradePage:inline?()=>{
   tabs.querySelector('[data-panel='+key+']').click();tabs.scrollIntoView({block:'start'})
  }:()=>campusLink(key),'campusTool',cn+(inline||key==='maps'?'':' · 默认浏览器打开'));
  button.dataset.service=key;
  const label=el('span'),artBox=el('i');artBox.append(pic(img));label.append(el('b','',en),el('span','',cn));
  button.append(artBox,label);tools.append(button)
 }
 const tabs=el('nav','campusTabs'),panel=el('div','campusPanel');
 content.append(tabs,panel);
 for(const [key,title] of [['study','Study Room'],['grades','GPA Curves'],['exams','Exam Detail']]){
  const tab=btn(title,()=>{
   for(const b of tabs.children)b.classList.toggle('on',b===tab);
   const body=el('div');panel.replaceChildren(body);
   if(key==='study')return studyRooms(body);
   body.className='academic';
   body.refreshSchool=()=>academicPanel(body,key);body.refreshSchool()
  });
  tab.dataset.panel=key;tabs.append(tab)
 }
 tabs.firstChild.click()
}
function campusMaps(){
 const page=campusPage('campusMaps'),head=campusHeader('地图 · 校历'),choices=el('div','mapChoices'),frame=el('div','mapFrame');
 const image=el('img');frame.append(image);page.append(head,choices,frame);
 for(const [file,label] of [['byy.png','北洋园'],['wjl.png','卫津路'],['first.jpg','26–27 第一学期'],['second.jpg','26–27 第二学期']]){
  const button=btn(label,()=>{
   for(const b of choices.children)b.classList.toggle('on',b===button);
   frame.classList.remove('large');frame.scrollTo(0,0);image.alt=label;
   image.src='https://local.wpy.invalid/campus/'+file
  });choices.append(button)
 }
 image.title='点击放大或还原';
 image.onclick=e=>{
  const x=e.offsetX/image.clientWidth,y=e.offsetY/image.clientHeight;
  if(frame.classList.toggle('large'))frame.scrollTo(x*image.clientWidth-frame.clientWidth/2,y*image.clientHeight-frame.clientHeight/2)
 };
 choices.firstChild.click()
}
async function studyRooms(body){
 const controls=el('div','roomControls'),campus=el('select'),date=el('input'),period=el('select'),list=el('div','roomGrid');
 const now=new Date();date.type='date';date.value=dayKey(now);
 campus.title='校区';date.title='自习日期';period.title='节次';
 lessonStarts.forEach((t,i)=>period.add(new Option('第 '+(i+1)+' 节 · '+t,i+1)));
 period.selectedIndex=Math.max(0,lessonEnds.findIndex(t=>t>=now.toTimeString().slice(0,5)));
 controls.append(campus,date,period);body.append(controls,list);
 let serial=0;
 function retry(e,fn){empty(list,e.message,fn)}
 async function buildings(){
  const id=++serial;empty(list,'正在查教学楼…');
  try{
   const rows=await call('studyRooms',{campus:+campus.value});
   if(!list.isConnected||serial!==id)return;
   list.replaceChildren();list.className='roomGrid';
   for(const b of rows){
    const button=btn('',()=>rooms(b),'roomBuilding');button.append(pic('room'),el('span','',b.name));list.append(button)
   }
   if(!rows.length)empty(list,'这个校区暂时没有教学楼数据',buildings)
  }catch(e){if(id===serial)retry(e,buildings)}
 }
 async function rooms(b){
  const id=++serial;
  if(!date.value){date.reportValidity();return}
  list.className='rooms';empty(list,'正在查空教室…');
  date.onchange=period.onchange=()=>rooms(b);
  try{
   const rows=await call('studyRooms',{building:b.id,period:+period.value,date:date.value});
   if(!list.isConnected||serial!==id)return;
   const back=btn('‹  返回教学楼',()=>{date.onchange=period.onchange=null;buildings()},'link');
   const grid=el('div','roomGrid');
   list.replaceChildren(back,el('b','',b.name+' · '+rows.filter(x=>x.free===true).length+' 间空闲'),grid);
   for(const r of rows.slice().sort((a,b)=>Number(b.free)-Number(a.free))){
    const cell=el('div',r.free===true?'roomFree':'roomUsed',r.name);
    cell.append(el('small','',r.free===true?'空闲':r.free===false?'占用':'未知'));grid.append(cell)
   }
   if(!rows.length)empty(grid,'该时段没有教室数据')
  }catch(e){if(id===serial){retry(e,()=>rooms(b));list.prepend(btn('‹  返回教学楼',()=>campus.onchange(),'link'))}}
 }
 date.required=true;
 campus.onchange=()=>{date.onchange=period.onchange=null;buildings()};
 try{
  const rows=await call('studyRooms');
  if(!body.isConnected)return;
  for(const c of rows)campus.add(new Option(c.name,c.id));
  if(rows.length)buildings();else empty(list,'暂无校区数据')
 }catch(e){retry(e,()=>{body.replaceChildren();studyRooms(body)})}
}
function dayShift(date,n){
 const d=new Date(date);d.setDate(d.getDate()+n);return d
}
function monday(date){return dayShift(date,-((date.getDay()+6)%7))}
function courseHours(c){return lessonStarts[c.start-1]+'–'+lessonEnds[c.end-1]}
function termWeek(date){
 const stamp=Date.parse(dayKey(date));
 const first=schoolData.schedule?.monday;
 if(first){
  const w=Math.floor((stamp-Date.parse(first))/604800000)+1;
  if(w>=1&&w<=24)return 'WEEK '+w
 }
 for(const [start,weeks] of [['2026-08-31',21],['2027-02-22',18]]){
  const w=Math.floor((stamp-Date.parse(start))/604800000)+1;
  if(w>=1&&w<=weeks)return 'WEEK '+w
 }
 return dayKey(date)
}
async function weeklySchedule(){
 const page=campusPage('campusSchedule'),head=academicHead(),jump=btn('教务网课表  ↗',()=>campusLink('schedule'),'webTable');
 head.append(artButton('list','管理个人课程',personal),artButton('screenshot','保存本周课表图片',()=>saveWeekImage(week,[...schoolData.schedule?.items||[],...rows])));
 page.append(head);
 let rows=[],week=monday(new Date());
 try{rows=await call('campusCourses')||[]}
 catch(e){page.append(el('p','campusNote',e.message));return}
 if(!page.isConnected)return;
 const bar=el('div','weekTools'),label=el('strong'),calendar=el('div','weekGrid'),scroller=el('div','weekScroller');
 const move=days=>{week=days?dayShift(week,days):monday(new Date());draw()};
 const add=btn('＋ 添加课程',()=>edit(null,dayKey(dayShift(week,(new Date().getDay()+6)%7)),1),'courseAdd');
 bar.append(el('strong','scheduleName','Schedule'),btn('‹',()=>move(-7),'','上一周'),label,btn('›',()=>move(7),'','下一周'),btn('本周',()=>move(0)),add);
 scroller.append(calendar);
 const hours=el('div','weekHours'),foot=el('div','weekFoot'),sync=schoolBar(),note=el('p','campusNote');
 foot.append(sync,jump);page.append(bar,note,scroller,hours,foot);
 calendar.refreshSchool=draw;
 function personal(){
  menu('个人课程',[
   action('＋ 添加课程',add.onclick,'link'),
   ...[...rows].sort((a,b)=>a.date.localeCompare(b.date)||a.start-b.start).map(c=>action(c.date+'  '+courseHours(c)+'  '+c.name,()=>edit(c),'personalCourse'))
  ])
 }
 function draw(){
  const remote=schoolData.schedule?.items||[];
  const lessons=[...remote,...rows];
  label.textContent=termWeek(week);calendar.replaceChildren();
  const days=Array.from({length:7},(_,i)=>dayShift(week,i)),today=dayKey(new Date());
  note.hidden=lessons.some(c=>c.date>=dayKey(days[0])&&c.date<=dayKey(days[6]));
  note.textContent=schoolPending?'正在同步课表…':schoolBound?'本周没有已排课程，可点击空格添加。':'点右上角刷新图标绑定教务，也可以点空格添加个人课程。';
  calendar.classList.toggle('vacant',!note.hidden);
  for(const [i,d] of days.entries()){
   const date=el('b',dayKey(d)===today?'today':'',(d.getMonth()+1)+'/'+d.getDate());
   date.title='周'+'一二三四五六日'[i];calendar.append(date)
  }
  for(let start=1;start<=11;start+=2){
   if(start===5||start===9)calendar.append(el('span','break',start===5?'LUNCH BREAK':'DINNER BREAK'));
   for(const d of days){
    const date=dayKey(d),slot=el('div','weekSlot');
    const matches=lessons.filter(c=>c.date===date&&c.start<=start+1&&c.end>=start);
    for(const c of matches){
     const cell=remote.includes(c)?btn('',()=>menu(c.name,[
      el('div','prompt',[c.date,courseHours(c),c.teacher,c.room].filter(Boolean).join(' · ')),
      action('教务网课表 ↗',()=>campusLink('schedule'))
     ]),'lesson fromSchool','教务课程'):btn('',()=>edit(c),'lesson');
     cell.title=[cell.title||'个人课程',courseHours(c),c.name,c.teacher,c.room].filter(Boolean).join(' · ');
     cell.append(el('b','',c.name),el('span','',c.teacher),el('strong','',c.room));slot.append(cell)
    }
    if(!matches.length)slot.append(btn('＋',()=>edit(null,date,start),'emptySlot',date+' 第 '+start+' 节'));
    calendar.append(slot)
   }
  }
  const clock=new Date().toTimeString().slice(0,5);
  let done=0,total=0;
  for(const c of remote)for(let i=c.start;i<=c.end;i++){
   total++;if(c.date<today||c.date===today&&lessonEnds[i-1]<=clock)done++
  }
  hours.replaceChildren();hours.hidden=!total;
  if(total){
   const track=el('div'),fill=el('i');fill.style.width=100*done/total+'%';track.append(fill);
   hours.append(el('b','','Total Class Hours: '+total),el('span','',done+' / '+total),track);
   hours.title='本学期已结束的教务课时 / 教务总课时'
  }
 }
 function edit(old,date,start){
  const form=el('form','lessonForm'),c=old||{date,start,end:start+1};
  function field(title,key,type='text',required=false){
   const line=el('label','',title),input=el(type==='select'?'select':'input');
   if(type==='select')lessonStarts.forEach((t,i)=>input.add(new Option('第 '+(i+1)+' 节',i+1)));
   else input.type=type;
   input.name=key;input.required=required;input.maxLength=80;input.value=c[key]||'';
   line.append(input);form.append(line);return input
  }
  const name=field('课程名称','name','text',true),room=field('教室','room'),teacher=field('教师','teacher');
  const when=field('日期','date','date',true),a=field('开始','start','select'),b=field('结束','end','select');
  let weeks;
  if(!old){weeks=field('连续周数','weeks','number',true);weeks.min=1;weeks.max=24;weeks.value=1}
  const save=btn('保存',null,'primary'),note=el('small');save.type='submit';form.append(note,save);
  let pending=false;
  async function commit(next){
   if(pending)return;
   pending=true;save.disabled=true;
   try{
    await call('campusCourses',{courses:next});
    if(!page.isConnected)return;
    rows=next;if(form.isConnected)sheet.close();draw()
   }catch(e){note.textContent=e.message}
   finally{pending=false;save.disabled=false}
  }
  form.onsubmit=e=>{
   e.preventDefault();
   if(!name.value.trim()||+a.value>+b.value){note.textContent='请检查课程名称和节次';return}
   const next=rows.filter(x=>x!==old),first=new Date(when.value+'T12:00:00');
   for(let i=0;i<Number(weeks?.value||1);i++){
    next.push({name:name.value.trim(),room:room.value.trim(),teacher:teacher.value.trim(),date:dayKey(dayShift(first,i*7)),start:+a.value,end:+b.value})
   }
   week=monday(first);commit(next)
  };
  if(old){
   const remove=btn('删除本次课程',()=>{remove.textContent='确认删除本次课程';remove.onclick=()=>commit(rows.filter(x=>x!==old))},'danger');form.append(remove)
  }
  menu(old?'编辑本次课程':'添加课程',[form]);name.focus()
 }
 draw()
}

// School results are never sent through the forum bridge.
let schoolData={},schoolBound=false,schoolPending=false,schoolWarning='',schoolTimer,schoolRemember=true;
function stopAcademics(){
 clearInterval(schoolTimer);schoolData={};schoolBound=false;schoolPending=false;schoolWarning='';schoolRemember=true
}
async function startAcademics(){
 stopAcademics();if(demo)return;
 const session=ver;
 await updateSchool('status');
 if(session!==ver)return;
 if(schoolBound&&schoolRemember)updateSchool('auto');
 schoolTimer=setInterval(()=>{if(schoolBound&&schoolRemember&&!schoolPending)updateSchool('auto')},4*60*60*1000)
}
async function updateSchool(action){
 if(schoolPending)return;
 const session=ver;
 schoolPending=true;schoolWarning='';redrawSchool();
 try{
  const r=await call('school',{action});
  if(session!==ver)return;
  schoolData=r.data||{};schoolBound=!!r.enabled;schoolRemember=r.remember!==false;
  if(action==='forgetLogin')toast('已清除教务登录，保留课表和成绩');
  if(action==='rememberLogin')toast('已开启，下一次同步成功后记住登录');
  const labels={schedule:'课表',grades:'成绩',exams:'考表'};
  schoolWarning=Object.entries(r.errors||{}).map(([k,v])=>labels[k]+' · '+v).join(' ');
  if(r.login)schoolWarning='教务登录已过期，请重新认证。';
  if(action==='connect'||action==='clear')toast(schoolWarning||(action==='clear'?'已解除教务绑定':'教务数据已同步'))
 }catch(e){if(session===ver)schoolWarning=e.message}
 finally{if(session===ver){schoolPending=false;redrawSchool()}}
}
function redrawSchool(){
 for(const n of document.querySelectorAll('.schoolBar,.coursePreview,.weekGrid,.academic,.gpaView,.academicHead'))n.refreshSchool?.()
}
function schoolSettings(){
 if(demo)return toast('请先登录微北洋账号再连接教务系统。');
 const items=[el('div','prompt','记住登录后，每次启动和运行期间每 4 小时自动同步。客户端会在本机加密保存会话，先尝试学校单点登录。需要验证码时请本人完成。不会保存教务密码或共享给 Codex 论坛读取。'),
  action(schoolBound?'立即同步 / 重新认证':'登录教务系统并开启同步',()=>updateSchool('connect'),'link')];
 if(schoolBound){
  const toggle=btn('记住教务登录',()=>{
   if(!schoolRemember){sheet.close();updateSchool('rememberLogin').then(()=>{if(schoolRemember&&schoolBound)updateSchool('connect')});return}
   menu('关闭记住教务登录？',[
    el('div','prompt','本机将清除教务登录状态并停止自动同步。已同步的课表、成绩和考试安排都会保留。'),
    action('关闭并清除登录状态',()=>updateSchool('forgetLogin'),'danger'),action('取消',schoolSettings)
   ])
  },'toggle schoolRemember');
  toggle.setAttribute('role','switch');toggle.setAttribute('aria-checked',String(schoolRemember));items.push(toggle)
 }
 if(schoolBound)items.push(action('解除绑定并清除教务缓存',()=>menu('解除教务绑定？',[
  el('div','prompt','本机会清除同步的课表、成绩、考试安排和教务浏览器登录信息。手动课程不受影响。'),
  action('确认解除绑定',()=>updateSchool('clear'),'danger'),action('取消',()=>{})
 ]),'danger'));
 menu('教务自动同步',items)
}
function schoolBar(){
 const node=el('div','schoolBar');
 node.refreshSchool=()=>{
  const last=schoolData.scheduleTime;
  const label=schoolPending?'正在连接教务系统…':schoolWarning||(schoolBound?(!schoolRemember?'记住登录已关闭 · 仅手动同步':last?'课表更新于 '+last:'教务自动同步已开启'):'连接教务系统，自动获取课表、成绩和考试安排');
  const button=btn(schoolBound?'同步管理':'绑定教务',schoolSettings,'schoolManage');
  button.disabled=schoolPending;
  node.replaceChildren(el('span','',label),button);
  if(schoolBound&&!schoolPending)node.append(btn('刷新',()=>updateSchool('connect'),'schoolRefresh'))
 };
 node.refreshSchool();return node
}
function academicPanel(body,key){
 const grades=key==='grades',data=schoolData[key],stamp=schoolData[key+'Time'];
 const head=el('div','academicsTop');
 head.append(el('strong','',grades?'成绩与绩点':'考试安排'),
  btn('教务网 ↗',()=>campusLink(key),'link schoolSource'),
  btn(schoolBound?'立即同步':'绑定教务',schoolBound?()=>updateSchool('connect'):schoolSettings,'link'));
 head.lastChild.disabled=schoolPending;body.replaceChildren(head);
 const note=schoolPending?'正在同步…':schoolWarning;
 if(note)body.append(el('p','',note));
 if(stamp)body.append(el('p','','上次更新于 '+stamp));
 if(!data){body.append(el('p','',schoolBound?'暂无成功同步的数据':'首次绑定后可直接在这里查看。'));return}
 if(!grades){
  const list=el('div','examList');body.append(list);
  if(!data.length)list.append(el('p','','教务系统暂无考试安排'));
  for(const c of [...data].sort((a,b)=>a.date.localeCompare(b.date)||a.time.localeCompare(b.time))){
   const item=el('div','examCard');
   item.append(el('small','',[c.type,c.state,c.note].filter(Boolean).join(' · ')),el('b','',c.name),
    el('strong','',[c.date||'时间未安排',c.time].filter(Boolean).join('  ')),el('span','',[c.room||'地点待定',c.seat?'座位 '+c.seat:''].filter(Boolean).join(' · ')));
   list.append(item)
  }
  return
 }
 const totals=el('div','gradeTotals');
 for(const [n,v] of [['总绩点',data.gpa],['总加权',data.weighted],['总学分',data.credit]]){
  const box=el('div');box.append(el('strong','',v),el('span','',n));totals.append(box)
 }
 body.append(totals);


 body.append(btn('查看学期曲线与各科成绩  ›',()=>gradePage(),'primary'));
 const terms=reportTerms(data.items);
 if(terms.length)body.append(trendGraph(terms,'gpa',terms.length-1,i=>gradePage(terms[i].name)))
}

function academicHead(){
 const head=campusHeader('HELLO, '+(me?.author||'北洋人'));
 head.classList.add('academicHead');
 head.querySelector('strong').className='academicHello';
 const refresh=artButton('refresh','同步教务数据',()=>schoolBound?updateSchool('connect'):schoolSettings());
 head.append(refresh);
 head.refreshSchool=()=>{
  refresh.disabled=schoolPending;refresh.classList.toggle('updating',schoolPending);
  refresh.title=schoolBound?'立即同步':'绑定教务'
 };
 head.refreshSchool();return head
}
function artButton(file,label,fn){
 const b=btn('',fn,'academicIcon',label);b.setAttribute('aria-label',label);
 if(file==='screenshot'){
  const svg=chartNode('svg',{viewBox:'0 0 24 24'});
  svg.append(chartNode('path',{fill:'white',opacity:.76,'fill-rule':'evenodd',d:'M3 6h4l2-3h6l2 3h4q2 0 2 2v11q0 2-2 2H3q-2 0-2-2V8q0-2 2-2M7 13a5 5 0 1 0 10 0 5 5 0 1 0-10 0m2 0a3 3 0 1 1 6 0 3 3 0 1 1-6 0'}));
  b.append(svg)
 }else b.append(pic('school'+file));
 return b
}
function reportTerms(items){
 const map=new Map();
 for(const c of items){
  if(!map.has(c.term))map.set(c.term,[]);
  map.get(c.term).push(c)
 }
 return [...map.keys()].sort().map(name=>{
  const courses=map.get(name);
  const valid=courses.filter(c=>!c.repeat&&+c.score>0&&+c.credit>0);
  const credit=valid.reduce((total,c)=>total+Number(c.credit),0);
  const mean=k=>credit&&valid.every(c=>c[k]!==''&&Number.isFinite(+c[k]))?
   +(valid.reduce((s,c)=>s+c[k]*c.credit,0)/credit).toFixed(2):null;
  return {name,courses,credit:credit.toFixed(1),weighted:mean('score'),gpa:mean('gpa')}
 })
}
function chartNode(tag,attributes){
 const n=document.createElementNS('http://www.w3.org/2000/svg',tag);
 for(const [k,v] of Object.entries(attributes))n.setAttribute(k,v);
 return n
}
function gradeInfo(c){
 menu(c.name,[el('p','prompt',[c.type,c.term,c.credit+' 学分','成绩 '+(c.score||'—'),'绩点 '+(c.gpa||'—'),c.repeat?'重修':''].filter(Boolean).join('  ·  '))])
}
function radarChart(courses){
 const list=courses.filter(c=>+c.score>0&&!c.repeat),n=list.length;
 if(n<3)return el('div','fewGrades','本学期有数字成绩的课程不足三门，暂不显示雷达图。');
 const svg=chartNode('svg',{viewBox:'-245 -237 490 474',class:'scoreRadar','aria-label':'课程雷达图，白线表示分数，扇形表示学分'});
 const spokes=chartNode('g',{stroke:'#899fb4','stroke-opacity':.45,'stroke-width':1.8}),labels=chartNode('g',{fill:'white'});
 const points=[],slice=2*Math.PI/n,max=Math.max(...list.map(c=>+c.credit||0),1);
 const xy=(angle,r)=>[Math.cos(angle)*r,Math.sin(angle)*r];
 for(const [i,c] of list.entries()){
  const a=i*slice,r=215*(+c.credit||0)/max;
  if(r)svg.append(chartNode('path',{d:'M0 0 L'+xy(a-slice/2,r)+' A'+r+' '+r+' 0 0 1 '+xy(a+slice/2,r)+' Z',fill:'#d4c79e',opacity:.145}));
  const [x,y]=xy(a,145);
  spokes.append(chartNode('line',{x1:0,y1:0,x2:x,y2:y}));
  points.push(xy(a,145*Math.min(c.score/100,1)**4));
  const [tx,ty]=xy(a,183);
  const label=chartNode('g',{transform:'translate('+tx+' '+ty+')',class:'radarName',role:'button',tabindex:0});
  const title=chartNode('title',{});title.textContent=c.name+' · '+c.score+' 分 · '+c.credit+' 学分';label.append(title);
  label.setAttribute('aria-label',title.textContent);label.onclick=()=>gradeInfo(c);
  label.onkeydown=e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();label.onclick()}};
  let chars=Array.from(c.name);const width=n>17?3:4,limit=width*(n>19?2:3);
  if(chars.length>limit)chars=chars.slice(0,limit-1).concat('…');
  const lines=Math.ceil(chars.length/width),per=Math.ceil(chars.length/lines);
  const font=n>17?11:14;
  for(let j=0;j<lines;j++){
   const line=chartNode('text',{'text-anchor':'middle','font-size':font,x:0,y:(j-(lines-1)/2)*(font+3)+font*.34});
   line.textContent=chars.slice(j*per,j*per+per).join('');label.append(line)
  }
  labels.append(label)
 }
 svg.append(spokes,chartNode('polygon',{points:points.join(' '),fill:'#ffffff24',stroke:'#fff','stroke-width':4,'stroke-linejoin':'round'}),labels);
 return svg
}
function trendGraph(terms,key,selected,pick){
 const scroll=el('div','trendScroll'),wrap=el('div','trendPlot');
 const w=Math.max(terms.length*112,400);
 wrap.style.minWidth=terms.length*100+'px';
 const svg=chartNode('svg',{viewBox:'0 0 '+w+' 126',preserveAspectRatio:'none'});
 const values=terms.map(t=>t[key]==null?null:Number(t[key])),numbers=values.filter(Number.isFinite);
 const min=Math.min(...numbers),max=Math.max(...numbers);
 let path='',last;
 for(const [i,v] of values.entries()){
  const x=w*(i+1)/(terms.length+1),y=v==null||max===min?78:104-58*(v-min)/(max-min);
  if(v!=null){
   if(!last)path+='M'+(i===0?0:x-12)+' '+y+'H'+x;
   else{const mid=(x+last.x)/2;path+='C'+mid+' '+last.y+' '+mid+' '+y+' '+x+' '+y}
   if(i===values.length-1)path+='H'+w;
   last={x,y}
  }else last=null;
  const term=terms[i].name,b=btn('',()=>pick(i),'trendPoint'+(i===selected?' chosen':''),term+' · '+(v??'—'));
  b.setAttribute('aria-pressed',i===selected);b.setAttribute('aria-label',b.title);
  b.style.left=100*x/w+'%';b.style.top=y+'px';
  b.append(el('b','',terms[i][key]??'—'),el('i'),el('span','',term.replace(/^(\d{4})-\d{4}\s*(\d)$/,'$1 · $2')));
  b.lastChild.style.top=(123-y)+'px';wrap.append(b)
 }
 svg.append(chartNode('path',{d:path,fill:'none',stroke:'white','stroke-width':5,'vector-effect':'non-scaling-stroke'}));
 wrap.prepend(svg);scroll.append(wrap);
 requestAnimationFrame(()=>{if(scroll.isConnected)scroll.scrollLeft=wrap.clientWidth*(selected+1)/(terms.length+1)-scroll.clientWidth/2});
 return scroll
}
function gradePage(termName){
 const page=campusPage('gpaView'),head=academicHead(),main=el('div','gradeBody'),term=el('select','termSelect');
 let key='gpa',order=0;
 term.title='切换学期';term.onchange=()=>{termName=term.value;draw()};
 head.insertBefore(term,head.lastChild);page.append(head,main);
 function draw(){
  const data=schoolData.grades,terms=reportTerms(data?.items||[]);
  main.replaceChildren();term.hidden=!terms.length;
  const source=btn('教务网 ↗',()=>campusLink('grades'),'gradeSource');
  if(!terms.length){
   const box=el('div','gradeEmpty');
   box.append(pic('gpa'),el('h2','','GPA Curves'),el('p','',schoolPending?'正在同步…':schoolWarning||(schoolBound?'暂无成绩':'绑定教务后查看各学期成绩、课程雷达图和绩点曲线。')),schoolBar(),source);
   main.append(box);return
  }
  const index=terms.some(t=>t.name===termName)?terms.findIndex(t=>t.name===termName):terms.length-1;
  const now=terms[index];termName=now.name;
  term.replaceChildren(...terms.map(t=>new Option(t.name,t.name)));term.value=termName;
  const chart=el('div','gradeChart'),side=el('div','gradeSide'),stats=el('div','gpaStats'),list=el('div','gradeTable');
  const courses=[...now.courses].sort((a,b)=>order===0?(a.name>b.name?-1:a.name<b.name?1:0):order===1?(+b.score||0)-(+a.score||0):+b.credit- +a.credit);
  const radar=radarChart(courses);
  for(const [k,label] of [['weighted','Weighted'],['gpa','GPA'],['credit','Credits']]){
   const b=btn('',()=>{key=k;draw()},key===k?'selected':'','切换趋势指标');
   b.append(el('span','',label),el('b','',now[k]??'—'));stats.append(b)
  }
  chart.append(radar,stats,trendGraph(terms,key,index,i=>{termName=terms[i].name;draw()}));
  const sort=btn('ORDERED BY ',()=>{order=(order+1)%3;draw()},'gradeOrder','按名称、成绩或学分排序');
  sort.append(el('b','',['NAME','SCORE','CREDITS'][order]));
  for(const c of courses){
   const item=btn('',()=>gradeInfo(c),'gradeCard');
   const check=chartNode('svg',{viewBox:'0 0 24 24','aria-hidden':true});
   check.append(chartNode('path',{fill:'white','fill-rule':'evenodd',d:'M9 3a3 3 0 0 1 6 0h4q2 0 2 2v15q0 2-2 2H5q-2 0-2-2V5q0-2 2-2zM11 3a1 1 0 1 0 2 0 1 1 0 1 0-2 0M6 13l4 4 8-8-1.7-1.7-6.3 6.3-2.3-2.3z'}));
   const copy=el('div'),sub=el('span','',(c.type?c.type+' / ':'')+(c.repeat?'重修 · ':''));
   sub.append(el('b','',c.credit===''||!Number.isFinite(+c.credit)?'—':Number(c.credit).toFixed(1)),' 学分');
   copy.append(el('strong','',c.name),sub);
   item.append(check,copy,el('b','',c.score||'—'));list.append(item)
  }
  const total=el('div','gradeTotals');
  for(const [name,v] of [['总加权',data.weighted],['总绩点',data.gpa],['总学分',data.credit]])total.append(el('span','',name+'  '+v));
  const footer=el('div','gpaFooter');
  footer.append(el('span','','学期数值按有效成绩估算 · '+schoolData.gradesTime+' 更新'),source);
  side.append(sort,list,total,footer);
  if(schoolWarning)side.prepend(el('p','gradeWarning',schoolWarning));
  main.append(chart,side)
 }
 page.refreshSchool=draw;draw()
}

// Export the selected week only, including rows below the current viewport.
function weekImage(week,items){
 const canvas=el('canvas'),ctx=canvas.getContext('2d');
 const days=Array.from({length:7},(_,i)=>dayKey(dayShift(week,i)));
 const rows=Array.from({length:6},(_,i)=>days.map(date=>items.filter(c=>c.date===date&&c.start<=2*i+2&&c.end>=2*i+1)));
 const heights=rows.map(row=>Math.max(1,...row.map(cell=>cell.length))*147);
 canvas.width=1652;canvas.height=280+heights.reduce((a,b)=>a+b,0);
 const bg=ctx.createLinearGradient(0,0,240,canvas.height);bg.addColorStop(0,'#317bd4');bg.addColorStop(1,'#80b8f6');
 ctx.fillStyle=bg;ctx.fillRect(0,0,canvas.width,canvas.height);ctx.textAlign='center';
 function label(s,x,y,size,max=198){
  ctx.fillStyle='white';ctx.font='bold '+size+'px "Segoe UI","Noto SC",sans-serif';ctx.fillText(s,x,y,max)
 }
 function tile(x,y,w,h){
  ctx.fillStyle='#ffffff38';ctx.beginPath();ctx.roundRect(x,y,w,h,14);ctx.fill()
 }
 label('Schedule    '+termWeek(week)+'     ·     '+days[0]+' — '+days[6],826,58,33,1584);
 days.forEach((d,i)=>{tile(35+228*i,85,214,52);label(d.slice(5).replace('-','/'),142+228*i,120,24)});
 let y=152;
 for(const [i,row] of rows.entries()){
  if(i===2||i===4){tile(35,y,1582,40);label(i===2?'LUNCH BREAK':'DINNER BREAK',826,y+28,20);y+=52}
  row.forEach((courses,j)=>courses.forEach((c,k)=>{
   const x=142+228*j,top=y+147*k;
   tile(x-107,top,214,135);label(c.name,x,top+31,23);label(c.teacher,x,top+59,19);
   label(c.room,x,top+93,24);label(courseHours(c),x,top+119,17)
  }));
  y+=heights[i]
 }
 return canvas.toDataURL('image/png').split(',')[1]
}
async function saveWeekImage(week,items){
 try{if(await call('saveWeek',{png:weekImage(week,items)}))toast('已保存周课表图片')}
 catch(e){toast(e.message)}
}
