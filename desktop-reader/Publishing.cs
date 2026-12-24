// SPDX-License-Identifier: GPL-3.0
using System;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using Map=System.Collections.Generic.Dictionary<string,object>;

partial class Forum {
    static string DraftText(string input,int max) {
        string value=(input??"").Trim();
        if(value.Length==0 || value.Any(c=>char.IsControl(c)&&c!='\r'&&c!='\n'&&c!='\t')
            || StringInfo.ParseCombiningCharacters(value).Length>max)
            throw new ReadError("请填写 1 到 "+max+" 字的有效文字。");
        ValidateText(value,max,true);
        return value;
    }

    // Construct a new, text-only payload. Never pass a caller-supplied action map to Interact.
    internal async Task<object> PrepareText(string[] a,Map x) {
        string kind=Arg(a,1);
        if(kind=="post" && (a.Length==5||a.Length==6)) {
            int type=Number(a,2),campus=Number(a,5,0,2,"0");
            if(type==1)throw new ReadError("校务发帖请在客户端选择部门后发布。");
            string title=DraftText(a[3],30),text=DraftText(a[4],1000);
            if(title.Any(char.IsControl))throw new ReadError("标题须为单行。");
            var tabs=Json.Read<Map[]>(Json.Write(await Read(new[]{"tabs"}).ConfigureAwait(false)));
            var board=tabs.FirstOrDefault(t=>t.N("id")==type);
            if(board==null)throw new ReadError("分区不存在。请用 wpy tabs 查询。");
            x["kind"]="publish";x["type"]=type;x["campus"]=campus;x["title"]=title;x["text"]=text;
            return new {kind,type,board=board.S("name"),campus,campusName=new[]{"双校区","卫津路","北洋园"}[campus],title,text};
        }
        bool reply=kind=="reply";
        if(!(reply&&a.Length==5) && !(kind=="comment"&&a.Length==4))
            throw new ReadError("仅支持普通文字帖、评论和楼中楼回复。请运行 wpy help 查看格式。");
        int postId=Number(a,2),id=reply?Number(a,3):postId;
        string body=DraftText(a[a.Length-1],200);
        var post=Json.Read<Map>(Json.Write(await Read(new[]{"post",postId.ToString()}).ConfigureAwait(false)));
        if(post.N("id")!=postId)throw new ReadError("未找到指定帖子。");
        object target=null;
        if(reply) {
            var floor=Json.Read<Map>(Json.Write(await Read(new[]{"locatedFloor",id.ToString(),postId.ToString()},true).ConfigureAwait(false)));
            target=new {floorId=id,author=floor.S("author"),text=floor.S("text")};
        }
        x["kind"]=kind;x["id"]=id;x["postId"]=postId;x["text"]=body;
        return new {kind,postId,title=post.S("title"),author=post.S("author"),replyTo=target,text=body};
    }
}

sealed partial class Reader {
    // The grant is intentionally absent from SessionStore. Re-enabling creates a new grant.
    sealed class PublishingGrant {
        public string ticket;
        public Map draft;
        public DateTime expires;
    }
    readonly object publishingLock=new object();
    volatile PublishingGrant grant;
    bool SetPublishing(bool allow) {
        lock(publishingLock) {
            grant=allow && shared && active!=null?new PublishingGrant():null;
            return grant!=null;
        }
    }
    async Task<object> PublishLocal(Forum forum,string[] a) {
        var permission=grant;
        Func<bool> allowed=()=>permission!=null && grant==permission && active==forum && shared;
        if(!allowed())throw new ReadError("请在底栏 AI 手动开启「自动发帖和评论」。");
        if(a[0]=="prepare") {
            var payload=new Map();
            var preview=await forum.PrepareText(a,payload).ConfigureAwait(false);
            lock(publishingLock) {
                if(!allowed())throw new ReadError("自动发布已关闭。");
                permission.ticket=Guid.NewGuid().ToString("N");
                permission.draft=payload;
                permission.expires=DateTime.UtcNow.AddMinutes(5);
                return new {preview,ticket=permission.ticket,expiresUtc=permission.expires.ToString("o")};
            }
        }
        Map draft;DateTime deadline;
        lock(publishingLock) {
            if(!allowed() || a.Length!=2 || permission.draft==null || a[1]!=permission.ticket || DateTime.UtcNow>=permission.expires)
                throw new ReadError("未提交。草稿编号无效、已使用或已过期。");
            draft=permission.draft;deadline=permission.expires;
            // Consume before waiting for the request gate. A lost response must never replay a write.
            permission.draft=null;permission.ticket=null;
        }
        if(a[0]=="cancel")return new {cancelled=true};
        if(a[0]!="send")throw new ReadError("不支持该操作。");
        object result;
        try {result=await forum.Interact(draft,()=>allowed()&&DateTime.UtcNow<deadline).ConfigureAwait(false);}
        catch(ReadError){throw;}
        catch(Exception){throw new ReadError("无法确认是否已提交，请先核对论坛内容，勿自动重发。");}
        try {
            BeginInvoke(new Action(()=>{
                if(active==forum)browser.CoreWebView2.PostWebMessageAsJson(Json.Write(new{published=draft.S("kind")}));
            }));
        } catch(InvalidOperationException) {}
        return new {sent=true,kind=draft.S("kind"),targetPostId=draft.N("postId"),result};
    }
}
