// SPDX-License-Identifier: GPL-3.0
using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Security.Cryptography;
using System.Collections.Generic;
using Map=System.Collections.Generic.Dictionary<string,object>;

partial class Forum {
    // One database per authenticated school account. Never index mailbox, history,
    // profile, login or upload responses. Only DTOs safe for display enter the index.
    internal sealed partial class Archive : IDisposable {
        readonly LocalSql db;
        readonly HMACSHA256 mac;
        readonly byte[] purpose;
        readonly string file;
        bool closed;
        internal static string Location(string school){
            if(String.IsNullOrWhiteSpace(school))throw new ReadError("缺少账号标识，未打开本地数据库。");
            using(var hash=SHA256.Create()){
                var name=BitConverter.ToString(hash.ComputeHash(Encoding.UTF8.GetBytes("lake-index-v1/"+school))).Replace("-","");
                string dir=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"WePeiYangReader","Index");
                Directory.CreateDirectory(dir);return Path.Combine(dir,name+".sqlite");
            }
        }
        string Protect(string value){
            return Convert.ToBase64String(ProtectedData.Protect(Encoding.UTF8.GetBytes(value),purpose,DataProtectionScope.CurrentUser));
        }
        string Open(string value){
            return Encoding.UTF8.GetString(ProtectedData.Unprotect(Convert.FromBase64String(value),purpose,DataProtectionScope.CurrentUser));
        }
        internal Archive(string file,bool pauseNew=false){
            this.file=file;
            purpose=Encoding.UTF8.GetBytes("LakeIndex/v1/"+Path.GetFileName(file));
            db=new LocalSql(file);
            try{
                db.Save(()=>{
                    db.Q("CREATE TABLE IF NOT EXISTS state(k TEXT PRIMARY KEY,v TEXT NOT NULL)");
                    CreateProgress();
                    db.Q("CREATE TABLE IF NOT EXISTS docs(kind INTEGER,id INTEGER,pid INTEGER,root INTEGER,board INTEGER,stamp TEXT,nick TEXT,payload TEXT,fp TEXT,rev INTEGER,UNIQUE(kind,id))");
                    db.Q("CREATE INDEX IF NOT EXISTS byAuthor ON docs(nick,kind,stamp DESC)");
                    db.Q("CREATE INDEX IF NOT EXISTS byThread ON docs(pid,kind,root)");
                    db.Q("CREATE VIRTUAL TABLE IF NOT EXISTS words USING fts5(tokens,content='',tokenize='ascii',detail=none,columnsize=0)");
                    db.Q("CREATE TABLE IF NOT EXISTS jobs(seq INTEGER PRIMARY KEY AUTOINCREMENT,pid INTEGER,kind INTEGER,root INTEGER,page INTEGER,expected INTEGER,prev TEXT,UNIQUE(pid,kind,root))");
                    db.Q("CREATE TABLE IF NOT EXISTS threads(pid INTEGER PRIMARY KEY,n INTEGER,stamp TEXT)");
                    db.Q("CREATE TABLE IF NOT EXISTS totals(kind INTEGER PRIMARY KEY,n INTEGER)");
                    db.Q("CREATE TRIGGER IF NOT EXISTS added AFTER INSERT ON docs BEGIN INSERT INTO totals(kind,n) VALUES(new.kind,1) ON CONFLICT(kind) DO UPDATE SET n=n+1; END");
                    db.Q("CREATE TRIGGER IF NOT EXISTS removed AFTER DELETE ON docs BEGIN UPDATE totals SET n=n-1 WHERE kind=old.kind; END");
                    if(State("key")==""){
                        var key=new byte[32];using(var rng=RandomNumberGenerator.Create())rng.GetBytes(key);
                        Set("key",Protect(Convert.ToBase64String(key)));
                        if(pauseNew)Set("paused",1);
                    }
                });
                mac=new HMACSHA256(Convert.FromBase64String(Open(State("key"))));
                paused=State("paused")=="1";
            }catch{db.Dispose();throw;}
        }
        public void Dispose(){
            lock(this){if(!closed){closed=true;mac.Dispose();db.Dispose();}}
        }
        string State(string key){return db.One("SELECT v FROM state WHERE k=?",key);}
        void Set(string key,object value){db.Q("INSERT OR REPLACE INTO state VALUES(?,?)",key,value);}
        int Num(string key){int n;return int.TryParse(State(key),out n)?n:0;}
        static string Norm(string s){return s.Normalize(NormalizationForm.FormKC).ToLowerInvariant().Trim();}
        string Digest(string s){return BitConverter.ToString(mac.ComputeHash(Encoding.UTF8.GetBytes(s)),0,12).Replace("-","");}
        // Keyed unigrams and bigrams support even one-character Chinese terms.
        // Use scalar values, not isolated UTF-16 surrogate halves.
        IEnumerable<string> Grams(string s,bool all){
            string previous=null;
            for(int i=0;i<s.Length;){
                int length=Char.IsSurrogatePair(s,i)?2:1;
                var part=s.Substring(i,length);i+=length;
                if(all||length==s.Length)yield return part;
                if(previous!=null)yield return previous+part;
                previous=part;
            }
        }
        string Tokens(Map p){
            return String.Join(" ",Grams(Norm(p.S("title")+"\n"+p.S("text")),true).Distinct().Select(x=>Digest("g"+x)));
        }
        Map Decode(string s){return Json.Read<Map>(Open(s));}
        void Unindex(string rid,Map old){
            db.Q("INSERT INTO words(words,rowid,tokens) VALUES('delete',?,?)",rid,Tokens(old));
        }
        void Put(int kind,int id,int pid,int root,int board,object dto,long rev){
            if(id<=0||pid<=0)return;
            var p=Json.Read<Map>(Json.Write(dto));
            var look=p.Obj("look");
            if(look!=null)foreach(string k in new[]{"liked","disliked","fav","owner"})look.Remove(k);
            string encoded=Json.Write(p),fp=Digest(encoded);
            var prev=db.Q("SELECT rowid,fp,payload FROM docs WHERE kind=? AND id=?",kind,id).FirstOrDefault();
            if(prev!=null&&prev[1]==fp){
                if(rev>0)db.Q("UPDATE docs SET rev=? WHERE rowid=?",rev,prev[0]);
                return;
            }
            var nick=Digest("n"+Norm(p.S("author")));
            bool changed=true;string rid;
            if(prev!=null){
                rid=prev[0];var old=Decode(prev[2]);
                changed=old.S("title")!=p.S("title")||old.S("text")!=p.S("text");
                if(changed)Unindex(rid,old);
                db.Q("UPDATE docs SET pid=?,root=?,board=?,stamp=?,nick=?,payload=?,fp=?,rev=coalesce(nullif(CAST(? AS INTEGER),0),rev) WHERE rowid=?",
                    pid,root,board,p.S("time"),nick,Protect(encoded),fp,rev,rid);
            }else{
                db.Q("INSERT INTO docs VALUES(?,?,?,?,?,?,?,?,?,?)",kind,id,pid,root,board,p.S("time"),nick,Protect(encoded),fp,rev);
                rid=db.One("SELECT last_insert_rowid()");
            }
            if(changed)db.Q("INSERT INTO words(rowid,tokens) VALUES(?,?)",rid,Tokens(p));
        }
        void Remove(string condition,params object[] args){
            foreach(var row in db.Q("SELECT rowid,payload FROM docs WHERE "+condition,args)){
                Unindex(row[0],Decode(row[1]));db.Q("DELETE FROM docs WHERE rowid=?",row[0]);
            }
        }
        internal void Deleted(bool post,int id,int pid){
            lock(this){
                if(closed)return;
                db.Save(()=>{
                    if(post){
                        db.Q("DELETE FROM trackHits WHERE pid=?",id);
                        Remove("pid=?",id);db.Q("DELETE FROM jobs WHERE pid=?",id);db.Q("DELETE FROM threads WHERE pid=?",id);
                    }else{
                        db.Q("DELETE FROM trackHits WHERE kind=1 AND pid=? AND (id=? OR root=?)",pid,id,id);
                        Remove("pid=? AND kind<>0 AND (id=? OR root=?)",pid,id,id);
                        db.Q("DELETE FROM jobs WHERE pid=? AND root=?",pid,id);
                    }
                });
            }
        }
        string Candidates(SearchGroup[] groups){
            return String.Join(" OR ",groups.Select(g=>{
                var terms=new List<string>();
                foreach(string w in g.words){
                    var a=Grams(Norm(w),false).ToArray();
                    // Preserve the online search's optional split of long Chinese phrases.
                    if(!g.literal&&g.words.Count==1&&System.Text.RegularExpressions.Regex.IsMatch(w,@"^[\u3400-\u9fff]{4,24}$"))
                        a=new[]{a.First(),a.Last()};
                    terms.AddRange(a);
                }
                return "("+String.Join(" AND ",terms.Distinct().Take(32).Select(t=>Digest("g"+t)))+")";
            }));
        }
        internal object Search(string key,string scope,int offset,int board,bool ui){
            lock(this){
                if(closed)throw new ReadError("本次登录已结束。");
                if(key.Length==0||key.Length>120||offset<0)throw new ReadError("请输入有效关键词。");
                bool author=key.StartsWith("@"),posts=scope=="posts";
                string name=author?Norm(key.Substring(1)):"";
                var groups=author?null:SearchGroup.Parse(key);
                string filter=posts?"kind=0":scope=="comments"?"kind IN (1,3)":scope=="replies"?"kind=2":"0";
                string sql="SELECT d.kind,d.pid,d.root,d.board,d.payload FROM "+
                    (author?"docs d WHERE nick=?":"words JOIN docs d ON d.rowid=words.rowid WHERE words MATCH ?")+
                    " AND "+filter+(board>0?" AND board="+board:"")+
                    (author?" ORDER BY stamp DESC,d.rowid DESC":" ORDER BY words.rowid")+" LIMIT 51 OFFSET ?";
                var rows=db.Q(sql,author?Digest("n"+name):Candidates(groups),offset);
                var items=new List<object>();var cache=new Dictionary<string,Map>();
                Func<int,string,Map> get=(kind,id)=>{
                    string k=kind+"/"+id;Map p;
                    if(!cache.TryGetValue(k,out p)){
                        var s=db.One("SELECT payload FROM docs WHERE kind=? AND id=?",kind,id);
                        cache[k]=p=s==""?null:Decode(s);
                    }
                    return p;
                };
                foreach(var row in rows.Take(50)){
                    var p=Decode(row[4]);
                    var terms=author?new string[0]:groups.Select(g=>g.MatchText(p.S("title")+"\n"+p.S("text"))).FirstOrDefault(t=>t!=null);
                    if(terms==null||author&&(name==""||Norm(p.S("author"))!=name))continue;
                    if(!ui)p.Remove("look");
                    p["local"]=true;
                    if(posts){items.Add(new{entry=p,terms=terms});continue;}
                    var post=get(0,row[1]);if(post==null)continue;
                    items.Add(new{postId=int.Parse(row[1]),rootId=int.Parse(row[2]),type=int.Parse(row[3]),title=post.S("title"),
                        kind=row[0]=="2"?"reply":row[0]=="3"?"official":"comment",parent=row[0]=="2"?get(1,row[2]).S("text"):null,
                        entry=p,terms=terms});
                }
                return new{items=items,more=rows.Count>50,offset=offset+Math.Min(50,rows.Count)};
            }
        }
    }
}
