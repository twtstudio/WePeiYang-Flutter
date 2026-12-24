// In-memory forum for exercising the desktop UI without network calls.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;
using Map = System.Collections.Generic.Dictionary<string,object>;

sealed class DemoBoard {
    readonly List<Map> posts=Examples.Response("posts?type=0&content=").Rows().ToList();
    readonly Dictionary<int,List<Map>> floors=new Dictionary<int,List<Map>>();
    readonly Dictionary<int,List<Map>> official=new Dictionary<int,List<Map>>();
    readonly Dictionary<int,List<Map>> threads=new Dictionary<int,List<Map>>();
    int serial=9000;
    static Map Page(IEnumerable<Map> values){
        return new Map{{"total",1},{"list",values.ToArray()}};
    }
    static List<Map> Group(Dictionary<int,List<Map>> groups,int id){
        if(!groups.ContainsKey(id))groups[id]=new List<Map>();
        return groups[id];
    }
    static bool Has(Map p,string field){return p.S(field)=="True";}
    public DemoBoard(){
        foreach(var p in posts){
            p["is_fav"]=p.N("id")<=8002;
            p["is_owner"]=p.N("id")==8001||p.N("id")==8003;
        }
        floors[8001]=Examples.Response("floors?post_id=8001&page=1").Rows().ToList();
        threads[31]=Examples.Response("floor/replys?page=0").Rows().ToList();
        official[8003]=Examples.Response("post/replys").Rows().ToList();
        foreach(var c in floors[8001].Concat(threads[31]))c["post_id"]=8001;
        foreach(var c in official[8003])c["post_id"]=8003;
        UpdatePreview(31);
    }
    Map Post(int id){
        var p=posts.FirstOrDefault(r=>r.N("id")==id);
        if(p==null)throw new ReadError("示例中没有这条帖子。");return p;
    }
    IEnumerable<Map> Top(){return floors.Values.SelectMany(x=>x);}
    Map Floor(int id){
        var c=Top().Concat(threads.Values.SelectMany(x=>x)).Concat(official.Values.SelectMany(x=>x)).FirstOrDefault(r=>r.N("id")==id);
        if(c==null)throw new ReadError("找不到要回复的示例评论。");return c;
    }
    void UpdatePreview(int id){
        var list=Group(threads,id);var c=Floor(id);c["sub_floor_cnt"]=list.Count;c["sub_floors"]=list.Take(1).ToArray();
    }
    public Map Get(string path){
        var uri=new Uri("https://example.invalid/"+path);var q=HttpUtility.ParseQueryString(uri.Query);
        int id;int.TryParse(q["post_id"]??q["id"]??q["floor_id"],out id);
        if(q["page"]!=null&&int.Parse(q["page"])>1)return Page(new Map[0]);
        switch(uri.AbsolutePath){
        case "/posts":
            var result=posts.Where(p=>(q["type"]=="0" || p.S("type")==q["type"])&&
                (q["content"]??"").Split(' ').All(word=>(p.S("title")+p.S("content")).IndexOf(word,StringComparison.OrdinalIgnoreCase)>=0));
            if(q["search_mode"]=="0")result=result.OrderByDescending(p=>p.S("created_at"));
            var response=Page(result);response["total"]=result.Count();return response;
        case "/posts/user":return Page(posts.Where(p=>Has(p,"is_owner")));
        case "/posts/fav":return Page(posts.Where(p=>Has(p,"is_fav")));
        case "/posts/history":return Page(posts.Take(3));
        case "/post":return new Map{{"post",Post(id)}};
        case "/floor":return new Map{{"floor",Floor(id)}};
        case "/post/replys":return Page(Group(official,id));
        case "/floors":
            var list=Group(floors,id).Where(c=>q["only_owner"]!="1"||Has(c,"is_owner"));
            return Page(q["order"]=="1"?list.Reverse():q["order"]=="2"?list.OrderByDescending(c=>c.N("like_count")):list);
        case "/floor/replys":return Page(Group(threads,id));
        case "/tags/hot":case "/tags":
            return Page(posts.Select(p=>p.Obj("tag")).Where(t=>t!=null&&t.S("name").Contains(q["name"]??"")).Select((t,i)=>new Map{{"id",i+1},{"name",t.S("name")}}));
        default:return Examples.Response(path);
        }
    }
    public bool Remove(bool post,int id){
        if(post){
            foreach(var row in Group(floors,id))threads.Remove(row.N("id"));
            floors.Remove(id);official.Remove(id);posts.Remove(Post(id));
        }else{
            var c=Floor(id);int pid=c.N("post_id");var p=Post(pid);
            int count=1;
            if(Group(floors,pid).Remove(c)){
                count+=Group(threads,id).Count;threads.Remove(id);
            }else if(!Group(official,pid).Remove(c)){
                int root=threads.First(g=>g.Value.Contains(c)).Key;
                threads[root].Remove(c);UpdatePreview(root);
            }
            p["comment_count"]=Math.Max(0,p.N("comment_count")-count);
        }
        return true;
    }
    public object Apply(Map x,Dictionary<string,string> fields,string[] options) {
        int id=x.N("id");string k=x.S("kind");
        var item=new Map{{"id",++serial},{"nickname","湖边散步"},{"user_info",new Map{{"level",41}}},
            {"created_at",DateTimeOffset.Now.ToString("o")},{"is_owner",true},{"content",x.S("text").Trim()}};
        // Local images stay in the UI. Only a temporary alias is kept in this board.
        var pics=x.Rows("pictures").Select(p=>"demo-"+p.N("key")+(Has(p,"masked")?"#masked":"")).ToArray();
        if(k=="publish"||k=="poll"){
            item["title"]=fields["title"];item["type"]=x.N("type");item["image_urls"]=pics;
            if(x.N("tag")>0)item["tag"]=new Map{{"name",x.S("tagName")}};
            if(k=="poll")item["vote_detail"]=new Map{{"options",options.Select(o=>new Map{{"content",o},{"count",0}}).ToArray()}};
            posts.Insert(0,item);return new {postId=serial};
        }
        if(k=="comment"||k=="reply"||k=="officialReply"){
            var p=Post(x.N("postId"));item["post_id"]=p.N("id");item["image_url"]=String.Join(",",pics);
            if(k=="reply"){
                var target=Floor(id);int root=target.N("root")>0?target.N("root"):id;
                if(id==33||id==34)root=31;
                item["root"]=root;item["reply_to_name"]=target.S("nickname");
                Group(threads,root).Insert(0,item);UpdatePreview(root);
            }else Group(k=="comment"?floors:official,id).Insert(0,item);
            p["comment_count"]=p.N("comment_count")+1;
            return new {floorId=serial};
        }
        var row=k.StartsWith("floor")?Floor(id):Post(id);bool on=Has(x,"on");
        bool fav=k=="favorite",like=k=="like"||k=="floorLike";
        string flag=fav?"is_fav":like?"is_like":"is_dis";
        if(fav||like){
            string count=fav?"fav_count":"like_count";
            row[count]=Math.Max(0,row.N(count)+(on?1:0)-(Has(row,flag)?1:0));
        }
        if(on&&!fav){
            if(!like&&Has(row,"is_like"))row["like_count"]=Math.Max(0,row.N("like_count")-1);
            row[like?"is_dis":"is_like"]=false;
        }
        row[flag]=on;return true;
    }
}
