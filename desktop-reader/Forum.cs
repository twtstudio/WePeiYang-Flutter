// SPDX-License-Identifier: GPL-3.0
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Map = System.Collections.Generic.Dictionary<string,object>;

class ReadError : Exception {
    public readonly int Code,RetrySeconds;
    public ReadError(string text,int code=0,int retrySeconds=0) : base(text) {Code=code;RetrySeconds=retrySeconds;}
}
static class Json {
    public static string Write(object value) { return new JavaScriptSerializer().Serialize(value); }
    public static T Read<T>(string text) { return new JavaScriptSerializer().Deserialize<T>(text); }
    public static object At(this Map m, string key) {
        object v; return m != null && m.TryGetValue(key, out v) ? v : null;
    }
    public static string S(this Map m, string k) { return Convert.ToString(m.At(k)); }
    public static int N(this Map m, string k) { int n; return int.TryParse(m.S(k),out n) ? n : 0; }
    public static Map Obj(this Map m, string k) { return m.At(k) as Map; }
    public static IEnumerable<object> Items(this Map m, string k) {
        var list=m.At(k) as System.Collections.IList;
        return list==null ? Enumerable.Empty<object>() : list.Cast<object>();
    }
    public static IEnumerable<Map> Rows(this Map m, string k="list") { return m.Items(k).OfType<Map>(); }
    public static string Error(Exception e) {
        if(e is ReadError) return e.Message;
        if(e is TaskCanceledException) return "请求超时或已取消，请检查校园网连接后重试。";
        if(e is HttpRequestException || e is WebException) return "连接天外天失败，请检查网络、代理或校园网后重试。";
        return "读取失败，请重试。若持续失败，请检查微北洋接口是否有更新。";
    }
}

partial class Forum {
    const string Base = "https://qnhd.twt.edu.cn/api/v1/f/";
    const string LoginUrl = "https://api.twt.edu.cn/api/auth/common";
    static readonly HttpClient client = new HttpClient(new HttpClientHandler {
        AllowAutoRedirect=false, UseCookies=false, AutomaticDecompression=DecompressionMethods.GZip|DecompressionMethods.Deflate
    }) {Timeout=TimeSpan.FromSeconds(14),MaxResponseContentBufferSize=2000000};
    string auth, lake;
    string schoolNumber="";
    public readonly bool demo;
    readonly CancellationTokenSource lifetime = new CancellationTokenSource();
    readonly SemaphoreSlim gate = new SemaphoreSlim(1,1);
    readonly DemoBoard board;
    public Forum(bool example) { demo=example; if(example)board=new DemoBoard(); }
    public void Close() { lifetime.Cancel(); auth=lake=null; var a=archive;if(a!=null)a.Dispose(); }

