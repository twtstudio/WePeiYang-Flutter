// SPDX-License-Identifier: GPL-3.0
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Map=System.Collections.Generic.Dictionary<string,object>;

partial class Forum {
    // Per-account checkpoints. Only the WebView can access these through the native bridge.
    internal sealed partial class Archive {
        void CreateProgress(){
            db.Q("CREATE TABLE IF NOT EXISTS tracks(k TEXT PRIMARY KEY,kind TEXT,topic TEXT,stamp INTEGER,flags INTEGER,payload TEXT)");
            db.Q("CREATE TABLE IF NOT EXISTS trackHits(k TEXT,kind INTEGER,id INTEGER,pid INTEGER,root INTEGER,payload TEXT,PRIMARY KEY(k,kind,id))");
            db.Q("CREATE TABLE IF NOT EXISTS trackLog(k TEXT,part INTEGER,marks TEXT,PRIMARY KEY(k,part))");
            db.Q("CREATE TRIGGER IF NOT EXISTS dropTrack AFTER DELETE ON tracks BEGIN DELETE FROM trackHits WHERE k=old.k; DELETE FROM trackLog WHERE k=old.k; END");
        }
        internal void ClearProgress(){lock(this)db.Q("DELETE FROM tracks");}
        internal string TrackKey(string kind,string key){
            lock(this)return Digest("resume-v1/"+kind+"/"+key);
        }
        internal void FlagTrack(string k,int flags){
            lock(this)db.Q("UPDATE tracks SET flags=? WHERE k=?",flags,k);
        }
        internal Map LoadTrack(string k,bool marks=false,bool touch=false){
            lock(this){
                var row=db.Q("SELECT flags,payload FROM tracks WHERE k=?",k).FirstOrDefault();
                if(row==null)return null;
                var state=Decode(row[1]);state["flags"]=int.Parse(row[0]);
                if(touch)db.Q("UPDATE tracks SET stamp=? WHERE k=?",DateTime.UtcNow.Ticks,k);
                if(marks)state["marks"]=db.Q("SELECT marks FROM trackLog WHERE k=? ORDER BY part",k).Select(r=>r[0]).ToArray();
                return state;
            }
        }
        internal object TrackRows(string k,int offset){
            lock(this){
                var rows=db.Q("SELECT payload FROM trackHits WHERE k=? ORDER BY rowid LIMIT 41 OFFSET ?",k,offset);
                return new{rows=rows.Take(40).Select(r=>Decode(r[0])).ToArray(),more=rows.Count>40};
            }
        }
        internal void SaveTrack(string k,string kind,string topic,object state,bool reset,
                                int step,string marks,IEnumerable<Map> hits){
            lock(this){
                if(closed)return;
                db.Save(()=>{
                    if(reset)db.Q("DELETE FROM tracks WHERE k=?",k);
                    bool fresh=db.One("SELECT 1 FROM tracks WHERE k=?",k)=="";
                    db.Q("INSERT INTO tracks VALUES(?,?,?,?,0,?) ON CONFLICT(k) DO UPDATE SET stamp=excluded.stamp,payload=excluded.payload",
                        k,kind,Digest("topic/"+topic),DateTime.UtcNow.Ticks,Protect(Json.Write(state)));
                    // Numeric ID deltas and page signatures only. Do not rewrite an entire seen set per page.
                    if(!String.IsNullOrEmpty(marks))
                        db.Q("INSERT INTO trackLog VALUES(?,?,?) ON CONFLICT(k,part) DO UPDATE SET marks=marks||excluded.marks",k,step/128,marks);
                    foreach(var h in hits){
                        bool floor=h.N("postId")>0;
                        var entry=h.Obj("entry");
                        if(entry.N("id")<=0)continue;
                        var look=entry.Obj("look");
                        if(look!=null)foreach(string field in new[]{"liked","disliked","fav","owner"})look.Remove(field);
                        entry["local"]=true;
                        db.Q("INSERT INTO trackHits VALUES(?,?,?,?,?,?) ON CONFLICT(k,kind,id) DO UPDATE SET payload=excluded.payload",
                            k,floor?1:0,entry.N("id"),floor?h.N("postId"):entry.N("id"),h.N("rootId"),Protect(Json.Write(h)));
                    }
                    if(fresh)db.Q("DELETE FROM tracks WHERE k IN (SELECT k FROM tracks WHERE kind=? ORDER BY stamp DESC LIMIT -1 OFFSET 24)",kind);
                });
            }
        }
        internal string LatestPosts(string topic){
            lock(this)return db.One("SELECT k FROM tracks WHERE kind='posts' AND topic=? ORDER BY stamp DESC LIMIT 1",Digest("topic/"+topic));
        }
        internal object RecentTracks(){
            lock(this){
                var result=new List<object>();var seen=new HashSet<string>();
                foreach(var row in db.Q("SELECT kind,topic,flags,payload FROM tracks ORDER BY stamp DESC")){
                    var m=Decode(row[3]);
                    if(row[0]=="visit"){
                        var writer=m.Obj("writer");
                        if(writer!=null)result.Add(new{writer,page=m.N("page"),paused=m.S("paused")=="True",done=m.S("end")!=""});
                    }else if(row[0]=="posts"&&m.S("term")!=""&&seen.Add(row[1])){
                        string term=m.S("term");int board=m.Obj("filters").N("type");
                        var d=LoadTrack(TrackKey("talk",TalkKey(term,board)));
                        result.Add(new{term,board,page=m.N("page"),discussion=d.N("historyPage"),
                            paused=d.N("flags")==1,done=d.N("flags")==2||d.S("done")=="True"});
                    }
                }
                return result;
            }
        }
    }

