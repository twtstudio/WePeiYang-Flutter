// SPDX-License-Identifier: GPL-3.0
using System;
using System.Linq;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using System.Collections.Generic;
using Map=System.Collections.Generic.Dictionary<string,object>;

partial class Forum {
    internal sealed partial class Archive {
        internal volatile bool paused;
        internal volatile string error="",activity="准备同步";
        DateTime updateDue=DateTime.MinValue,retryAt=DateTime.MinValue;
        int turn;
        internal bool CatchingUp=true;
        internal class Page {
            public int pid,kind,root,page,expected,board;
            // Stored cursors are always 1-based blocks of ten, including old databases.
            public int size=10;
            public long seq;
            public string feed,prev;
            public string Path(){
                if((page-1)%(size/10)!=0)throw new InvalidOperationException("unaligned page");
                int wire=(page-1)/(size/10)+1;
                if(feed!=null)return PostPath(0,feed=="active"?1:0,"",wire,size:size);
                if(kind==3)return "post/replys?post_id="+pid;
                return kind==1?FloorPath(pid,wire,0,0,size):ReplyPath(root,wire,size);
            }
        }
        Page BatchSize(Page j){
            if((j.page-1)%4!=0||j.kind==3||Num("small"+j.kind)!=0)return j;
            if(j.feed=="history"||j.feed==null&&(j.expected>=10||j.expected<0)
                &&(j.page==1||j.prev.Split(',').Length==40))j.size=40;
            return j;
        }
        internal void UseSmall(Page j){
            lock(this){if(!closed)Set("small"+j.kind,1);}
        }
        internal object Status(){
            lock(this){
                var n=new int[4];
                foreach(var row in db.Q("SELECT kind,n FROM totals"))n[int.Parse(row[0])]=int.Parse(row[1]);
                string pending=db.One("SELECT count(*) FROM jobs");
                return new{posts=n[0],comments=n[1]+n[3],replies=n[2],page=Num("history"),
                    pending=pending,estimate=Estimate(int.Parse(pending)),skipped=Num("skipped"),last=State("last"),
                    phase=error!=""?error:paused?"已暂停":activity,paused=paused,blocked=error!="",ready=true};
            }
        }
        internal void Control(string op){
            lock(this){
                if(closed)return;
                paused=op=="pause"||op=="clear";
                Set("paused",paused?1:0);
                if(op=="clear"){
                    db.Save(()=>{
                        db.Q("INSERT INTO words(words) VALUES('delete-all')");
                        db.Q("DELETE FROM docs");db.Q("DELETE FROM jobs");db.Q("DELETE FROM threads");
                        ClearProgress();
                        db.Q("DELETE FROM state WHERE k NOT IN ('key','paused')");
                    });
                    db.Q("PRAGMA wal_checkpoint(TRUNCATE)");db.Q("VACUUM");
                }
                samples.Clear();error="";updateDue=DateTime.MinValue;CatchingUp=true;
            }
        }
        internal void Backoff(string warning,int seconds){
            lock(this){
                if(seconds==0)error=warning;
                else{activity=warning+" 等待重试";retryAt=DateTime.UtcNow.AddSeconds(seconds);}
            }
        }
        internal Page Next(bool measure=false){
            lock(this){
                if(closed||paused||error!=""||DateTime.UtcNow<retryAt)return null;
                bool first=updateDue==DateTime.MinValue;
                if(first||DateTime.UtcNow>=updateDue&&Num("new")==0&&Num("active")==0){
                    // Restart the head from page one after a launch. Commit the new boundary
                    // only once the previous boundary is reached, even across interruptions.
                    db.Save(()=>{
                        foreach(string feed in new[]{"new","active"}){
                            Set(feed,1);Set(feed+"prev","");Set(feed+"start","");
                        }
                    });
                    updateDue=DateTime.UtcNow.AddMinutes(15);
                }
                if(measure&&++probeTurn%4==0){
                    var probe=EstimatePage();if(probe!=null)return probe;
                }
                int phase=turn++%6;
                var j=db.Q("SELECT j.seq,j.pid,j.kind,j.root,j.page,j.expected,j.prev,d.board FROM jobs j CROSS JOIN docs d WHERE d.kind=0 AND d.id=j.pid ORDER BY j.seq LIMIT 1").FirstOrDefault();
                var feedName=Num("new")>0?"new":Num("active")>0?"active":null;
                if(feedName!=null&&(j==null||phase==0||phase==1))
                    return new Page{feed=feedName,page=Num(feedName),prev=State(feedName+"prev")};
                if(Num("ended")==0&&(j==null||phase==3&&db.One("SELECT seq FROM jobs LIMIT 1 OFFSET 300")==""))
                    return BatchSize(new Page{feed="history",page=Num("history")+1,prev=State("historyprev")});
                if(j!=null)return BatchSize(new Page{seq=long.Parse(j[0]),pid=int.Parse(j[1]),kind=int.Parse(j[2]),root=int.Parse(j[3]),
                    page=int.Parse(j[4]),expected=int.Parse(j[5]),prev=j[6],board=int.Parse(j[7])});
                CatchingUp=false;
                activity=Num("ended")==2?"历史列表重复，等待增量更新":"等待增量更新";
                return null;
            }
        }
        void Queue(int pid,int kind,int root,int expected){
            db.Q("INSERT OR IGNORE INTO jobs(pid,kind,root,page,expected,prev) VALUES(?,?,?,1,?,'')",pid,kind,root,expected);
        }
        void StorePost(Map p,bool recent){
            int id=p.N("id"),board=p.N("type"),count=p.At("comment_count")==null?-1:p.N("comment_count");
            if(id<=0)return;
            Put(0,id,id,0,board,Post(p,true),0);
            string stamp=p.S("updated_at")+p.S("last_reply_at");
            var previous=db.Q("SELECT n,stamp FROM threads WHERE pid=?",id).FirstOrDefault();
            if(previous!=null&&previous[0]==count.ToString()&&previous[1]==stamp&&!recent)return;
            db.Q("INSERT OR REPLACE INTO threads VALUES(?,?,?)",id,count,stamp);
            if(count!=0||previous!=null&&previous[0]!="0")Queue(id,1,0,count);
            if(board==1)Queue(id,3,0,0);
        }
        void ListPage(Page job,Map[] rows,string signature){
            var f=job.feed;
            bool history=f=="history",repeat=rows.Length>0&&job.prev==signature;
            // Ignore pinned rows when detecting the leading edge of the chronological feed.
            var ids=rows.Where(p=>p.S("e_tag")!="top").Select(p=>p.S("id")).ToArray();
            string boundary=State(f+"boundary");
            bool overlap=boundary!=""&&boundary.Split(',').Any(ids.Contains);
            bool stop=rows.Length==0||repeat;
            if(!history){
                if(State(f+"start")==""&&ids.Length>0)Set(f+"start",String.Join(",",ids.Take(4)));
                if(boundary==""||overlap)stop=true;
                // The activity order moves. Do not mistake the first pinned item for a watermark.
                if(f=="active"&&job.page==1&&rows.Length>0&&!repeat){
                    Set("activeOverlap",stop?1:0);stop=false;
                }else if(f=="active"&&job.page==2&&Num("activeOverlap")==1)stop=true;
            }
            if(!repeat)foreach(var p in rows)StorePost(p,f=="active"&&job.page<=2);
            if(repeat)Set("skipped",Num("skipped")+1);
            if(history){
                if(stop)Set("ended",repeat?2:1);
                else{
                    Set(f,job.page-1+job.size/10);
                    AddEstimate("dailyListUnits",job.size/10);AddEstimate("dailyListCalls",1);
                }
            }else{
                Set(f,stop?0:job.page+1);
                if(stop&&State(f+"start")!="")Set(f+"boundary",State(f+"start"));
            }
            Set(f+"prev",signature);
        }
        // Reuse foreground reads. A filtered page can add rows but must never
        // evict unseen siblings or advance the complete chronological walk.
        internal void Observe(string path,Map data){
            string route=path.Split('?')[0];
            if(route!="posts"&&route!="post"&&route!="floors"&&route!="floor/replys"&&route!="post/replys")return;
            var q=System.Web.HttpUtility.ParseQueryString(path.Substring(path.IndexOf('?')+1));
            lock(this){
                if(paused||closed)return;
                db.Save(()=>{
                    if(route=="posts"||route=="post"){
                        var posts=route=="post"?new[]{data.Obj("post")}:data.Rows().ToArray();
                        foreach(var p in posts)if(p.N("id")>0)StorePost(p,false);
                        return;
                    }
                    int pid,root=0,kind=route=="floors"?1:route=="floor/replys"?2:3;
                    if(kind==2){
                        if(!int.TryParse(q["floor_id"],out root))return;
                        if(!int.TryParse(db.One("SELECT pid FROM docs WHERE kind=1 AND id=?",root),out pid))return;
                    }else if(!int.TryParse(q["post_id"],out pid))return;
                    int board;
                    if(!int.TryParse(db.One("SELECT board FROM docs WHERE kind=0 AND id=?",pid),out board))return;
                    foreach(var row in data.Rows()){
                        int id=row.N("id");
                        if(id<=0||row.N("post_id")>0&&row.N("post_id")!=pid)continue;
                        Put(kind,id,pid,kind==2?root:id,board,Comment(row,1,true),0);
                        if(kind==1)foreach(var child in row.Rows("sub_floors"))
                            if(child.N("post_id")==0||child.N("post_id")==pid)
                                Put(2,child.N("id"),pid,id,board,Comment(child,1,true),0);
                    }
                });
            }
        }
        void StoreDiscussion(Page job,Map[] rows,string signature){
            int pid=job.pid,kind=job.kind;
            if(db.One("SELECT seq FROM jobs WHERE seq=?",job.seq)=="")return;
            if(job.prev==signature&&rows.Length>0){Skip(job);return;}
            foreach(var row in rows){
                int id=row.N("id");
                if(row.N("post_id")>0&&row.N("post_id")!=pid)continue;
                Put(kind,id,pid,kind==2?job.root:id,job.board,Comment(row,1,true),job.seq);
                if(kind!=1)continue;
                var preview=row.Rows("sub_floors").Where(c=>c.N("id")>0&&(c.N("post_id")==0||c.N("post_id")==pid)).ToArray();
                foreach(var child in preview)Put(2,child.N("id"),pid,id,job.board,Comment(child,1,true),job.seq);
                int expected=row.N("sub_floor_cnt");
                if(expected>preview.Select(c=>c.N("id")).Distinct().Count()){
                    Queue(pid,2,id,expected);
                    AddEstimate("dailyExtra",1);
                }
                else if(row.At("sub_floor_cnt")!=null)
                    Remove("pid=? AND kind=2 AND root=? AND rev<>?",pid,id,job.seq);
            }
            if(kind==1&&job.page==1)AddEstimate("dailyRoots",1);
            // A short round multiple may be a server cap. Continue from the
            // number of rows actually returned, never the number requested.
            bool boundary=rows.Length>0&&rows.Length%10==0;
            if(kind!=3&&boundary&&(kind!=2||(job.page-1)*10+rows.Length<job.expected)){
                AddEstimate("dailyExtra",1);
                db.Q("UPDATE jobs SET page=page+?,prev=? WHERE seq=?",rows.Length/10,signature,job.seq);return;
            }
            // Reconcile only on a confirmed final page. Failed or repeated pages never purge a thread.
            if(kind==2)Remove("pid=? AND kind=2 AND root=? AND rev<>?",pid,job.root,job.seq);
            else{
                Remove("pid=? AND kind=? AND rev<>?",pid,kind,job.seq);
                if(kind==1){
                    Remove("pid=? AND kind=2 AND root NOT IN (SELECT id FROM docs WHERE kind=1 AND pid=?)",pid,pid);
                    db.Q("DELETE FROM jobs WHERE pid=? AND kind=2 AND root NOT IN (SELECT id FROM docs WHERE kind=1 AND pid=?)",pid,pid);
                }
            }
            db.Q("DELETE FROM jobs WHERE seq=?",job.seq);
        }
        void Skip(Page job){
            db.Q("DELETE FROM jobs WHERE seq=?",job.seq);
            Set("skipped",Num("skipped")+1);
        }
        internal void Apply(Page job,Map data){
            lock(this){
                if(closed||paused)return;
                if(job.feed=="estimate"){
                    db.Save(()=>EstimateResult(job,data==null?null:data.Rows().ToArray()));
                    return;
                }
                if(job.size>10){
                    int n=data.Rows().Count(p=>p.N("id")>0);
                    // A capped server can interpret page numbers using a smaller
                    // offset. Reissue at the exact old cursor before any writes.
                    if(n>job.size||job.feed=="history"&&n!=job.size||
                        job.page>1&&n!=job.size&&n>0&&n%10==0||
                        job.page==1&&n==0&&job.expected>0){
                        UseSmall(job);return;
                    }
                }
                if(data!=null&&!(data.At("list") is System.Collections.IList))throw new ReadError("论坛列表格式异常，收录已暂停。");
                db.Save(()=>{
                    if(data==null){Skip(job);return;}
                    if(job.size>10)AddEstimate("dailyBatches",1);
                    var rows=data.Rows().Where(x=>x.N("id")>0).ToArray();
                    string sig=String.Join(",",rows.Select(x=>x.S("id")).OrderBy(x=>x));
                    if(job.feed!=null)ListPage(job,rows,sig);else StoreDiscussion(job,rows,sig);
                    Set("last",DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss"));
                });
                activity=job.feed=="history"?"收录历史帖":job.feed!=null?"增量更新":job.kind==2?"收录楼中楼":"收录评论";
            }
        }
    }
}
partial class Forum {
    internal volatile Archive archive;
    string archiveError="";
    internal async Task StartArchive(){
        if(demo)return;
#if QA
        await Task.Yield();return;
#else
        try{
            var a=await Task.Run(()=>new Archive(Archive.Location(schoolNumber),true)).ConfigureAwait(false);
            archive=a;
            if(lifetime.IsCancellationRequested){a.Dispose();return;}
            RunSync(a);
        }catch(Exception ex){archiveError=ex is ReadError?ex.Message:"无法打开本地搜索库，请检查 Windows SQLite 组件。";}
#endif
    }
    // Exactly one network page at a time. No delay or SQLite search holds the forum gate.
    async void RunSync(Archive a){
        int failures=0,delayMs=1200,penalty=240;
        try{
            while(!lifetime.IsCancellationRequested){
                await Task.Delay(delayMs,lifetime.Token).ConfigureAwait(false);
                delayMs=1600;
                try{
                    var page=a.Next(true);if(page==null)continue;
                    await gate.WaitAsync(lifetime.Token).ConfigureAwait(false);
                    try{
                        if(a.paused||lifetime.IsCancellationRequested)continue;
                        var elapsed=System.Diagnostics.Stopwatch.StartNew();
                        Map result;
                        try{result=await Get(page.Path(),true).ConfigureAwait(false);}
                        catch(ReadError e){
                            if(page.size>10&&(e.Code==400||e.Code==404||e.Code==40001||e.Code==422)){
                                a.UseSmall(page);continue;
                            }
                            if(page.feed=="estimate"&&(e.Code==400||e.Code==404||e.Code==40001||e.Code==422)){
                                a.Apply(page,null);continue;
                            }
                            if(page.feed!=null||!(e.Code==40001||e.Code==404||e.Code==410))throw;
                            result=null;
                        }
                        a.Apply(page,result);a.RecordPage();failures=0;
                        var spent=elapsed.ElapsedMilliseconds;
                        if(spent>1000)penalty=Math.Max(penalty,500);
                        delayMs=SyncDelay(spent,penalty,a.CatchingUp);
                        penalty=Math.Max(0,penalty-10);
                    }finally{gate.Release();}
                }catch(Exception e){
                    if(lifetime.IsCancellationRequested)break;
                    var r=e as ReadError;
                    bool temporary=e is System.Net.Http.HttpRequestException||e is TaskCanceledException||
                        r!=null&&(r.Code==408||r.Code==429||r.Code>=500&&r.Code<600);
                    int delay=temporary?Math.Max(r==null?0:r.RetrySeconds,Math.Min(900,(r!=null&&r.Code==429?60:10)<<Math.Min(6,failures++))):0;
                    if(temporary)penalty=Math.Min(4000,Math.Max(1000,penalty*2));
                    a.Backoff(Json.Error(e),delay);
                }
            }
        }catch(OperationCanceledException){}catch(ObjectDisposedException){}
    }
    internal Task<object> Local(Map msg,bool ui=true){
        if(ui&&msg.S("action")=="clear")return ClearLibrary();
        return Task.Run<object>(()=>{
            var a=archive;
            if(a==null){
                if(msg.S("action")=="status")return new{ready=false,phase=archiveError};
                throw new ReadError("本地搜索库不可用。");
            }
            string op=msg.S("action");
            if(op=="search")return a.Search(msg.S("key").Trim(),msg.S("scope"),msg.N("offset"),msg.N("board"),ui);
            if(ui&&(op=="pause"||op=="resume"))a.Control(op);
            return a.Status();
        });
    }
    async Task<object> ClearLibrary(){
        await gate.WaitAsync(lifetime.Token).ConfigureAwait(false);
        try{
            discussions[1]=null;
            return await Task.Run(()=>{archive.Control("clear");return archive.Status();}).ConfigureAwait(false);
        }finally{gate.Release();}
    }
}