    async Task<Map> Send(HttpRequestMessage req) {
#if QA
        if(TestSend!=null) return await TestSend(req);
#endif
        using(req)
        using(var response=await client.SendAsync(req,lifetime.Token).ConfigureAwait(false)) {
            if(response.StatusCode==HttpStatusCode.Unauthorized) return new Map{{"code",401}};
            if(!response.IsSuccessStatusCode){
                var retry=response.Headers.RetryAfter;
                var delay=retry==null?TimeSpan.Zero:retry.Delta??((retry.Date??DateTimeOffset.UtcNow)-DateTimeOffset.UtcNow);
                int code=(int)response.StatusCode;
                throw new ReadError("服务返回 HTTP "+code+"，请检查网络或稍后重试。",code,
                    (int)Math.Min(Int32.MaxValue,Math.Max(0,Math.Ceiling(delay.TotalSeconds))));
            }
            var raw=await response.Content.ReadAsByteArrayAsync().ConfigureAwait(false);
            try { return Json.Read<Map>(Encoding.UTF8.GetString(raw).TrimStart('\uFEFF')); }
            catch { throw new ReadError("天外天没有返回预期数据，请检查校园网认证或稍后重试。"); }
        }
    }
    public async Task Login(string account,string password) {
        if (demo || String.IsNullOrWhiteSpace(account) || String.IsNullOrEmpty(password)) throw new ReadError("请填写账号和密码。");
        var req=new HttpRequestMessage(HttpMethod.Post, LoginUrl);
        await PublicConfig.Apply(req).ConfigureAwait(false);
        req.Content=new FormUrlEncodedContent(new Dictionary<string,string>{{"account",account.Trim()},{"password",password}});
        var reply=await Send(req).ConfigureAwait(false);
        auth=reply.Obj("result").S("token");
        if(reply.S("error_code")!="0" || String.IsNullOrEmpty(auth))
            throw new ReadError("微北洋登录失败，请检查天外天账号和密码，或在手机端确认账号状态。错误码 "+reply.N("error_code"));
        schoolNumber=reply.Obj("result").S("userNumber");
        await Exchange().ConfigureAwait(false);
    }
    async Task Exchange(bool restoring=false) {
        var answer=await Send(new HttpRequestMessage(HttpMethod.Get, Base+"auth/token?token="+Uri.EscapeDataString(auth))).ConfigureAwait(false);
        if(restoring && (answer.N("code")==401 || answer.N("code")==403))throw new InvalidSession();
        lake=answer.Obj("data").S("token");
        if(restoring && String.IsNullOrWhiteSpace(lake))throw new ReadError("暂时无法恢复登录，请重试或重新登录。");
        if(lake.Length==0) throw new ReadError("无法进入青年湖底，请在手机端确认论坛权限并重新登录。");
    }
    async Task<Map> Get(string path,bool syncing=false) {
        if(demo) return board.Get(path);
        for(int retry=0;retry<2;retry++) {
            var req=new HttpRequestMessage(HttpMethod.Get,Base+path);
            req.Headers.Add("token",lake);
            var response=await Send(req).ConfigureAwait(false);
            if(response.N("code")==200 && response.Obj("data")!=null){
                var data=response.Obj("data");
                var a=archive;
                if(!syncing&&a!=null&&!a.paused&&a.error==""){
                    try{a.Observe(path,data);}
                    catch{a.Backoff("更新本地记录失败，请检查可用空间。",0);}
                }
                return data;
            }
            if(response.N("code")!=401) throw new ReadError("青年湖底请求失败，错误码 "+response.N("code")+"。内容可能已下架或暂不可见。",response.N("code"));
            if(retry==0) await Exchange().ConfigureAwait(false);
        }
        throw new ReadError("论坛登录已失效，请退出后重新登录。");
    }