    // Keep restores, explicit pause/stop requests and page commits in FIFO order with forum reads.
    internal async Task<object> Progress(Map msg) {
        await gate.WaitAsync(lifetime.Token).ConfigureAwait(false);
        try{
            return await Task.Run<object>(()=>{
                var a=archive;
                if(a==null||demo)return null;
                var action=msg.S("action");var kind=msg.S("kind");var key=msg.S("key");
                if(action=="recent")return a.RecentTracks();
                if(action=="clear"){
                    a.ClearProgress();discussions[1]=null;return true;
                }
                if(kind!="talk"&&kind!="posts"&&kind!="visit")throw new ReadError("进度类别无效。");
                string k=a.TrackKey(kind,key);
                if(action=="rows")return a.TrackRows(k,msg.N("offset"));
                if(kind=="talk"){
                    if(action=="flag"){a.FlagTrack(k,msg.N("flags"));return true;}
                    int board=msg.N("board");
                    if(action!="load"||board<0||key!=TalkKey(msg.S("term"),board))throw new ReadError("搜索范围无效。");
                    var scan=new Discussion(msg.S("term"),board,true);
                    var state=msg.S("reset")=="True"?null:a.LoadTrack(k,true,true);
                    if(state!=null)scan.Restore(state);
                    else scan.Commit(a,true);
                    discussions[1]=scan;
                    return scan.Summary(state.N("flags"));
                }
                if(action=="load"){
                    if(kind=="posts"&&msg.S("latest")=="True")k=a.LatestPosts(msg.S("term"));
                    return a.LoadTrack(k,kind=="visit",true);
                }
                if(action=="save"){
                    var state=msg.Obj("state");
                    a.SaveTrack(k,kind,msg.S("term"),state,msg.S("reset")=="True",state.N("page"),
                        kind=="visit"&&msg.S("signature")!=""?msg.S("signature")+";":"",msg.Rows("rows"));
                    return true;
                }
                throw new ReadError("搜索进度操作无效。");
            }).ConfigureAwait(false);
        }finally{gate.Release();}
    }
    static string TalkKey(string key,int board){return board+"/"+key;}
}
partial class Forum {
    sealed partial class Discussion {
        bool tracking;
        readonly System.Text.StringBuilder delta=new System.Text.StringBuilder();
        void Mark(string prefix,object value){
            if(tracking)delta.Append(prefix).Append(':').Append(value).Append(';');
        }
        static object SavedJob(DiscussionJob j){
            return new{pid=j.post.N("id"),title=Visible(j.post,"title"),type=j.post.N("type"),
                root=j.root.N("id"),parent=Visible(j.root,"content"),children=j.root.N("sub_floor_cnt"),
                page=j.page,official=j.official};
        }
        static void RestoreJobs(Queue<DiscussionJob> queue,Map state){
            foreach(var j in state.Rows("jobs"))queue.Enqueue(new DiscussionJob{
                post=new Map{{"id",j.N("pid")},{"title",j.S("title")},{"type",j.N("type")}},
                root=j.N("root")==0?null:new Map{{"id",j.N("root")},{"content",j.S("parent")},{"sub_floor_cnt",j.N("children")}},
                page=j.N("page"),official=j.S("official")=="True"
            });
        }
        public void Commit(Archive a,bool reset,List<object> hits=null,List<object> posts=null){
            var state=new{turn,steps,skipped,repeated,historyPage,done=Done,
                sources=sources.Select(s=>new{s.page,s.ended,jobs=s.jobs.Select(SavedJob).ToArray()}).ToArray(),
                jobs=deeper.Select(SavedJob).ToArray()};
            var rows=new List<Map>();
            if(hits!=null)foreach(var hit in hits)rows.Add(Json.Read<Map>(Json.Write(hit)));
            if(posts!=null)foreach(var post in posts)rows.Add(new Map{{"entry",Json.Read<Map>(Json.Write(post))}});
            a.SaveTrack(a.TrackKey("talk",TalkKey(key,board)),"talk",key,state,reset,steps,delta.ToString(),rows);
            delta.Clear();tracking=true;
        }
        public void Restore(Map m){
            turn=m.N("turn");steps=m.N("steps");skipped=m.N("skipped");repeated=m.N("repeated");historyPage=m.N("historyPage");
            var saved=m.Rows("sources").ToArray();
            if(saved.Length!=sources.Length)throw new ReadError("搜索规则已变化，请重新查找。");
            for(int i=0;i<sources.Length;i++){
                var s=sources[i];s.page=saved[i].N("page");s.ended=saved[i].S("ended")=="True";
                RestoreJobs(s.jobs,saved[i]);
            }
            RestoreJobs(deeper,m);
            foreach(string block in m.Items("marks")){
                foreach(var item in block.Split(new[]{';'},StringSplitOptions.RemoveEmptyEntries)){
                    int split=item.IndexOf(':');var value=item.Substring(split+1);
                    if(item[0]=='p')sources[int.Parse(item.Substring(1,split-1))].pages.Add(value);
                    else (item[0]=='q'?queued:item[0]=='s'?seen:checkedPosts).Add(int.Parse(value));
                }
            }
            tracking=true;
        }
        public object Summary(int flags){
            return new{cursor=token,steps,historyPage,repeated,skipped,listed=queued.Count,scanned=seen.Count,
                posts=checkedPosts.Count,done=Done,pause=flags==1,stopped=flags==2};
        }
    }
}
