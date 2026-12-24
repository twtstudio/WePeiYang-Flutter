// SPDX-License-Identifier: GPL-3.0
using System;
using System.Linq;
using System.Collections.Generic;
using System.Diagnostics;
using System.Threading.Tasks;
using Map=System.Collections.Generic.Dictionary<string,object>;

partial class Forum {
    // All operations run under Forum.gate. Cursor tokens are session-local and
    // cannot be used to supply URLs, user IDs, private queries or arbitrary offsets.
    sealed class DiscussionJob {
        public Map post,root;
        public int page=1;
        public bool official;
        public string Path(){
            if(official)return "post/replys?post_id="+post.N("id");
            if(root!=null)return ReplyPath(root.N("id"),page);
            return FloorPath(post.N("id"),page,0,0);
        }
    }
    static string FloorPath(int post,int page,int order,int owner,int size=10){
        return "floors?post_id="+post+"&page="+page+"&page_size="+size+"&order="+order+"&only_owner="+owner;
    }
    static string ReplyPath(int root,int page,int size=10){
        return "floor/replys?floor_id="+root+"&page="+(page-1)+"&page_size="+size+"&pageBase=0";
    }
    sealed class Source {
        public string term;
        public int page=1;
        public bool ended,active;
        public readonly HashSet<string> pages=new HashSet<string>();
        public readonly Queue<DiscussionJob> jobs=new Queue<DiscussionJob>();
    }
    sealed partial class Discussion {
        public readonly string key,token=Guid.NewGuid().ToString("N");
        public readonly int board;
        readonly SearchGroup[] groups;
        readonly string author;
        bool ByAuthor(Map row){
            return author!=null && String.Equals(row.S("nickname").Normalize(System.Text.NormalizationForm.FormKC).Trim(),
                author,StringComparison.OrdinalIgnoreCase);
        }
        readonly Source history=new Source{term=""};
        readonly Source[] sources;
        readonly Queue<DiscussionJob> deeper=new Queue<DiscussionJob>();
        readonly HashSet<int> queued=new HashSet<int>(),checkedPosts=new HashSet<int>(),seen=new HashSet<int>();
        int turn,steps,skipped,repeated,historyPage;
        public Discussion(string key,int board,bool ui){
            this.key=key;this.board=board;
            if(key.StartsWith("@")){
                author=key.Substring(1).Normalize(System.Text.NormalizationForm.FormKC).Trim();
                if(author.Length<1||author.Length>119)throw new ReadError("请在 @ 后填写完整昵称。");
                groups=new SearchGroup[0];
            }else groups=SearchGroup.Parse(key);
            // Walk creation order even when no post matches. Only sample the moving activity feed.
            var feeds=new List<Source>{history};
            if(ui)feeds.Add(new Source{term="",active=true});
            feeds.AddRange(groups.Select(g=>g.Query).Where(x=>x!="").Distinct().Select(x=>new Source{term=x}));
            sources=feeds.ToArray();
        }
        public bool Done {get{return deeper.Count==0&&sources.All(s=>s.ended&&s.jobs.Count==0);}}
        void Seed(Source s,Map data,List<object> posts,bool ui){
            var list=data.Rows().Where(p=>p.N("id")>0).ToArray();
            string signature=String.Join(",",list.Select(p=>p.S("id")).OrderBy(x=>x));
            // The unfiltered API reports the size of this page, not the size of the forum.
            s.ended=s.active || list.Length==0 || (s!=history && list.Length<10);
            if(list.Length>0&&!s.pages.Add(signature)){s.ended=true;repeated++;return;}
            if(list.Length>0)Mark("p"+Array.IndexOf(sources,s),signature);
            if(s==history&&list.Length>0)historyPage=s.page;
            s.page++;
            foreach(var post in list.OrderBy(p=>p.S("e_tag")=="top")){
                if(board>0&&post.N("type")!=board || !queued.Add(post.N("id")))continue;
                Mark("q",post.N("id"));
                if(ByAuthor(post))posts.Add(Post(post,ui));
                if(post.N("type")==1)s.jobs.Enqueue(new DiscussionJob{post=post,official=true});
                if(post.At("comment_count")==null||post.N("comment_count")>0)s.jobs.Enqueue(new DiscussionJob{post=post});
            }
        }
        bool Check(Map row,DiscussionJob job,List<object> hits,bool ui){
            int id=row.N("id"),pid=job.post.N("id");
            if(id<=0 || (row.N("post_id")>0&&row.N("post_id")!=pid) || !seen.Add(id))return false;
            Mark("s",id);
            // Match the visible writer of this individual row, never its parent or addressee.
            var terms=author==null?groups.Select(g=>g.MatchTerms(row)).FirstOrDefault(t=>t!=null):
                ByAuthor(row)?new string[0]:null;
            if(terms!=null){
                hits.Add(new {
                    postId=pid,title=Visible(job.post,"title"),type=job.post.N("type"),
                    kind=job.official?"official":job.root==null?"comment":"reply",
                    rootId=job.root==null?id:job.root.N("id"),
                    parent=job.root==null?null:Visible(job.root,"content"),
                    entry=Comment(row,1,ui),terms=terms
                });
            }
            return true;
        }
        void Inspect(DiscussionJob job,Map data,List<object> hits,bool ui){
            if(checkedPosts.Add(job.post.N("id")))Mark("c",job.post.N("id"));
            var rows=data.Rows().ToArray();
            bool fresh=false;
            foreach(var row in rows){
                if(!Check(row,job,hits,ui))continue;
                fresh=true;
                if(job.root!=null||job.official)continue;
                var child=new DiscussionJob{post=job.post,root=row};
                var preview=row.Rows("sub_floors").ToArray();
                foreach(var reply in preview)Check(reply,child,hits,ui);
                if(row.N("sub_floor_cnt")>preview.Select(c=>c.N("id")).Where(x=>x>0).Distinct().Count())
                    deeper.Enqueue(child);
            }
            // A complete first page of a reply thread can consist entirely of preview duplicates.
            if(!job.official && rows.Length>=10 && (fresh||job.page==1) &&
                (job.root==null || job.page*10<job.root.N("sub_floor_cnt"))){
                job.page++;deeper.Enqueue(job);
            }else if(!job.official && rows.Length>=10 && !fresh && job.page>1)repeated++;
        }
        public async Task<object> Batch(Forum forum,bool ui){
            var hits=new List<object>();var posts=new List<object>();var timer=Stopwatch.StartNew();
            object[] historyRows=null;
            string warning="";
            int count=0,retryAfter=0;
            while(!Done&&count<(ui?1:8)&&timer.ElapsedMilliseconds<11000){
                if(count>0)await Task.Delay(180,forum.lifetime.Token).ConfigureAwait(false);
                Source source=null;
                // Interleave deep pages so a single popular thread cannot monopolize a search.
                if(deeper.Count==0||(deeper.Count<48&&steps%3!=2)){
                    for(int n=0;n<sources.Length;n++){
                        var s=sources[(turn+n)%sources.Length];
                        if(!s.ended||s.jobs.Count>0){source=s;turn=(turn+n)%sources.Length;break;}
                    }
                }
                var jobs=source==null?deeper:source.jobs;
                var job=jobs.Count==0?null:jobs.Peek();
                try{
                    if(job==null){
                        var data=await forum.Get(PostPath(board,source.active?1:0,source.term,source.page)).ConfigureAwait(false);
                        Seed(source,data,posts,ui);
                        // Only the window can reuse this public chronological page for author profiles.
                        if(ui&&board==0&&source==history&&!source.ended)
                            historyRows=data.Rows().Where(p=>p.N("id")>0).Select(p=>Post(p,true)).ToArray();
                    }else{
                        var data=await forum.DiscussionPage(job.Path()).ConfigureAwait(false);
                        jobs.Dequeue();Inspect(job,data,hits,ui);
                    }
                }catch(ReadError e){
                    if(job==null||(e.Code!=40001&&e.Code!=404&&e.Code!=410)){
                        warning=Json.Error(e);
                        if(e.Code==429)retryAfter=Math.Max(60,e.RetrySeconds);
                        else if(e.Code==408||e.Code>=500&&e.Code<600)retryAfter=Math.Max(5,e.RetrySeconds);
                        break;
                    }
                    jobs.Dequeue();skipped++;
                }catch(System.Net.Http.HttpRequestException e){warning=Json.Error(e);retryAfter=5;break;}
                catch(TaskCanceledException e){warning=Json.Error(e);retryAfter=5;break;}
                if(source!=null)turn=(turn+1)%sources.Length;
                count++;steps++;
            }
            bool saveFailed=false;
            if(ui&&tracking&&forum.archive!=null&&count>0){
                try{Commit(forum.archive,false,hits,posts);}
                catch{tracking=false;saveFailed=true;}
            }
            return new{items=hits,posts=checkedPosts.Count,scanned=seen.Count,skipped=skipped,saveFailed=saveFailed,
                historyPage=historyPage,historyRows=historyRows,repeated=repeated,retryAfter=retryAfter,postHits=posts,listed=queued.Count,
                done=Done,cursor=Done?"":token,warning=warning,steps=steps};
        }
    }