    // Only forum-visible fields cross the native boundary.
    static string SafeImage(string src) {
        Uri url;
        if(String.IsNullOrWhiteSpace(src) || src.Contains("#masked")) return "";
        if(src.StartsWith("http://",StringComparison.OrdinalIgnoreCase)) src="https://"+src.Substring(7);
        if(!src.Contains("://")) src="https://qnhdpic.twt.edu.cn/download/origin/"+src.TrimStart('/');
        if(Uri.TryCreate(src,UriKind.Absolute,out url) && url.Scheme=="https" && url.IsDefaultPort &&
            url.UserInfo=="" && url.Host=="qnhdpic.twt.edu.cn" && url.AbsolutePath.StartsWith("/download/"))
            return url.AbsoluteUri;
        return "";
    }
#if QA
    internal Func<HttpRequestMessage,Task<Map>> TestSend;
#endif
    static string Visible(Map item,string key) {
        var s=item.S(key);
        if(!s.Contains("<mask>")) return s;
        return System.Text.RegularExpressions.Regex.Replace(s,@"<mask>.*?(?:</mask>|$)","[折叠内容，请在手机端查看]",System.Text.RegularExpressions.RegexOptions.Singleline);
    }
    static string Artwork(string src) {
        Uri u;
        if(src.StartsWith("http://")) src="https://"+src.Substring(7);
        if(Uri.TryCreate(src,UriKind.Absolute,out u) && u.Scheme=="https" && u.IsDefaultPort &&
            u.UserInfo=="" && u.Host.EndsWith(".twt.edu.cn",StringComparison.OrdinalIgnoreCase) &&
            !src.Contains("<") && !src.Contains(">")) return u.AbsoluteUri;
        return SafeImage(src);
    }
    static bool Flag(Map m,string key) {return m.S(key)=="True"||m.S(key)=="1";}
    static object Look(Map row) {
        var user=row.Obj("user_info");
        return new{avatar=SafeImage(user.S("avatar")),frame=Artwork(user.S("avatar_frame")),level=user.N("level"),
            authorKey=row.N("uid")>0?row.N("uid"):0,anonymous=Flag(row,"is_anonymous")||Flag(row,"is_anony"),
            liked=Flag(row,"is_like"),disliked=Flag(row,"is_dis"),fav=Flag(row,"is_fav"),favorites=row.N("fav_count"),label=row.S("e_tag"),owner=Flag(row,"is_owner")};
    }
    static object Comment(Map c,int depth=0,bool ui=false) {
        return new {id=c.N("id"),author=c.S("nickname"),time=c.S("created_at"),text=Visible(c,"content"),
            look=ui?Look(c):null,
            to=c.S("reply_to_name"),likes=c.N("like_count"),replyCount=c.N("sub_floor_cnt"),
            images=c.S("image_url").Split(',').Select(SafeImage).Where(s=>s!="").ToArray(),
            replies=depth>=1?new object[0]:c.Rows("sub_floors").Select(x=>Comment(x,depth+1,ui)).ToArray()};
    }
    static object Post(Map p,bool ui=false) {
        if(p.N("id")<=0) throw new ReadError("没有找到这条帖子。");
        return new {id=p.N("id"),type=p.N("type"),title=Visible(p,"title"),text=Visible(p,"content"),time=p.S("created_at"),
            tag=p.Obj("tag").S("name"),author=p.S("nickname"),department=p.Obj("department").S("name"),look=ui?Look(p):null,
            likes=p.N("like_count"),comments=p.N("comment_count"),views=p.N("visit_count"),
            images=p.Items("image_urls").OfType<string>().Select(SafeImage).Where(s=>s!="").ToArray(),
            poll=p.Obj("vote_detail").Rows("options").Select(x=>new{text=x.S("content"),votes=x.N("count")}).ToArray()};
    }
    static string Arg(string[] args,int i,string fallback="") {return i<args.Length?args[i]??"":fallback;}
    static int Number(string[] args,int i,int min=1,int max=Int32.MaxValue,string fallback="") {
        int n;
        if(!int.TryParse(Arg(args,i,fallback),out n)||n<min||n>max) throw new ReadError("请检查编号、页码或排序参数。");
        return n;
    }
    public async Task<object> Read(string[] args,bool ui=false) {
        if(Arg(args,0)=="local"){
            string key=Arg(args,1);
            return await Local(new Map{{"action",key==""?"status":"search"},{"key",key},
                {"scope",Arg(args,2,"posts")},{"offset",Number(args,3,0,Int32.MaxValue,"0")}},false).ConfigureAwait(false);
        }
        await gate.WaitAsync(lifetime.Token).ConfigureAwait(false);
        try { return await Query(args,ui).ConfigureAwait(false); }
        finally {gate.Release();}
    }
    static object Message(Map x) {
        var p=x.Obj("post");
        return new {id=x.N("id"),kind=x.N("type"),read=Flag(x,"is_read"),time=x.S("created_at"),
            title=Visible(x,"title"),text=Visible(x,"content"),sender=x.S("sender"),
            post=p.N("id")>0?Post(p,true):null,
            floor=x.Obj("floor")==null?null:Comment(x.Obj("floor"),0,true),
            reply=x.Obj("reply")==null?null:Comment(x.Obj("reply"),0,true)};
    }
    async Task<object> Query(string[] a,bool ui) {
        string cmd=Arg(a,0); Map data; int page,id;
        // These queries are intentionally unavailable to the local CLI.
        if(ui) switch(cmd) {
        case "locatedFloor":
            int floorId=Number(a,1),postId=Number(a,2);
            var row=(await Get("floor?floor_id="+floorId).ConfigureAwait(false)).Obj("floor");
            if(row.N("id")!=floorId||row.N("post_id")!=postId)throw new ReadError("原评论已不可用。");
            return Comment(row,0,true);
        case "me":
            var user=(await Get("user").ConfigureAwait(false)).Obj("user");
            var info=user.Obj("level_info");
            return new {author=user.S("nickname"),school=schoolNumber,mp=user.N("id"),points=user.N("level_point"),
                start=info.N("cur_level_point"),next=info.N("next_level_point"),
                look=new{avatar=SafeImage(user.S("avatar")),frame=Artwork(user.S("avatar_frame")),level=info.N("level")}};
        case "banners":
            data=await Get("banners").ConfigureAwait(false);
            return data.Rows().Where(x=>x.S("name")!="popup").Select(x=>new{image=Artwork(x.S("image")),title=x.S("title")}).Where(x=>x.image!="").ToArray();
        case "recommend":
            return (await Get("tag/recommend").ConfigureAwait(false)).Obj("tag").S("name");
        case "departments":
            data=await Get("departments").ConfigureAwait(false);
            return data.Rows().Select(x=>new{id=x.N("id"),name=x.S("name")}).ToArray();
        case "topics":
            string query=Arg(a,1).Trim();
            if(query.Length>100)throw new ReadError("话题关键词过长。");
            data=await Get(query==""?"tags/hot":"tags?name="+Uri.EscapeDataString(query)).ConfigureAwait(false);
            return data.Rows().Select(x=>new{id=x.N("tag_id")>0?x.N("tag_id"):x.N("id"),name=x.S("name")}).Take(24).ToArray();
        case "mine": case "history": case "fav":
            page=Number(a,1,1,10000,"1");
            data=await Get("posts/"+(cmd=="mine"?"user":cmd)+"?page="+page+"&page_size=10").ConfigureAwait(false);
            return new {page=page,total=data.N("total"),items=data.Rows().Where(x=>x.N("id")>0).Select(x=>Post(x,true)).ToArray()};
        case "unread":
            var counts=(await Get("message/count").ConfigureAwait(false)).Obj("count");
            return new[]{counts.N("like"),counts.N("floor"),counts.N("reply"),counts.N("notice")};
        case "inbox":
            string channel=new[]{"likes","floors","replys","notices"}[Number(a,1,0,3)];
            page=Number(a,2,1,10000,"1");
            data=await Get("message/"+channel+"?page_size=20&page="+page).ConfigureAwait(false);
            return new {page=page,total=data.N("total"),items=data.Rows().Select(Message).ToArray()};
        }
        switch(cmd) {
        case "tabs":
            data=await Get("posttypes").ConfigureAwait(false);
            return data.Rows().Select(x=>new{id=x.N("id"),shortname=x.S("shortname"),name=x.S("name").Length==0?x.S("shortname"):x.S("name")}).ToArray();
        case "notices":
            data=await Get("message/notices/department").ConfigureAwait(false);
            return data.Rows().Select(x=>new{id=x.N("id"),author=x.S("sender"),title=x.S("title"),text=x.S("content"),time=x.S("created_at")}).ToArray();
        case "discuss":return await FindDiscussion(a,ui).ConfigureAwait(false);
        case "find":return await FindPosts(a,ui).ConfigureAwait(false);
        case "search":
        case "list":
        case "featured":
            string term=cmd=="search"?Arg(a,1).Trim():"";
            if(cmd=="search" && (term.Length==0 || term.Length>120)) throw new ReadError("请输入 1 到 120 个字符的关键词。");
            int type=cmd=="list"?Number(a,1,0,Int32.MaxValue,"0"):cmd=="search"?Number(a,4,0,Int32.MaxValue,"0"):0;
            int offset=cmd=="featured"?1:2;
            page=Number(a,offset,1,ui&&cmd=="list"?Int32.MaxValue:10000,"1");
            int sort=Number(a,offset+1,0,1,"0");
            data=await Get(PostPath(type,sort,term,page,cmd=="featured",
                ui&&cmd=="list"&&type==1&&a.Length>4?Number(a,4).ToString():"")).ConfigureAwait(false);
            return new {page=page,total=data.N("total"),items=data.Rows().Select(x=>Post(x,ui)).ToArray()};
        case "post":
            id=Number(a,1);
            data=await Get("post?id="+id).ConfigureAwait(false);
            return Post(data.Obj("post"),ui);
        case "official":
            data=await Get("post/replys?post_id="+Number(a,1)).ConfigureAwait(false);
            return data.Rows().Select(x=>Comment(x,0,ui)).ToArray();
        case "comments":
        case "replies":
            id=Number(a,1);
            page=Number(a,2,1,10000,"1");
            data=await Get(cmd=="comments"?FloorPath(id,page,Number(a,3,0,2,"0"),Number(a,4,0,1,"0")):
                ReplyPath(id,page)).ConfigureAwait(false);
            return new {page=page,total=data.N("total"),items=data.Rows().Select(x=>Comment(x,0,ui)).ToArray()};
        default: throw new ReadError("不支持该操作。请运行 wpy help 查看命令。");
        }
    }
}
