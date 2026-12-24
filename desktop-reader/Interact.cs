// SPDX-License-Identifier: GPL-3.0
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Map = System.Collections.Generic.Dictionary<string,object>;

// Only Desktop.HandleMessage invokes this entry point. The pipe calls Read() exclusively.
partial class Forum {
    const string Upload="https://qnhdpic.twt.edu.cn/upload/image";
    readonly HashSet<string> pendingWrites=new HashSet<string>();

    static MultipartFormDataContent Form() {
        string boundary="wpy-"+Guid.NewGuid().ToString("N");
        var m=new MultipartFormDataContent(boundary);
        m.Headers.ContentType.Parameters.First().Value=boundary;
        return m;
    }
    static void Field(MultipartFormDataContent form,string name,string value) {
        var part=new ByteArrayContent(Encoding.UTF8.GetBytes(value));
        form.Add(part,name);
    }
    async Task<Map> SubmitForm(string url,MultipartFormDataContent form) {
        var req=new HttpRequestMessage(HttpMethod.Post,url){Content=form};
        req.Headers.Add("token",lake);
        Map r;
        try { r=await Send(req).ConfigureAwait(false); }
        catch(Exception) {
            throw new ReadError(url==Upload?"图片上传未确认，尚未发送正文，请检查网络。":"无法确认提交结果，请先刷新核对，避免重复发送。");
        }
        if(r.N("code")==401) throw new ReadError("登录已失效，请先复制草稿，重新登录后再试。");
        if(r.N("code")!=200) {
            var reason=r.Obj("data").S("error");
            if(String.IsNullOrWhiteSpace(reason))reason=r.S("msg");
            if(reason.Length>130 || reason.Contains("token") || reason.Contains("http"))reason="";
            throw new ReadError((url==Upload?"图片上传失败，未发布":"提交未成功")+"（"+r.N("code")+"）"+reason);
        }
        return r.Obj("data");
    }
    static byte[] Picture(string value) {
        const string prefix="data:image/jpeg;base64,";
        if(!value.StartsWith(prefix,StringComparison.Ordinal))throw new ReadError("图片格式不正确。");
        byte[] bytes;
        try { bytes=Convert.FromBase64String(value.Substring(prefix.Length)); }
        catch(FormatException) {throw new ReadError("无法解析图片。");}
        if(bytes.Length>2000*1024 || bytes.Length<4 || bytes[0]!=255 || bytes[1]!=216 ||
           bytes[bytes.Length-2]!=255 || bytes.Last()!=217)throw new ReadError("图片无效或超过 2 MB。");
        return bytes;
    }
    async Task<string[]> UploadPictures(byte[][] files) {
        if(files.Length==0)return new string[0];
        using(var form=Form()){
            foreach(var bytes in files){
                var image=new ByteArrayContent(bytes);
                image.Headers.ContentType=new MediaTypeHeaderValue("image/jpeg");
                form.Add(image,"images",Guid.NewGuid().ToString("N")+".jpg");
            }
            var result=await SubmitForm(Upload,form).ConfigureAwait(false);
            string[] names=result.Items("urls").OfType<string>().ToArray();
            if(names.Length!=files.Length || names.Any(String.IsNullOrWhiteSpace))
                throw new ReadError("图片上传不完整，未发送正文。");
            return names;
        }
    }
    static void ValidateText(string s,int limit,bool required) {
        if(required&&String.IsNullOrWhiteSpace(s))throw new ReadError("请填写标题或内容。");
        // The editor counts Unicode grapheme clusters with Intl.Segmenter. Allow combined emoji here.
        if(s.Length>limit*24 || (s.All(c=>c<128 || (c>=0x4e00 && c<=0x9fff)) && s.Length>limit))
            throw new ReadError("文字超出长度限制。");
    }
    async Task<object> DeleteOwn(Map x,bool post,int id) {
        // Ownership is returned by the authenticated forum, never supplied by the view.
        string name=post?"post":"floor";
        var row=(await Get(post?"post?id="+id:"floor?floor_id="+id).ConfigureAwait(false)).Obj(name);
        if(row.N("id")!=id || !Flag(row,"is_owner") ||
            (!post && (x.N("postId")<=0 || row.N("post_id")!=x.N("postId"))))
            throw new ReadError("未能确认内容归属，只能删除自己发布的内容。请刷新后检查。");
        if(demo)return board.Remove(post,id);
        // Mobile uses GET for deletion. Do not replay a destructive request.
        var req=new HttpRequestMessage(HttpMethod.Get,Base+name+"/delete?"+name+"_id="+id);
        req.Headers.Add("token",lake);
        Map result;
        try { result=await Send(req).ConfigureAwait(false); }
        catch(Exception) { throw new ReadError("无法确认删除结果，请先刷新查看。"); }
        if(result.N("code")==401)throw new ReadError("登录已失效，请重新登录后刷新查看。");
        if(result.N("code")!=200)throw new ReadError("删除未成功（"+result.N("code")+"），请刷新查看。");
        var a=archive;
        if(a!=null)try{a.Deleted(post,id,x.N("postId"));}catch{a.Backoff("清理本地记录失败，请清空本地库。",0);}
        return true;
    }
    internal async Task<object> Interact(Map x,Func<bool> stillAllowed=null) {
        var kind=x.S("kind");int id=x.N("id");
        string path;
        var fields=new Dictionary<string,string>();
        bool post=kind=="publish",poll=kind=="poll",compose=post||poll||kind=="comment"||kind=="reply"||kind=="officialReply";
        if(!post&&!poll&&id<=0)throw new ReadError("请确认要操作的帖子或评论。");
        var pics=x.Rows("pictures").ToArray();
        if(pics.Length>(post?3:compose&&!poll?1:0))throw new ReadError("所选图片数量超出限制。");
        string[] opts=new string[0];
        bool removing=kind=="deletePost"||kind=="deleteFloor";
        if(removing)path=kind=="deletePost"?"post/delete":"floor/delete";
        else if(compose) {
            string text=x.S("text").Trim();
            if(post||poll) {
                path=poll?"post/vote/new":"post";
                string title=x.S("title").Trim();ValidateText(title,poll?100:30,true);
                int type=x.N("type"),campus=x.N("campus");
                if(type<1 || campus<0 || campus>2)throw new ReadError("请检查发帖分区和校区。");
                if(type==1&&(poll||x.N("department")<=0))throw new ReadError("校务帖请选择部门并使用普通帖。");
                fields["type"]=type.ToString();fields["campus"]=campus.ToString();fields["title"]=title;
                fields["tag_id"]=type!=1&&x.N("tag")>0?x.S("tag"):"";
                if(poll) {
                    opts=x.Items("options").OfType<string>().Select(t=>t.Trim()).ToArray();
                    int max=x.N("max");
                    if(opts.Length<2||opts.Length>8||opts.Distinct().Count()!=opts.Length||max<1||max>opts.Length)
                        throw new ReadError("请设置 2 到 8 个不同选项并检查可选数量。");
                    foreach(var item in opts)ValidateText(item,50,true);
                    fields["max_selection"]=max.ToString();
                } else {
                    fields["department_id"]=type==1?x.S("department"):"";
                    fields["masked"]=String.Join(",",Enumerable.Range(0,pics.Length).Where(i=>Flag(pics[i],"masked")));
                }
            } else {
                path=kind=="reply"?"floor/reply":kind=="officialReply"?"post/reply":"floor";
                fields[kind=="reply"?"reply_to_floor":"post_id"]=id.ToString();
            }
            if(!poll){ValidateText(text,post?1000:200,post||pics.Length==0);fields["content"]=text;}
        } else {
            switch(kind) {
            case "like":path="post/like";break;
            case "dislike":path="post/dis";break;
            case "favorite":path="post/fav";break;
            case "floorLike":path="floor/like";break;
            case "floorDislike":path="floor/dis";break;
            default:throw new ReadError("不支持此操作。");
            }
            if(!(x.At("on") is bool))throw new ReadError("互动状态无效。");
            fields[path.StartsWith("floor/")?"floor_id":"post_id"]=id.ToString();
            fields["op"]=Flag(x,"on")?"1":"0";
        }
        string key=compose?"composer":path.Split('/')[0]+":"+id;
        lock(pendingWrites)if(!pendingWrites.Add(key))throw new ReadError("上一条操作还未完成。");
        try{
            var bytes=pics.Select(p=>Picture(p.S("src"))).ToArray();
            await gate.WaitAsync(lifetime.Token).ConfigureAwait(false);
            try{
                if(stillAllowed!=null&&!stillAllowed())throw new ReadError("未提交。自动发布授权已关闭或草稿过期。");
                if(removing||compose)discussionPages.Clear();
                if(removing)return await DeleteOwn(x,kind=="deletePost",id).ConfigureAwait(false);
                if(kind=="officialReply"){
                    var target=(await Get("post?id="+id).ConfigureAwait(false)).Obj("post");
                    if(target.N("type")!=1||!Flag(target,"is_owner"))throw new ReadError("只有校务帖的楼主可以追问。");
                }
                if(demo)return board.Apply(x,fields,opts);
                // No automatic replay, even on timeouts or authentication failures.
                var urls=await UploadPictures(bytes).ConfigureAwait(false);
                using(var form=Form()){
                    foreach(var field in fields)Field(form,field.Key,field.Value);
                    foreach(var option in opts)Field(form,"options",option);
                    foreach(var image in urls)Field(form,"images",image);
                    if(!post&&!poll&&compose&&urls.Length==0)Field(form,"images","");
                    if(stillAllowed!=null&&!stillAllowed())throw new ReadError("未提交。自动发布授权已关闭或草稿过期。");
                    var data=await SubmitForm(Base+path,form).ConfigureAwait(false);
                    int postId=post||poll?data.N("post_id"):0;
                    if((post||poll)&&postId==0)postId=data.Obj("post").N("id");
                    int floorId=data.N("floor_id");
                    if(floorId==0)floorId=data.Obj("floor").N("id");
                    return new {postId=postId,floorId=floorId};
                }
            } finally {gate.Release();}
        } finally {lock(pendingWrites)pendingWrites.Remove(key);}
    }
}