    // A small, short-lived per-login cache saves repeat reads when refining a query.
    readonly Dictionary<string,Tuple<DateTime,Map>> discussionPages=new Dictionary<string,Tuple<DateTime,Map>>();
    async Task<Map> DiscussionPage(string path){
        Tuple<DateTime,Map> cached;
        if(discussionPages.TryGetValue(path,out cached)&&cached.Item1>DateTime.UtcNow)return cached.Item2;
        var data=await Get(path).ConfigureAwait(false);
        if(discussionPages.Count>=128)discussionPages.Remove(discussionPages.OrderBy(x=>x.Value.Item1).First().Key);
        discussionPages[path]=Tuple.Create(DateTime.UtcNow.AddMinutes(2),data);
        return data;
    }
    readonly Discussion[] discussions=new Discussion[2];
    async Task<object> FindDiscussion(string[] a,bool ui){
        int slot=ui?1:0,board=Number(a,2,0,Int32.MaxValue,"0");
        var key=Arg(a,1).Trim();var cursor=Arg(a,3);
        if(cursor=="")discussions[slot]=new Discussion(key,board,ui);
        var scan=discussions[slot];
        if(scan==null||scan.key!=key||scan.board!=board||(cursor!=""&&cursor!=scan.token))
            throw new ReadError("搜索进度已失效，请重新搜索。");
        return await scan.Batch(this,ui).ConfigureAwait(false);
    }
}
