// SPDX-License-Identifier: GPL-3.0
// Runs only inside the dedicated school WebView. Never evaluate script from a timetable.
(async function academicRead(){
 const result={errors:{}},auth='教务登录已过期，请重新认证。';
 function fail(message){throw new Error(message)}
 const text=node=>node.textContent.replace(/\s+/g,' ').trim();
 const parse=s=>new DOMParser().parseFromString(s,'text/html');
 const cells=row=>Array.from(row.cells,text);
 const date=d=>d.toISOString().slice(0,10);
 async function request(path,params){
  const init={cache:'no-store',mode:'same-origin',redirect:'manual',signal:AbortSignal.timeout(14000)};
  if(params)Object.assign(init,{method:'POST',body:new URLSearchParams(params)});
  let html;
  try{
   const r=await fetch('/eams/'+path,init);
   if(r.ok)html=await r.text();
   if(r.status===401||r.status===403||r.type==='opaqueredirect')result.login=true
  }catch{}
  if(!html)fail(result.login?auth:'连接教务网失败，请检查校园网或重新认证。');
  if(/统一认证系统|本次会话已经被过期|\/cas\/login\?service=|会话已过期/.test(html)){
   result.login=true;fail(auth)
  }
  return html
 }
 async function read(key,fn){
  if(result.login)return;
  try{result[key]=await fn()}catch(e){
   result.errors[key]=e instanceof Error&&/^(教务|连接|未能|请先|没有|学校)/.test(e.message)?e.message:'教务网页格式变化，已保留原数据。'
  }
 }
 function semester(raw){
  const now=new Date(),month=now.getMonth()+1,year=now.getFullYear()-(month<8?1:0);
  const target=year+'-'+(year+1)+' '+(month>=2&&month<=7?'2':'1');
  for(const obj of raw.split('{')){
   const item=obj.split('}')[0];
   const field=k=>item.match(new RegExp('(?:^|[,\\s])["\']?'+k+'["\']?\\s*:\\s*["\']?([^"\'\\s,}]+)'))?.[1];
   if(field('schoolYear')+' '+field('name')!==target||!/^\d+$/.test(field('id')))continue;
   const official=window.__wpyMonday||'';
   const current=target.endsWith(' 1')?official.startsWith(year+'-08-')||official.startsWith(year+'-09-'):
    official.startsWith((year+1)+'-02-')||official.startsWith((year+1)+'-03-');
   const first=[current?official:'',field('beginOn'),field('startDate'),field('beginDate'),field('startOn')]
    .find(v=>/^\d{4}-\d\d-\d\d$/.test(v))||({'2026-2027 1':'2026-08-31','2026-2027 2':'2027-02-22'})[target];
   if(!first)fail('未能确定本学期第一周，已保留原课表。');
   const d=new Date(first+'T00:00:00Z');
   d.setUTCDate(d.getUTCDate()-(d.getUTCDay()+6)%7);
   return {id:field('id'),term:target,monday:date(d)}
  }
  fail('未能找到本学期，已保留原课表。')
 }
 function courses(html,term){
  const doc=parse(html),rows=Array.from(doc.querySelectorAll('tbody tr')).filter(r=>r.cells.length>=9);
  const rooms=new Map();
  for(const tr of rows){
   const n=tr.cells[3].innerHTML.split(/<br\s*\/?>/i)[0];
   const name=text(parse(n).body);
   rooms.set(name,{teacher:text(tr.cells[5]),names:tr.cells[8].innerHTML.split(/<br\s*\/?>/i).map(s=>text(parse(s).body))})
  }
  const out=[],seen=new Set();
  for(const script of doc.scripts){
   for(const block of script.textContent.split(/\bvar\s+teachers\b/).slice(1)){
    const part=block.split(/\bfillTable\s*\(/)[0];
    const args=part.match(/\bactivity\s*=\s*[^;]*/)?.[0];
    if(!args&&!part.includes('unitCount'))continue;
    const quoted=s=>Array.from(s.matchAll(/"((?:[^"\\]|\\.)*)"/g),m=>{try{return JSON.parse(m[0])}catch{return m[1]}});
    const fields=quoted(args||''),name=fields[1]?.trim(),mask=fields[4];
    const weekday=Number(part.match(/\bindex\s*=\s*(\d+)/)?.[1]);
    const units=Array.from(part.matchAll(/unitCount\s*\+\s*(\d+)/g),m=>Number(m[1])+1);
    if(!name||!/^[01]{2,80}$/.test(mask)||!(weekday>=0&&weekday<7)||!units.length||units.some(u=>u>12))
     fail('教务课表格式变化，已保留原课表。');
    const start=Math.min(...units),end=Math.max(...units);
    const info=rooms.get(name),fallback=info?.names.shift();
    const teacher=Array.from((part.match(/\bactTeachers\s*=[^;]*/)?.[0]||'').matchAll(/name\s*:\s*"([^"]+)"/g),m=>m[1]).join('、')||info?.teacher||'';
    const room=fields[3]&&!/^(?:null|undefined|\d{5,})$/.test(fields[3])?fields[3]:fallback||'';
    for(let w=1;w<mask.length;w++)if(mask[w]==='1'){
     const day=date(new Date(Date.parse(term.monday)+((w-1)*7+weekday)*86400000));
     const item={name,teacher,room,date:day,start,end};
     const id=JSON.stringify(item);
     if(!seen.has(id)){seen.add(id);out.push(item)}
    }
   }
  }
  if(!out.length&&(!doc.querySelector('tbody')||text(doc.querySelector('tbody'))||!/\bfillTable\s*\(/.test(html)||/\bvar\s+teachers\b/.test(html)))
   fail('未能确认课表内容，已保留原课表。');
  return out
 }
 function grades(html,master){
  const doc=parse(html);
  if(html.includes('就差一个评教的距离啦'))fail('请先在教务网完成评教，再同步成绩。');
  const rows=Array.from(doc.querySelectorAll('tr'),cells);
  const summary=rows.find(r=>r.includes(master?'在校汇总':'总计'));
  const totals=summary?.filter(v=>/^\d+(?:\.\d+)?$/.test(v));
  const head=Array.from(doc.querySelectorAll('tr')).find(tr=>{
   const r=cells(tr);return r.includes('课程名称')&&r.includes('学年学期')&&r.includes('学分')
  });
  if(!head||!totals||totals.length<4)fail('未能识别成绩汇总，已保留原成绩。');
  const labels=cells(head),score=['最终','总评成绩','成绩'].find(v=>labels.includes(v));
  if(!score)fail('未能识别成绩列，已保留原成绩。');
  const items=[];
  for(const row of head.closest('table').querySelectorAll('tbody tr')){
   if(row===head||!row.querySelector('td'))continue;
   const r=cells(row),get=k=>r[labels.indexOf(k)]||'';
   if(!get('课程名称')||!get('学年学期'))fail('未能识别成绩明细，已保留原成绩。');
   items.push({term:get('学年学期'),name:get('课程名称'),type:get('课程类别')||get('课程性质'),score:get(score),credit:get('学分'),gpa:get('绩点'),repeat:text(row).includes('重修')})
  }
  if(!items.length&&Number(totals[0])>0)fail('未能获取成绩明细，已保留原成绩。');
  return {weighted:totals[3],gpa:totals[2],credit:totals[1],items}
 }
 function exams(html){
  const doc=parse(html);
  const table=Array.from(doc.querySelectorAll('table')).find(t=>/考试|考场|座位/.test(text(t.querySelector('thead')||t)));
  const body=table?.querySelector('tbody')||(/考试安排|考表|考试时间/.test(html)&&doc.querySelector('tbody'));
  if(!body)fail('未能识别考表，已保留原考试安排。');
  const items=[];
  for(const tr of body.rows){
   if(!tr.querySelector('td'))continue;
   const r=cells(tr);
   if(r.length<9){
    if(/没有|暂无|无记录/.test(text(tr)))continue;
    fail('未能识别考试明细，已保留原考试安排。')
   }
   items.push({name:r[1],type:r[2],date:r[3],time:r[5],room:r[6],seat:r[7],state:r[8],note:r[8]!=='正常'&&r[9]||''})
  }
  return items
 }
 const data='dataQuery.action',index='courseTableForStd!index.action?projectId=';
 let identity;
 try{identity=await request(data,{entityId:''})}catch(e){if(result.login)return result;throw e}
 const master=/研究生|>\s*研究/.test(identity),project=master?22:1;
 async function timetable(id,term){
  await request(index+id);
  const inner=await request('courseTableForStd!innerIndex.action?projectId='+id);
  const ids=inner.match(/["']ids["']\s*,\s*["']([\d,]+)["']/)?.[1]||parse(inner).querySelector('input[name=ids]')?.value;
  if(!ids||!/^[\d,]+$/.test(ids))fail('未能获取课表标识，请重新认证。');
  return courses(await request('courseTableForStd!courseTable.action',{ignoreHead:'1','setting.kind':'std',startWeek:'','semester.id':term.id,ids}),term)
 }
 await read('schedule',async()=>{
  const term=semester(await request(data,{dataType:'semesterCalendar'}));
  const items=await timetable(project,term);
  if(!master&&identity.includes('辅修'))items.push(...await timetable(2,term));
  return {term:term.term,monday:term.monday,items}
 });
 await read('grades',async()=>{
  await request(index+project);
  return grades(await request('teach/grade/course/person!historyCourseGrade.action?projectType=MAJOR'),master)
 });
 await read('exams',async()=>exams(await request('stdExamTable!examTable.action')));
 return result
})().then(v=>window.__wpySync=v,()=>window.__wpySync={failed:true});void 0;
