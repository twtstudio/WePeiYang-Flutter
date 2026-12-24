using System;
using System.IO;
using System.Drawing;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.Web.WebView2.Core;
using Map=System.Collections.Generic.Dictionary<string,object>;
partial class Forum {
    internal void SetTestSchool(string value){schoolNumber=value;}
}
sealed partial class Reader {
    int passwordCalls;
    bool longSearch,failedOnce;
    bool profileWalk;
    int firstProfilePage,initialHistoryReads;
    bool scrolling;
    readonly System.Collections.Generic.List<int> requestedPages=new System.Collections.Generic.List<int>();
    readonly System.Collections.Generic.List<int> commentPages=new System.Collections.Generic.List<int>();
    readonly System.Collections.Generic.List<int> replyPages=new System.Collections.Generic.List<int>();
    readonly System.Collections.Generic.List<int> searchPages=new System.Collections.Generic.List<int>();
    string failure="";
    Task<Map> MockSignIn(System.Net.Http.HttpRequestMessage req){
        var u=req.RequestUri;
        if(u.AbsolutePath=="/api/auth/common"){
            passwordCalls++;
            return Task.FromResult(Json.Read<Map>("{\"error_code\":0,\"result\":{\"token\":\"offline-test-key\",\"userNumber\":\"sample-id\"}}"));
        }
        if(u.AbsolutePath=="/api/v1/f/auth/token"){
            if(failure=="network")throw new System.Net.Http.HttpRequestException();
            if(failure=="expired")return Task.FromResult(new Map{{"code",401}});
            if(u.Query!="?token=offline-test-key")throw new Exception("Invalid saved test key");
            return Task.FromResult(Json.Read<Map>("{\"code\":200,\"data\":{\"token\":\"forum-test-key\"}}"));
        }
        var query=System.Web.HttpUtility.ParseQueryString(u.Query);
        if(u.AbsolutePath=="/api/v1/f/floor/replys"&&query["floor_id"]=="51027"){
            var extra=new System.Collections.Generic.List<Map>();
            for(int i=0;i<8;i++)extra.Add(new Map{{"id",71001+i},{"content","后续楼层"}});
            return Task.Delay(450).ContinueWith(t=>new Map{{"code",200},{"data",new Map{{"list",extra}}}});
        }
        bool thread=u.AbsolutePath=="/api/v1/f/floor/replys"&&query["floor_id"]=="51001";
        if(thread||(u.AbsolutePath=="/api/v1/f/floors"&&query["post_id"]=="91800")){
            int page=int.Parse(query["page"])+(thread?1:0);
            var rows=new System.Collections.Generic.List<Map>();
            if(!thread&&query["only_owner"]=="1"){
                rows.Add(new Map{{"id",89001},{"content","楼主"}});
            }else if(!thread&&query["order"]!="0"){
                rows.Add(new Map{{"id",89002},{"content","其他排序"}});
            }else{
                var log=thread?replyPages:commentPages;
                log.Add(page);
                if(page==6&&log.Count==6)throw new System.Net.Http.HttpRequestException();
                int start=((thread?page:Math.Min(8,page))-1)*10;
                for(int i=start;i<start+10&&(!thread||i<86);i++){
                    var row=new Map{{"id",(thread?61001:51001)+i},{"content",thread?"嵌套回复":"滚动评论 "+i}};
                    if(!thread&&i==0){
                        row["sub_floor_cnt"]=86;
                        row["sub_floors"]=new[]{new Map{{"id",61001},{"content","嵌套回复"}}};
                    }
                    if(!thread&&i==26)row["sub_floor_cnt"]=8;
                    rows.Add(row);
                }
            }
            return Task.FromResult(new Map{{"code",200},{"data",new Map{{"list",rows},{"total",1}}}});
        }
        if(scrolling&&u.AbsolutePath=="/api/v1/f/posts"&&query["type"]=="0"){
            int page=int.Parse(query["page"]);
            requestedPages.Add(page);
            if(page==6&&requestedPages.Count==6)throw new System.Net.Http.HttpRequestException();
            var rows=new System.Collections.Generic.List<Map>();
            rows.Add(Examples.Response("post?id=8001").Obj("post"));
            for(int n=1;n<10;n++){
                var p=Examples.Response("post?id=8002").Obj("post");
                p["id"]=90000+Math.Min(8,page)*10+n;
                p["nickname"]="滚动测试";p["title"]="第 "+page+" 页 · "+n;
                rows.Add(p);
            }
            return Task.FromResult(new Map{{"code",200},{"data",new Map{{"list",rows},{"total",10}}}});
        }
        // The home board can prefetch at the same time. Only the chronological
        // all-board walk belongs to the profile in this fixture.
        if(profileWalk && u.AbsolutePath=="/api/v1/f/posts"&&query["type"]=="0"&&query["search_mode"]=="0"){
            int n=int.Parse(query["page"]);if(firstProfilePage==0)firstProfilePage=n;
            var p=Examples.Response("post?id=8002").Obj("post");
            p["nickname"]="主页进度测试";p["id"]=72000+n;
            return Task.FromResult(new Map{{"code",200},{"data",new Map{{"list",n<=30?new[]{p}:new Map[0]},{"total",1}}}});
        }
        if(longSearch && u.AbsolutePath=="/api/v1/f/posts"&&query["type"]=="0"){
            var rows=new System.Collections.Generic.List<Map>();
            if(query["content"]==""&&query["search_mode"]=="0"){
                int page=int.Parse(query["page"]);
                if(page==1)initialHistoryReads++;
                if(page==3&&!failedOnce){failedOnce=true;throw new System.Net.Http.HttpRequestException();}
                if(page>5)throw new Exception("Repeated history not stopped");
                for(int i=0;i<8;i++)rows.Add(new Map{{"id",9000+Math.Min(page,4)*10+i},{"type",2},{"title","普通帖子"},{"comment_count",2}});
            }
            return Task.FromResult(new Map{{"code",200},{"data",new Map{{"list",rows},{"total",rows.Count}}}});
        }
        if(longSearch && u.AbsolutePath=="/api/v1/f/floors"){
            int pid=int.Parse(query["post_id"]);
            var row=new Map{{"id",pid*10},{"content","连续测试"}};
            if(pid==9047){
                row["sub_floor_cnt"]=1;
                row["sub_floors"]=new[]{new Map{{"id",pid*10+2},{"content","连续测试尾页"}}};
            }
            return Task.FromResult(new Map{{"code",200},{"data",new Map{{"list",new[]{row,new Map{{"id",pid*10+1},{"content","连续测试二"}}}}}}});
        }
        if(u.AbsolutePath=="/api/v1/f/posts" && (query["content"]=="期末练习"||query["content"]=="续查练习")){
            int page=int.Parse(query["page"]);
            int count=query["content"]=="期末练习"?31:91;
            // The separate discussion scanner requests the same term with mode 0.
            if(count==91&&query["search_mode"]=="1"){
                searchPages.Add(page);
                if(page==6&&searchPages.Count==1)throw new System.Net.Http.HttpRequestException();
            }
            var list=new System.Collections.Generic.List<Map>();
            for(int i=(page-1)*10;i<Math.Min(count,page*10);i++){
                var row=Examples.Response("post?id=8002").Obj("post");
                row["id"]=8100-i;row["title"]=query["content"]+" "+(i+1);
                row["created_at"]=new DateTime(2026,10,31).AddDays(-i).ToString("s");
                row["like_count"]=i;
                list.Add(row);
            }
            return Task.FromResult(new Map{{"code",200},{"data",new Map{{"total",count},{"list",list}}}});
        }
        if(u.AbsolutePath=="/api/v1/f/post" && int.Parse(query["id"])>8060){
            var data=Examples.Response("post?id=8002");data.Obj("post")["id"]=int.Parse(query["id"]);
            return Task.FromResult(new Map{{"code",200},{"data",data}});
        }
        return Task.FromResult(new Map{{"code",200},{"data",Examples.Response(u.PathAndQuery.Substring("/api/v1/f/".Length))}});
    }
    async Task SeedSession(){
        await Until("!signingIn && !$('#signin').hidden && !$('#remember').checked");
        await Screenshot("login");
        await Js("$('#account').value='test';$('#password').value='local-password';$('#remember').click();$('#consent').click();$('#signin').requestSubmit()");
        await Until("remembered && sharing && me?.school==='sample-id' && suggest");
        await Js("$('#go-ai').click();$('#allowPublishing').click()");
        await Until("!!$('#confirmPublishing')");
        await Screenshot("publish-permission");
        await Js("$('#confirmPublishing').click()");
        await Until("publishing");
        if(grant==null)throw new Exception("Mock grant not enabled");
        var data=SessionStore.Load();
        if(passwordCalls!=1 || data.Count!=3 || !Object.Equals(data.At("share"),true) || data.S("auth")!="offline-test-key" ||
            System.Text.Encoding.UTF8.GetString(File.ReadAllBytes(SessionStore.FileName)).Contains("offline-test-key"))
            throw new Exception("Saved session mismatch");
        await CheckResume(true);
    }
    async Task CheckResume(bool seed){
        var a=active.archive=new Forum.Archive("progress-test.sqlite");
        a.Control("pause");
        await Js("if(sheet.open)sheet.close();refreshLibrary()");
        await Until("library?.ready");
        if(seed)await Js("startQuery('续查练习');document.querySelector('[data-order=active]').click()");
        else{
            await Js("savedSearches()");
            await Until("sheet.open && document.querySelectorAll('.savedTrack').length===3");
            await Screenshot("resume-menu");
            await Js("Array.from(document.querySelectorAll('.savedTrack')).find(b=>b.textContent.includes('续查练习')).click()");
        }
        await Until("query?.page===5 && query.items.size===50 && query.talk && $('#more').hidden && $('#nextBatch').hidden");
        if(seed&&String.Join(",",searchPages)!="1,2,3,4,5")throw new Exception("Wrong initial search pages "+String.Join(",",searchPages));
        if(!seed){
            await Until("query.resumed && query.items.get(8100).local");
            await Js("feed.scrollTop=300");
            await Task.Delay(400);
            if(searchPages.Count!=0)throw new Exception("Resumed search fetched too soon");
            await Js("feed.scrollTop=feed.scrollHeight-feed.clientHeight*3;for(let i=0;i<12;i++)feed.dispatchEvent(new Event('scroll'))");
            await Until("query.retry && !$('#more').hidden && query.page===5 && query.items.size===50");
            await Js("$('#more').click();$('#more').click()");
            await Until("query.page===8 && query.items.size===80 && $('#more').hidden");
            await Js("$('#stopSearch').click();feed.scrollTop=feed.scrollHeight");
            await Task.Delay(400);
            await Until("query.stop && query.page===8 && !$('#nextBatch').hidden");
            await Js("$('#nextBatch').click()");
            await Until("query.page===10 && query.items.size===91 && $('#nextBatch').hidden && $('#list').childElementCount===91");
            if(String.Join(",",searchPages)!="6,6,7,8,9,10")throw new Exception("Wrong search pages "+String.Join(",",searchPages));
        }
        longSearch=true;failedOnce=true;initialHistoryReads=0;
        await Js("startQuery('连续测试')");
        if(seed){
            await Until("query.talk?.steps>=6 && query.talk.results.size>0");
            await Js("$('#talkNext').click()");
            await Until("query.talk.pause && !query.talk.running");
            File.WriteAllText("saved-scan",await Js("[query.talk.steps,query.talk.results.size,query.talk.scanned]"));
        }else{
            await Until("query.resumed && query.talk?.pause && query.talk.results.size>0 && !query.talk.running");
            if(File.ReadAllText("saved-scan")!=await Js("[query.talk.steps,query.talk.results.size,query.talk.scanned]"))throw new Exception("Lost scan checkpoint");
            await Screenshot("continued-search");
            await Js("$('#talkNext').click()");
            await Until("query.talk.done && query.talk.results.size===65 && query.talk.listed===32 && query.talk.repeated===1");
            if(initialHistoryReads!=0)throw new Exception("History started over");
            await Js("$('#restartSearch').click()");
            await Until("query.talk?.running && query.talk.steps>0 && query.talk.steps<20");
            if(initialHistoryReads!=1)throw new Exception("Explicit restart failed");
        }
        longSearch=false;failedOnce=false;
        await Js("$('#leaveSearch').click()");
        await Until("!query && current?.id===8001");
        profileWalk=true;firstProfilePage=0;
        await Js("visitPages.clear()");
        if(seed)await Js("openVisit({author:'主页进度测试'})");
        else{
            await Js("savedSearches()");
            await Until("sheet.open && !!$('.savedTrack')");
            await Js("Array.from(document.querySelectorAll('.savedTrack')).find(b=>b.textContent.includes('主页进度测试')).click()");
        }
        if(seed){
            await Until("visiting?.page>=2");
            await Js("$('#visitToggle').click()");
            await Until("visiting.paused");
            File.WriteAllText("saved-visit",await Js("visiting.page"));
        }else{
            await Until("visiting?.resumed && visiting.paused && visiting.posts.size===visiting.page && visiting.posts.has(72001)");
            int page=int.Parse(File.ReadAllText("saved-visit"));
            if(firstProfilePage!=0 || int.Parse(await Js("visiting.page"))!=page)throw new Exception("Profile pause lost");
            await Screenshot("continued-profile");
            await Js("$('#visitToggle').click()");
            await Until("visiting.page>"+page);
            if(firstProfilePage!=page+1)throw new Exception("Profile started over");
        }
        await Js("dismissVisit()");
        await active.Progress(new Map{{"action","load"},{"kind","posts"},{"key","barrier"}});
        if(!seed){
            await active.Progress(new Map{{"action","clear"}});
            if(a.LatestPosts("续查练习")!="")throw new Exception("Checkpoint clear");
            await Js("stopLibrary();resetVisits();recent=[]");
            active.archive=null;a.Dispose();profileWalk=false;
            await Js("openFeed('list',2)");
            await Until("current?.id===8001");
        }
    }
    async Task CheckScrolling(){
        scrolling=true;
        await Js("openFeed('list',0)");
        await Until("postBuffers.get(feed)?.page===5 && $('#list').childElementCount===46 && $('#more').hidden");
        await Js("feed.scrollTop=300");
        await Task.Delay(350);
        if(requestedPages.Count!=5)throw new Exception("Speculative loading did not stop at five pages");
        await Js("feed.scrollTop=feed.scrollHeight-feed.clientHeight*3;for(let i=0;i<15;i++)feed.dispatchEvent(new Event('scroll'))");
        await Until("postBuffers.get(feed).failed && !$('#more').hidden && feed.scrollTop+feed.clientHeight<feed.scrollHeight");
        await Js("$('#more').click();$('#more').click()");
        await Until("postBuffers.get(feed).page===8 && $('#more').hidden && $('#list').childElementCount===73");
        await Js("feed.scrollTop=feed.scrollHeight");
        await Until("postBuffers.get(feed).ended && $('#more').hidden && $('#list').childElementCount===73");
        if(String.Join(",",requestedPages)!="1,2,3,4,5,6,6,7,8,9")throw new Exception("Unexpected paging order");
        await Js("$('#latest').click()");
        await Until("postBuffers.get(feed)?.page===1");
        await Js("sort=1;openFeed('list',2)");
        await Until("current?.id===8001 && postBuffers.get(feed)?.ended");
        if(requestedPages.Count!=11)throw new Exception("Old feed kept loading");
        scrolling=false;
    }
    async Task CheckCommentScrolling(){
        await Js("show({id:91800})");
        await Until("current?.id===91800 && comments.length===50 && $('#nextComments').hidden && comments[0].replies.length===50 && !$('.replies+.more:not([hidden])')");
        await Task.Delay(300);
        if(replyPages.Count!=5||commentPages.Count!=5)throw new Exception("Premature discussion paging");
        await Until("comments[26].replies.length===0 && !detail.innerText.includes('查看全部')");
        await Js("detail.scrollTop+=$('.replies').getBoundingClientRect().bottom-detail.getBoundingClientRect().top-detail.clientHeight*2;for(let i=0;i<15;i++)detail.dispatchEvent(new Event('scroll'))");
        await Until("comments[0].replies.length===50 && !$('.replies+.more').hidden && $('.replies+.more').textContent.includes('重试')");
        await Js("$('.replies+.more').click();$('.replies+.more').click()");
        await Until("comments[0].replies.length===80 && $('.replies+.more').hidden");
        await Js("detail.scrollTop+=$('.replies').getBoundingClientRect().bottom-detail.getBoundingClientRect().top-detail.clientHeight*2");
        await Until("comments[0].replies.length===86 && !$('#floors>.comment:first-child .more') && document.querySelectorAll('.replies .comment').length===86");
        if(String.Join(",",replyPages)!="1,2,3,4,5,6,6,7,8,9")throw new Exception("Unexpected reply page sequence");
        await Js("$('#floors').children[26].scrollIntoView({block:'center'})");
        await Until("$('#floors').children[26].querySelector('.replies[aria-busy=true]') && comments[26].replies.length===0");
        await Js("$('#floors').children[31].scrollIntoView({block:'center'});window.anchorY=$('#floors').children[31].getBoundingClientRect().top");
        await Until("comments[26].replies.length===8");
        await Task.Delay(200);
        var drift=await Js("Math.abs($('#floors').children[31].getBoundingClientRect().top-anchorY)");
        if(Double.Parse(drift,System.Globalization.CultureInfo.InvariantCulture)>=2)throw new Exception("Reading position changed "+drift);
        await Js("detail.scrollTop=detail.scrollHeight-detail.clientHeight*3;for(let i=0;i<15;i++)detail.dispatchEvent(new Event('scroll'))");
        await Until("!$('#nextComments').hidden && $('#nextComments').textContent.includes('重试') && comments.length===50 && detail.scrollTop+detail.clientHeight<detail.scrollHeight");
        await Js("$('#nextComments').click();$('#nextComments').click()");
        await Until("comments.length===80 && $('#nextComments').hidden");
        await Js("detail.scrollTop=detail.scrollHeight");
        await Until("$('#nextComments').pager.ended && $('#nextComments').hidden && $('#floors').childElementCount===80");
        if(String.Join(",",commentPages)!="1,2,3,4,5,6,6,7,8,9")throw new Exception("Unexpected comment page sequence");
        await Js("$('#chrono').click();$('#owner').click()");
        await Until("owner && order===1 && comments.length===1 && comments[0].id===89001");
        await Js("$('#owner').click();$('#chrono').click()");
        await Until("!owner && order===0 && comments.length===10");
        await Js("show({id:8001})");
        await Until("current?.id===8001 && comments.length===2 && $('#nextComments').pager.ended");
        await Task.Delay(350);
        if(commentPages.Count!=11)throw new Exception("Old comments kept loading");
    }
    async Task CheckSession(){
        await Until("remembered && sharing && !demo && me?.school==='sample-id' && suggest && $('.item')");
        if(passwordCalls!=0||!shared||grant!=null||!(await ReadLocal(new[]{"tabs"})).Contains("\"ok\":true"))throw new Exception("Restored access mismatch");
        await CheckResume(false);
        await CheckScrolling();
        await CheckCommentScrolling();
        await Js("startQuery('期末练习')");
        await Until("query.pages===4 && query.items.size>=10 && $('#more').hidden && $('#qPage').max==='4'");
        await Until("query.items.size===31 && query.page===4 && $('#more').hidden && $('#nextBatch').hidden");
        await Js("$('#qPage').value='4';$('#jumpPage').requestSubmit()");
        await Until("query.items.size===1 && query.page===4 && current?.id===8070");
        await Js("$('#filtersBtn').click();$('#qWhen').value='custom';$('#qWhen').onchange();$('#qFrom').value='2026-10-04';$('#qUntil').value='2026-10-08';$('#filters').requestSubmit()");
        await Until("query.items.size===5 && query.page===3 && query.scanned===10 && current?.id===8073 && $('#more').hidden");
        await Js("document.querySelector('[data-order=new]').click()");
        await Until("query.items.size===5 && current?.id===8077 && $('#list .item').dataset.id==='8077'");
        await Js("$('#list .item .avatar').click()");
        await Until("visitor.open && visiting.posts.size>=31 && current.id===8077 && visiting.end");
        await Js("$('#visitPopular').click()");
        await Until("visiting.posts.get(+$('.visitPost').dataset.id).likes===Math.max(...Array.from(visiting.posts.values(),p=>p.likes)) && !$('#visitMore').hidden");
        await Js("$('#visitScroll').scrollTop=$('#visitScroll').scrollHeight");
        await Until("$('#visitMore').hidden && document.querySelectorAll('.visitPost').length===visiting.posts.size");
        await Js("$('#visitNew').click()");
        await Until("$('#visitMore').hidden && document.querySelectorAll('.visitPost').length===visiting.posts.size && time(visiting.posts.get(+$('.visitPost').dataset.id))===Array.from(visiting.posts.values(),time).sort().pop()");
        await Js("$('#visitBack').click()");
        await Until("!visitor.open && current.id===8077 && query.items.size===5");
        await Js("$('#leaveSearch').click()");
        await Until("!query && current?.id===8001");
        longSearch=true;
        await Js("startQuery('连续测试')");
        await Until("query.talk?.steps>3");
        await Js("$('#talkNext').click()");
        await Until("!query.talk.running && $('#talkNext').textContent==='恢复'");
        var paused=await Js("query.talk.steps");
        await Task.Delay(200);
        if(paused!=await Js("query.talk.steps"))throw new Exception("Did not pause");
        await Js("$('#talkNext').click()");
        await Until("query.talk.failures===1 && query.talk.running");
        await Until("query.talk.done && query.talk.repeated===1 && query.talk.listed===32 && query.talk.results.size===65 && query.talk.steps>32");
        await Js("document.querySelector('[data-scope=comments]').click()");
        await Until("document.querySelectorAll('.talkCard').length===50");
        await Js("window.firstTalk=$('.talkCard');feed.scrollTop=feed.scrollHeight-feed.clientHeight*3");
        await Until("document.querySelectorAll('.talkCard').length===64 && $('.talkCard')===firstTalk && feed.scrollTop>0");
        await Js("document.querySelector('[data-scope=replies]').click()");
        await Until("$('.talkCard')?.dataset.hit==='90472'");
        await Js("$('#talkNext').click()");
        await Until("query.talk.running && query.talk.steps>2");
        await Js("$('#talkStop').click()");
        await Until("!query.talk.running && query.talk.stopped && $('#talkNext').textContent==='重新查找'");
        longSearch=false;
        await Js("startQuery('@一只白鹭')");
        await Until("query.talk?.done && query.talk.results.size===2 && !query.items.size && $('.talkCard')?.dataset.hit==='34'");
        await Js("document.querySelector('[data-scope=comments]').click()");
        await Until("$('.talkCard')?.dataset.hit==='31'");
        await Js("document.querySelector('[data-scope=posts]').click();startQuery('@晚风来信')");
        await Until("query.talk?.done && query.items.size===1 && $('#list .item')?.dataset.id==='8002' && query.talk.results.size===0");
        await Screenshot("author");
        await CheckArchiveWindow();
        await Js("$('#leaveSearch').click()");
        await Until("!query && current?.id===8001");
        await Js("$('#go-ai').click()");
        await Until("$('#keepSession')?.getAttribute('aria-checked')==='true' && $('#share').getAttribute('aria-checked')==='true'");
        await Screenshot("remember");
        await Js("$('#share').click()");
        await Until("remembered && !sharing && $('#share').getAttribute('aria-checked')==='false'");
        if(shared || !Object.Equals(SessionStore.Load().At("share"),false) || (await ReadLocal(new[]{"tabs"})).Contains("\"ok\":true"))
            throw new Exception("Revocation did not persist");
        var restored=new Forum(false){TestSend=MockSignIn};
        if(!await restored.Restore() || restored.SavedSharing!=false)throw new Exception("Revoked access restored");
        restored.Close();
        await Js("$('#share').click()");
        await Until("remembered && sharing");
        if(!Object.Equals(SessionStore.Load().At("share"),true))throw new Exception("Setting did not persist");
        await Js("$('#keepSession').click()");
        await Until("!remembered && sharing && !main.hidden");
        if(File.Exists(SessionStore.FileName))throw new Exception("Turn off remember");
        await Js("$('#keepSession').click()");
        await Until("remembered");
        if(!Object.Equals(SessionStore.Load().At("share"),true))throw new Exception("Turn on remember");
        await Js("$('#exit').click()");
        await Until("!$('#welcome').hidden && !remembered");
        if(File.Exists(SessionStore.FileName))throw new Exception("Logout did not forget");
        if(shared || (await ReadLocal(new[]{"tabs"})).Contains("\"ok\":true"))throw new Exception("Permission survived logout");
        SessionStore.Save("offline-test-key","sample-id",true);
        failure="network";
        await Js("login(false,true)");
        await Until("!signingIn && !$('#recovery').hidden");
        if(!File.Exists(SessionStore.FileName)||active!=null||shared)throw new Exception("Unsafe state during outage");
        failure="expired";
        await Js("$('#retryLogin').click()");
        await Until("!signingIn && $('#recovery').hidden && $('#error').textContent.includes('失效')");
        if(File.Exists(SessionStore.FileName)||active!=null||shared)throw new Exception("Expired session");
        File.WriteAllText(SessionStore.FileName,"corrupt");
        await Js("login(false,true)");
        await Until("!signingIn && !$('#welcome').hidden");
        if(File.Exists(SessionStore.FileName)||active!=null)throw new Exception("Damaged session");
        failure="";
        await Js("$('#account').value='test';$('#password').value='local-password';$('#signin').requestSubmit()");
        await Until("!remembered && !sharing && me && suggest && !main.hidden");
        if(File.Exists(SessionStore.FileName))throw new Exception("Saved without consent");
        await Js("$('#go-ai').click();$('#share').click()");
        await Until("sharing && !remembered");
        if(File.Exists(SessionStore.FileName))throw new Exception("Temporary permission persisted");
        await Js("$('#exit').click()");
        await Until("!$('#welcome').hidden");
    }
    async Task<string> Js(string s) { return await browser.CoreWebView2.ExecuteScriptAsync(s); }
    async Task Until(string test) {
        for(int i=0;i<70;i++) {
            if(await Js("!!("+test+")")=="true") return;
            await Task.Delay(100);
        }
        throw new Exception("Timeout "+test+" "+await Js("schoolWarning+' '+document.body.innerText.slice(0,420)"));
    }
    async Task Screenshot(string name) {
        await Task.Delay(360);
        using(var fs=File.Create(name+".png"))
            await browser.CoreWebView2.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png,fs);
    }
    bool badGrade,needsLogin,schoolSmoke,expireDuringSync;
    int renewalPages;
    async Task CheckSchoolRemember(bool seed){
        active.SetTestSchool("mock-persistence");
        if(seed)active.SchoolCache(null,true);
        var result=Json.Read<Map>(Json.Write(await School(active,seed?"connect":"auto")));
        if(!Object.Equals(result.At("enabled"),true)||result.At("session")!=null||Json.Write(result).Contains("qa-only-"))
            throw new Exception("Private login data in UI response");
        if(active.SchoolCache().Items("session").Count()!=2)throw new Exception("School login state missing");
        active.SetTestSchool("mock-isolated");
        if(active.SchoolCache().Count!=0)throw new Exception("School login crossed accounts");
        if(!seed){
            active.SetTestSchool("mock-persistence");
            await School(active,"forgetLogin");
            var cached=active.SchoolCache();
            if(cached.At("session")!=null||cached.Obj("data").At("grades")==null||!Object.Equals(cached.At("remember"),false))
                throw new Exception("Revoking saved login failed");
            await School(active,"clear");
        }
    }
    async Task CheckRestore(CoreWebView2CookieManager manager,Map saved){
        if(Array.IndexOf(Environment.GetCommandLineArgs(),"--login-seed")>=0){
            foreach(string name in new[]{"CASTGC","JSESSIONID","unrelated"}){
                var fake=manager.CreateCookie(name,"qa-only-"+name,name=="CASTGC"?"sso.tju.edu.cn":"classes.tju.edu.cn",name=="CASTGC"?"/cas":"/eams");
                fake.IsSecure=true;fake.IsHttpOnly=true;manager.AddOrUpdateCookie(fake);
            }
        }
        if(Array.IndexOf(Environment.GetCommandLineArgs(),"--login-check")<0)return;
        manager.DeleteAllCookies();
        await RestoreSchoolSession(manager,saved);
        foreach(var page in SessionPages){
            var cookies=await manager.GetCookiesAsync(page);
            if(cookies.Count!=1||!cookies[0].IsSession||!cookies[0].IsHttpOnly||!cookies[0].IsSecure||
               cookies[0].Value!="qa-only-"+cookies[0].Name)throw new Exception("Session restoration failed");
        }
    }
    void MockSchool(CoreWebView2 core,CoreWebView2Environment env,string blank){
        core.AddWebResourceRequestedFilter("*",CoreWebView2WebResourceContext.All);
        core.WebResourceRequested+=(s,e)=>{
            if(e.Request.Uri==blank)return;
            var url=new Uri(e.Request.Uri);string html="";
            if(e.Request.Uri==Campus.Link("schedule"))renewalPages++;
            if(expireDuringSync&&url.AbsolutePath.EndsWith("/dataQuery.action")){
                expireDuringSync=false;
                e.Response=env.CreateWebResourceResponse(null,401,"Expired","");return;
            }
            if(needsLogin&&url.Host=="classes.tju.edu.cn"){
                e.Response=env.CreateWebResourceResponse(null,302,"Found","Location: https://sso.tju.edu.cn/cas/login");return;
            }
            switch(Path.GetFileName(url.AbsolutePath)){
                case "dataQuery.action":
                    html="{id:31,schoolYear:\"2026-2027\",name:\"1\",beginOn:\"2026-08-31\"}";break;
                case "courseTableForStd!innerIndex.action":html="form.addInput(\"ids\",\"415\")";break;
                case "courseTableForStd!courseTable.action":
                    html="<script>var teachers = [];var actTeachers = [{name:\"示例教师\"}];var activity = new TaskActivity(\"1\",\"同步示例\",\"2\",\"示例教室\",\"0000000000000000011\");index =1*unitCount+2;index =1*unitCount+3;fillTable();</script>";break;
                case "person!historyCourseGrade.action":
                    html=badGrade?"就差一个评教的距离啦":"<table><tr><th>总计</th><th>1</th><th>3</th><th>3.7</th><th>92</th></tr></table><table><thead><tr><th>学年学期</th><th>课程名称</th><th>学分</th><th>最终</th><th>绩点</th></tr></thead><tbody><tr><td>2026-2027 1</td><td>示例课程</td><td>3</td><td>92</td><td>3.7</td></tr></tbody></table>";break;
                case "stdExamTable!examTable.action":
                    html="<table><thead><tr><th>考试安排</th></tr></thead><tbody><tr><td>1</td><td>模拟课</td><td>期末</td><td>2027-01-10</td><td></td><td>09:00</td><td>示例考场</td><td>12</td><td>正常</td></tr></tbody></table>";break;
                default:html="<p>mock</p>";break;
            }
            e.Response=env.CreateWebResourceResponse(new MemoryStream(System.Text.Encoding.UTF8.GetBytes(html)),200,"OK","Content-Type: text/html; charset=utf-8\r\nCache-Control: no-store");
        };
    }
    async Task CheckSchool(){
        active.SetTestSchool("school-mock");active.SchoolCache(null,true);
        await Js("updateSchool('connect')");
        await Until("!schoolPending && schoolBound && schoolData.schedule?.items.length===2 && schoolData.exams?.length===1 && schoolData.grades?.gpa==='3.7'");
        await Until("$('.fromSchool')?.textContent.includes('示例教室') && schoolData.schedule.items[0].date==='2026-12-22'");
        await Js(@"(()=>{
            const names=['离散数学','环境与可持续发展','体育选修','写作与沟通','大学物理','工程制图','数值分析','数据结构','图论','公共艺术','电子技术基础','通识教育','科学史'];
            const fake=names.map((name,i)=>({name,type:i%2?'专业基础课':'通识选修课',score:i===11?'P':String(72+i*7%27),gpa:String(2.6+i%4*.4),credit:String(1+i%4),term:'2025-2026 2'}));
            schoolData.grades.items=[...fake.map(c=>({...c,term:'2025-2026 1',gpa:'2.9'})),...fake];
            const courses=schoolData.schedule.items;
            for(const [i,[d,start]] of [[0,1],[1,1],[2,1],[4,1],[0,3],[3,3],[0,5],[1,5],[2,5],[2,7]].entries())
             courses.push({name:names[i],date:dayKey(dayShift(monday(new Date()),d)),teacher:'示例教师',start,end:start+1,room:'教学楼 '+(301+i)});
            redrawSchool();document.querySelector('[title=上一周]').click()
        })()");
        await Until("$('.weekHours').textContent.includes('24') && weekImage(monday(new Date()),schoolData.schedule.items).startsWith('iVBOR')");
        await Until("!$('#toast').textContent");
        await Screenshot("auto-week");
        var wide=ClientSize;
        ClientSize=new Size(428,920);
        await Until("other.clientWidth<500 && other.scrollWidth===other.clientWidth");
        await Screenshot("mobile-week");
        ClientSize=wide;
        await Js("$('.campusBack').click();document.querySelector('[data-service=grades]').click()");
        await Until("$('.scoreRadar') && document.querySelectorAll('.gradeCard').length===13 && $('.gradeTotals').textContent.includes('3.7')");
        await Screenshot("auto-grades");
        await Js("$('.trendPoint').click();$('.gpaStats button').click();$('.gradeOrder').click()");
        await Until("$('.gradeOrder b').textContent==='SCORE' && $('.termSelect').value==='2025-2026 1' && $('.trendPoint').classList.contains('chosen')");
        ClientSize=new Size(428,920);
        await Until("other.clientWidth<500 && other.scrollWidth===other.clientWidth");
        await Screenshot("mobile-grades");
        await Js("$('.gradeOrder').scrollIntoView({block:'start'})");
        await Screenshot("mobile-cards");
        ClientSize=wide;
        expireDuringSync=true;renewalPages=0;
        await Js("updateSchool('auto')");
        await Until("!schoolPending && !schoolWarning && schoolData.grades.gpa==='3.7'");
        if(renewalPages!=2)throw new Exception("Expected one SSO renewal, got "+renewalPages);
        badGrade=true;
        await Js("updateSchool('auto')");
        await Until("!schoolPending && schoolWarning.includes('评教') && schoolData.grades.gpa==='3.7'");
        badGrade=false;needsLogin=true;
        await Js("updateSchool('auto')");
        await Until("!schoolPending && schoolWarning.includes('登录') && schoolData.grades.gpa==='3.7'");
        needsLogin=false;
        await Js("stopAcademics();updateSchool('status')");
        await Until("schoolBound && !schoolPending && schoolData.exams?.length===1");
        await Js("$('.campusBack').click();document.querySelector('[data-panel=exams]').click()");
        await Until("$('.examList')?.textContent.includes('示例考场')");
        // Only enable the settings UI for this test. The native owner stays an offline mock.
        await Js("demo=false;try{$('.schoolManage').click()}finally{demo=true}");
        await Until("$('.schoolRemember')?.getAttribute('aria-checked')==='true'");
        await Js("$('.schoolRemember').click();$('#actions .danger').click()");
        await Until("!schoolRemember && !schoolPending && $('.examList') && !sheet.open");
        await Js("updateSchool('clear')");
        await Until("!schoolPending && !schoolBound && !$('.examList')");
        if(active.SchoolCache().Count!=0)throw new Exception("School cache not cleared");
        await Js("$('.coursePreview').click()");
        await Until("$('.weekGrid') && !$('.fromSchool')");
    }
    async Task CheckCampus(){
        var saved=new Forum(false);
        saved.SetTestSchool("sandbox-campus");
        saved.Courses(new Map{{"courses",new[]{new Map{{"name","本地课程"}}}}});
        var reopened=new Forum(false);
        reopened.SetTestSchool("sandbox-campus");
        if(!Json.Write(reopened.Courses(new Map())).Contains("本地课程"))throw new Exception("Local courses lost");
        reopened.SetTestSchool("sandbox-campus-other");
        if(Json.Write(reopened.Courses(new Map()))!="[]")throw new Exception("Local courses crossed accounts");
        saved.Close();reopened.Close();
        var original=ClientSize;
        await Js("$('#go-home').click()");
        await Until("mode==='home' && document.querySelectorAll('.campusTool').length===8 && $('.roomBuilding img')?.naturalWidth>0");
        await Screenshot("campus");
        ClientSize=new Size(428,855);
        await Until("other.clientWidth<500 && other.scrollWidth===other.clientWidth");
        await Screenshot("campus-small");
        ClientSize=original;
        await Js("$('.roomBuilding').click()");
        await Until("$('.roomFree') && $('.roomUsed')");
        await Js("document.querySelector('[data-panel=grades]').click();$('.academic button').click()");
        await Until("$('.academic')");
        if(Campus.LastLink!=Campus.Link("grades"))throw new Exception("Grade link");
        await Js("document.querySelector('[data-service=maps]').click()");
        await Until("$('.mapFrame img')?.naturalWidth>500");
        await Js("$('.mapChoices button:last-child').click()");
        await Until("$('.mapFrame img').src.endsWith('second.jpg') && $('.mapFrame img').naturalWidth>500");
        await Js("$('.mapFrame img').click()");
        await Until("$('.mapFrame.large')");
        await Js("$('.campusBack').click();$('.coursePreview').click()");
        await Until("$('.weekGrid') && termWeek(new Date(2026,11,24))==='WEEK 17'");
        await Js("$('.webTable').click();$('.emptySlot').click();$('.lessonForm [name=name]').value='示例课程';$('.lessonForm [name=room]').value='45-B201';$('.lessonForm [name=weeks]').value=2;$('.lessonForm').requestSubmit()");
        await Until("!sheet.open && $('.lesson')?.textContent.includes('45-B201')");
        if(Campus.LastLink!=Campus.Link("schedule"))throw new Exception("Schedule link");
        await Screenshot("schedule");
        ClientSize=new Size(428,855);
        await Until("other.clientWidth<500 && $('.weekScroller').scrollWidth===$('.weekScroller').clientWidth && other.scrollWidth===other.clientWidth");
        ClientSize=original;
        await Js("document.querySelector('[title=下一周]').click()");
        await Until("$('.lesson')?.textContent.includes('示例课程')");
        await Js("$('.lesson').click();$('.lessonForm .danger').click();$('.lessonForm .danger').click()");
        await Until("!sheet.open && !$('.lesson')");
        await CheckSchool();
        await Js("$('.campusBack').click();$('.allPosts').click()");
        await Until("section.key===0 && $('.item')");
        await Js("$('#go-lake').click()");
        await Until("current?.id===8001 && comments.length===2 && section.key===2");
        try{Campus.Link("https://example.org/");throw new Exception("External URL accepted");}catch(ReadError){}
    }
    async void RunChecks(object sender,CoreWebView2NavigationCompletedEventArgs e) {
        try {
            await Until("typeof login==='function'");
            if(Array.IndexOf(Environment.GetCommandLineArgs(),"--check-config")>=0){
                using(var req=new System.Net.Http.HttpRequestMessage(System.Net.Http.HttpMethod.Post,"https://api.twt.edu.cn/api/auth/common")){
                    await PublicConfig.Apply(req);
                    if(!req.Headers.Contains("DOMAIN")||!req.Headers.Contains("ticket"))throw new Exception("Missing client configuration");
                }
                File.WriteAllText("config-ok","ok");Close();return;
            }
            using(var test=new Forum.Archive(":memory:",true)){
                if(!test.paused||test.Next()!=null)throw new Exception("New archives must be opt-in");
            }
            if(Array.IndexOf(Environment.GetCommandLineArgs(),"--login-seed")>=0||Array.IndexOf(Environment.GetCommandLineArgs(),"--login-check")>=0){
                await Until("!signingIn");
                await Js("$('#sample').click()");
                await Until("demo && suggest && current?.id===8001");
                await CheckSchoolRemember(Array.IndexOf(Environment.GetCommandLineArgs(),"--login-seed")>=0);
                File.WriteAllText("remember-ok","ok");Close();return;
            }
            schoolSmoke=Array.IndexOf(Environment.GetCommandLineArgs(),"--school-login-check")>=0;
            if(schoolSmoke||Array.IndexOf(Environment.GetCommandLineArgs(),"--school")>=0){
                await Until("!signingIn");
                await Js("$('#sample').click()");
                await Until("demo && suggest && current?.id===8001");
                if(schoolSmoke){
                    active.SetTestSchool("empty-"+Guid.NewGuid().ToString("N"));
                    try{await School(active,"connect");throw new Exception("Unexpected response");}
                    catch(ReadError err){if(!err.Message.Contains("请登录教务系统"))throw;}
                }else await CheckCampus();
                File.WriteAllText("school-ok","ok");Close();return;
            }
            if(Array.IndexOf(Environment.GetCommandLineArgs(),"--seed")>=0){
                await SeedSession();Close();return;
            }
            await Task.Run(()=>ArchiveChecks.Run());
            await CheckSession();
            await ProtocolChecks.Run();
            await Js("$('#sample').click()");
            await Until("document.querySelectorAll('.item').length===3 && comments.length===2 && suggest");
            await Screenshot("feed");
            await CheckCampus();
            await CheckVisitor();
            await Until("document.fonts.check('16px \"Noto SC\"') && document.querySelector('.tile img').naturalWidth>0");
            await Js("$('.tile').click()");
            await Until("$('#viewer').open && gallery.length===3");
            await Js("$('#viewer').close()");
            await Js("$('.replies').scrollIntoView({block:'center'})");
            await Until("comments[0].replies.length===2 && plain().includes('充电线')");
            await Js("$('#owner').click()");
            await Until("owner && comments.length===0");
            await Js("$('#owner').click();$('#chrono').click()");
            await Until("!owner && order===1 && comments.length===2");
            await Js("$('#fold').click()");
            await Until("$('.pinned').hidden");
            await Js("$('.triangle').click()");
            await Until("document.querySelectorAll('.dept button').length===3");
            await Js("$('.dept button:last-child').click()");
            await Until("current?.id===8003 && $('#deptName')");
            await Js("$('#keyword').value='选课';$('#finder').requestSubmit()");
            await Until("document.querySelectorAll('.item').length===1 && current?.id===8002");
            await CheckSearch();
            await Js("$('#keyword').value='#MP8003';$('#finder').requestSubmit()");
            await Until("official.length===1 && current?.id===8003");
            await Js("openFeed('notices',0)");
            await Until("current?.id===7 && plain().includes('公告')");
            await Js("$('#go-my').click()");
            await Until("$('#profile') && $('#sideRows .item')");
            await Screenshot("profile");
            await Js("$('.shortcuts button:last-child').click()");
            await Until("mode==='fav' && document.querySelectorAll('#sideRows .item').length===2");
            await Js("$('#go-my').click()");
            await Until("$('#sideRows .item')");
            await Js("$('.shortcuts button').click()");
            await Until("document.querySelectorAll('.message').length===2");
            await Screenshot("inbox");
            await Js("$('.channels button:last-child').click()");
            await Until("$('#sideRows .notice')");
            await Js("$('.channels button').click()");
            await Until("$('.message')");
            await Js("$('.message').click()");
            await Until("current?.id===8001 && comments.length===2");
            await Js("$('#go-ai').click();$('#exit').click()");
            await Until("!$('#welcome').hidden");
            await Js("$('#consent').click();$('#sample').click()");
            await Until("sharing && comments.length===2 && suggest");
            ClientSize=new Size(428,855);
            await Js("closeDetail()");
            await Screenshot("small");
            await Js("$('.item').click()");
            await Until("comments.length===2");
            await Screenshot("detail");
            await CheckInteractions();
            await Js("$('#back').click();$('#go-ai').click()");
            if(!active.demo||!shared||grant!=null)throw new Exception("Unexpected default grant");
            var draftArgs=new[]{"prepare","comment","8001","草稿"};
            try{await ReadLocal(draftArgs);throw new Exception("Missing write opt-in");}catch(ReadError){}
            await Js("$('#allowPublishing').click()");
            await Until("!publishing && !!$('#confirmPublishing')");
            await Js("$('#confirmPublishing').click()");
            await Until("publishing && $('#allowPublishing')?.getAttribute('aria-checked')==='true'");
            await Screenshot("publishing");
            var ticket=Json.Read<Map>(await ReadLocal(draftArgs)).Obj("data").S("ticket");
            if(ticket=="")throw new Exception("Missing ticket");
            await Js("$('#allowPublishing').click()");
            await Until("!publishing");
            await Js("$('#allowPublishing').click();$('#confirmPublishing').click()");
            await Until("publishing");
            try{await ReadLocal(new[]{"send",ticket});throw new Exception("Revoked draft");}catch(ReadError){}
            ticket=Json.Read<Map>(await ReadLocal(draftArgs)).Obj("data").S("ticket");
            grant.expires=DateTime.UtcNow.AddSeconds(-1);
            try{await ReadLocal(new[]{"send",ticket});throw new Exception("Expired draft");}catch(ReadError){}
            File.WriteAllText("ready","ok");
            for(int i=0;i<600&&!File.Exists("done");i++)await Task.Delay(100);
            await Js("$('#share').click()");
            await Until("!sharing && !publishing && $('#allowPublishing').disabled");
            if(grant!=null)throw new Exception("Publishing survived read revocation");
            if(!(await ReadLocal(new[]{"post","8001"})).Contains("false"))throw new Exception("disabled");
            await Js("$('#exit').click()");
            await Until("!$('#welcome').hidden");
            if(active!=null)throw new Exception("logout");
            File.WriteAllText("passed","ok");
        }catch(Exception ex){File.WriteAllText("qa-error.txt",ex.ToString());}
        Close();
    }
}
static class ProtocolChecks {
    static void Confirm(bool ok){ if(!ok)throw new Exception("Protocol check failed"); }
    public static async Task Run() {
        var f=new Forum(false);int step=0;
        f.TestSend=async req=>{
            var u=req.RequestUri;
            Confirm(u.Scheme=="https");
            switch(++step){
                case 1:
                    Confirm(req.Method.Method=="POST" && u.Host=="api.twt.edu.cn" && u.AbsolutePath=="/api/auth/common" &&
                        req.Headers.Contains("ticket") && req.Headers.Contains("DOMAIN") && (await req.Content.ReadAsStringAsync())=="account=a%2Bb&password=p%26z");
                    return Json.Read<System.Collections.Generic.Dictionary<string,object>>("{\"error_code\":0,\"result\":{\"token\":\"example+A\"}}");
                case 2: case 4:
                    Confirm(u.Host=="qnhd.twt.edu.cn" && u.PathAndQuery=="/api/v1/f/auth/token?token=example%2BA");
                    return Json.Read<System.Collections.Generic.Dictionary<string,object>>("{\"data\":{\"token\":\"demo-key\"}}");
                case 3: case 5:
                    Confirm(req.Method.Method=="GET" && req.Headers.Contains("token") && u.AbsolutePath=="/api/v1/f/posts" &&
                        System.Web.HttpUtility.ParseQueryString(u.Query)["content"]=="课程&复习");
                    if(step==3)return Json.Read<System.Collections.Generic.Dictionary<string,object>>("{\"code\":401}");
                    return Json.Read<System.Collections.Generic.Dictionary<string,object>>("{\"code\":200,\"data\":{\"total\":1,\"list\":[{\"id\":143,\"uid\":12345,\"title\":\"校务\",\"content\":\"<mask>hidden</mask>\",\"image_urls\":[\"example.png\",\"https://example.org/file\"]}]}}");
                default:throw new Exception("Unexpected request");
            }
        };
        await f.Login("a+b","p&z");
        string result=Json.Write(await f.Read(new[]{"search","课程&复习"}));
        Confirm(step==5 && result.Contains("校务") && !result.Contains("hidden") && !result.Contains("uid") && !result.Contains("example.org") && result.Contains("download/origin/example.png"));
        int requests=0;
        f.TestSend=req=>{
            requests++;
            var q=System.Web.HttpUtility.ParseQueryString(req.RequestUri.Query);
            Confirm(q["type"]=="3" && q["page"]=="1" && q["search_mode"]=="0");
            Confirm(!q["content"].Contains("-排除"));
            return Task.FromResult(Json.Read<Map>("{\"code\":200,\"data\":{\"total\":31,\"list\":[{\"id\":1,\"type\":3,\"title\":\"C++ 期末\",\"content\":\"概率论\"},{\"id\":2,\"type\":3,\"title\":\"C 期末\",\"content\":\"概率论 排除\"},{\"id\":3,\"type\":3,\"title\":\"C\",\"content\":\"<mask>C++</mask>\"}]}}"));
        };
        foreach(string query in new[]{"C++","概率论 期末 -排除","Ｃ＋＋ | 概率论期末 -排除","\"C++ 期末\""}){
            var data=Json.Read<Map>(Json.Write(await f.Read(new[]{"find",query,"1","0","3"})));
            var found=System.Linq.Enumerable.Single(data.Rows("items"));
            Confirm(found.N("id")==1 && data.N("pages")==4 && found.At("look")==null);
        }
        foreach(string invalid in new[]{"-排除","|","a|b|c|d","\"未结束"}){
            try{await f.Read(new[]{"find",invalid});throw new Exception("Bad search");}catch(ReadError){}
        }
        Confirm(requests==5);
        // No post text matches. A preview and its first reply page overlap, and the
        // other hit is on a later reply page. Both must appear exactly once.
        f.TestSend=req=>{
            var uri=req.RequestUri;var q=System.Web.HttpUtility.ParseQueryString(uri.Query);
            var rows=new System.Collections.Generic.List<Map>();
            if(uri.AbsolutePath.EndsWith("/posts")){
                if(q["content"]==""&&q["page"]=="1")
                    for(int i=1;i<=9;i++)rows.Add(new Map{{"id",i},{"type",2},{"title","无关标题"},{"comment_count",1}});
            }else if(uri.AbsolutePath.EndsWith("/floors")){
                int pid=int.Parse(q["post_id"]);
                if(pid==1)rows.Add(Json.Read<Map>("{\"id\":101,\"content\":\"父评论\",\"sub_floor_cnt\":11,\"sub_floors\":[{\"id\":201,\"content\":\"命中预览\"}]}"));
                else rows.Add(new Map{{"id",pid+100},{"content","<mask>命中</mask>"}});
            }else{
                Confirm(uri.AbsolutePath.EndsWith("/floor/replys")&&q["floor_id"]=="101");
                if(q["page"]=="0"){
                    for(int i=201;i<=210;i++)rows.Add(new Map{{"id",i},{"content",i==201?"命中预览":"无关"}});
                }else rows.Add(new Map{{"id",211},{"content","命中尾页"}});
            }
            return Task.FromResult(new Map{{"code",200},{"data",new Map{{"list",rows.ToArray()},{"total",rows.Count}}}});
        };
        Map first=Json.Read<Map>(Json.Write(await f.Read(new[]{"discuss","命中","0"})));
        Confirm(first.S("done")=="False" && first.S("cursor")!="" && first.S("warning")=="");
        Map rest=Json.Read<Map>(Json.Write(await f.Read(new[]{"discuss","命中","0",first.S("cursor")})));
        Confirm(rest.N("posts")==9 && rest.N("scanned")==20 && rest.S("done")=="True");
        var foundIds=new System.Collections.Generic.List<int>();
        foreach(var part in new[]{first,rest})foreach(var hit in part.Rows("items")){
            Confirm(hit.N("rootId")==101 && hit.N("postId")==1 && hit.S("kind")=="reply");
            foundIds.Add(hit.Obj("entry").N("id"));
        }
        Confirm(foundIds.Count==2&&foundIds.Contains(201)&&foundIds.Contains(211));
        // Recreate the discussion object after every request, including between
        // a preview, a page of children and the last nested reply.
        using(var cache=new Forum.Archive(":memory:")){
            f.archive=cache;cache.Control("pause");
            var load=new Map{{"action","load"},{"kind","talk"},{"term","命中"},{"key","0/命中"},{"board",0}};
            string prev="";
            for(int i=0;i<25;i++){
                var checkpoint=Json.Read<Map>(Json.Write(await f.Progress(load)));
                Confirm(checkpoint.N("steps")==i&&checkpoint.S("cursor")!=prev);
                if(checkpoint.S("done")=="True"){Confirm(checkpoint.N("scanned")==20);break;}
                prev=checkpoint.S("cursor");
                await f.Read(new[]{"discuss","命中","0",prev},true);
                Confirm(i<24);
            }
            string k=cache.TrackKey("talk","0/命中");
            var saved=Json.Read<Map>(Json.Write(cache.TrackRows(k,0)));
            var ids=new System.Collections.Generic.List<int>();
            foreach(var item in saved.Rows("rows")){
                Confirm(item.N("rootId")==101 && item.S("parent")=="父评论");
                ids.Add(item.Obj("entry").N("id"));
            }
            Confirm(ids.Count==2&&ids.Contains(201)&&ids.Contains(211));
            cache.Deleted(false,101,1);
            Confirm(!System.Linq.Enumerable.Any(Json.Read<Map>(Json.Write(cache.TrackRows(k,0))).Rows("rows")));
            cache.Control("clear");Confirm(cache.LoadTrack(k)==null);
            f.archive=null;
        }
        await InteractionChecks.Run(f);
        f.Close();
    }
}

sealed partial class Reader {
    async Task CheckSearch(){
        await Js("startQuery('图书馆 窗 | 窗 | 选课')");
        await Until("query?.items.size===2 && document.querySelectorAll('#list .item').length===2 && $('#list mark') && current?.id===8001 && comments.length===2");
        await Screenshot("search");
        await Js("openInside();insideText.value='充电线';insideText.oninput()");
        await Js("if(!insideLoad.hidden)insideLoad.click()");
        await Until("$('.replies .focusWord')?.textContent==='充电线'");
        await Js("closeInside();$('#filtersBtn').click();$('#qBoard').value='3';$('#filters').requestSubmit()");
        await Until("query.items.size===1 && current?.id===8002 && !$('#queryChips').hidden");
        await Js("$('#queryChips button').click()");
        await Until("query.items.size===2 && current?.id===8001");
        await Js("startQuery('图书馆 -插座 -出发')");
        await Until("$('.qEmpty') && !query.items.size");
        await Js("startQuery('图书馆 窗');startQuery('选课')");
        await Until("current?.id===8002 && query.items.size===1 && $('#list mark').textContent==='选课'");
        await Js("$('#filtersBtn').click();$('#qWhen').value='custom';$('#qWhen').onchange()");
        await Screenshot("search-filters");
        await Js("toggleFilters(false);keyword.focus();keyword.select();searchHints()");
        await Until("!hints.hidden && $('#searchHints .qChip')");
        await Js("hideHints();keyword.blur()");
        await Js("startQuery('充电线 | 雨天 | 留意')");
        await Until("query.talk?.done && query.talk.results.size===3 && !query.items.size && !$('#talkProgress').hidden");
        await Until("visitPages.has(1) && visitPages.get(1).ids.includes(8002)");
        await Js("document.querySelector('[data-scope=comments]').click()");
        await Until("document.querySelectorAll('.talkCard').length===2 && $('#talkList mark') && $('#postResults').hidden");
        await Js("document.querySelector('[data-scope=replies]').click()");
        await Until("document.querySelectorAll('.talkCard').length===1 && $('.talkCard').dataset.hit==='34'");
        await Js("$('.talkCard .avatar').click()");
        await Until("visitor.open && $('#visitName').textContent==='一只白鹭' && query.scope==='replies'");
        await Js("$('#visitBack').click()");
        await Js("$('.talkCard').click()");
        await Until("current?.id===8001 && $('.located .hitWord')?.textContent==='充电线' && $('#locatedBanner')");
        await Screenshot("discussion");
        await Js("$('#locatedBanner button').click()");
        await Until("!$('#locatedBanner') && comments.length===2");
        await Js("startQuery('雨天');document.querySelector('[data-scope=comments]').click()");
        await Until("query.talk?.done && $('.talkCard')?.dataset.hit==='32'");
        await Js("$('.talkCard').click()");
        await Until("$('.located mark')?.textContent==='雨天'");
        await Js("document.querySelector('[data-scope=posts]').click()");
    }
    async Task CheckArchiveWindow(){
        using(var a=new Forum.Archive(":memory:")){
            active.archive=a;
            var post=Examples.Response("post?id=8001").Obj("post");
            post["id"]=9321;post["title"]="索引专用词";post["nickname"]="数据测试员";
            a.Apply(a.Next(),new Map{{"list",new[]{post}}});
            a.Apply(new Forum.Archive.Page{feed="active",page=1},new Map{{"list",new Map[0]}});
            a.Apply(a.Next(),new Map{{"list",new[]{new Map{{"id",1234},{"nickname","数据测试员"},{"content","索引专用词"},
                {"sub_floor_cnt",1},{"sub_floors",new[]{new Map{{"id",1235},{"content","索引专用词"}}}}}}}});
            await Js("refreshLibrary()");
            await Until("library?.posts===1 && library.replies===1");
            await Js("startQuery('索引专用词')");
            await Until("query.items.has(9321) && query.talk.results.size===2 && !$('#indexBar').hidden && query.talk.done");
            await Js("$('#indexDetails').click()");
            await Until("sheet.open && $('#dbPanel')");
            await Screenshot("index");
            await Js("$('#close').click();recentPosts.delete(9321);openVisit({author:'数据测试员'})");
            await Until("visiting?.posts.has(9321) && visiting.localCount===1");
            await Js("dismissVisit()");
            var entries=new System.Collections.Generic.List<Map>();
            var threads=new System.Collections.Generic.List<Map>();
            for(int n=0;n<67;n++){
                entries.Add(new Map{{"id",12000+n},{"type",2},{"title","本地滚屏 "+n}});
                threads.Add(new Map{{"id",13000+n},{"content","本地滚屏 "+n},
                    {"sub_floors",new[]{new Map{{"id",14000+n},{"content","本地滚屏 "+n}}}}});
            }
            a.Observe("posts?page=1",new Map{{"list",entries}});
            a.Observe("floors?post_id=9321&page=1",new Map{{"list",threads}});
            await Js("startQuery('本地滚屏')");
            await Until("query.local?.posts.offset===50 && query.local.replies.offset===50 && query.items.size===50 && $('#indexMore').hidden");
            await Js("feed.scrollTop=feed.scrollHeight");
            await Until("query.items.size===67 && $('#list').childElementCount===67 && !query.local.posts.more");
            foreach(var scope in new[]{"comments","replies"}){
                await Js("document.querySelector('[data-scope="+scope+"]').click()");
                await Until("$('#talkList').childElementCount===50 && $('#indexMore').hidden");
                await Js("feed.scrollTop=feed.scrollHeight");
                await Until("query.local[query.scope].offset===67 && $('#talkList').childElementCount===67 && feed.scrollTop>0");
            }
            await Js("document.querySelector('[data-scope=posts]').click();stopLibrary()");
            var result=await ReadLocal(new[]{"local","索引专用词","posts"});
            if(!result.Contains("9321")||result.Contains("authorKey"))throw new Exception("Local CLI");
            active.archive=null;
        }
    }
    async Task CheckVisitor(){
        if(await Js("(()=>{const before=current;$('#list .item .avatar').click();return visitor.open && before===current && !!$('#visitList [data-id=\"8001\"]')})()")!="true")
            throw new Exception("Profile did not show the clicked post synchronously");
        await Until("visiting.end && visiting.posts.size===1 && $('#visitName').textContent==='湖边散步'");
        await Screenshot("visitor");
        await Js("$('#visitList .visitPost').click()");
        await Until("!visitor.open && current?.id===8001 && comments.length===2");
        await Js("$('#back').click()");
        await Until("visitor.open && visiting.end");
        await Js("$('#visitBack').click();$('#list .item').click()");
        await Until("comments.length===2 && $('.story .visitLink')");
        await Js("$('.story .visitLink').click();$('#visitRefresh').click();$('#visitToggle').click()");
        await Until("visiting.paused && $('#visitToggle').textContent==='恢复'");
        await Js("$('#visitToggle').click()");
        await Until("visiting.end && !visiting.paused");
        await Js("$('#visitBack').click();$('#floors .comment .avatar').click()");
        await Until("visitor.open && visiting.end && !visiting.posts.size && $('#visitName').textContent==='一只白鹭'");
        await Js("$('#visitBack').click();$('#floors .replies .avatar').click()");
        await Until("visitor.open && visiting.end && visiting.posts.size===1 && $('#visitName').textContent==='湖边散步'");
        await Js("$('#visitBack').click()");
        await Until("!visitor.open && current.id===8001 && !visibleWriter({author:'匿名'}) && !sameWriter({name:'同名',writer:{look:{authorKey:1}}},{author:'同名',look:{authorKey:2}})");
    }
    async Task CheckInteractions(){
        await Js("$('#detailbar .like').click();$('#detailbar .like').click()");
        await Until("current.look.liked && current.likes===28 && $('.item .like b').textContent==='28'");
        await Js("$('#detailbar .dislike').click()");
        await Until("!current.look.liked && current.look.disliked && current.likes===27");
        await Js("$('#detailbar .dislike').click()");
        await Until("!current.look.disliked");
        await Js("$('#detailbar .favorite').click()");
        await Until("!current.look.fav && current.look.favorites===4");
        await Js("$('#detailbar .favorite').click()");
        await Until("current.look.fav && current.look.favorites===5");
        await Js("$('#floors .like').click()");
        await Until("comments[0].look.liked");
        await Js("$('.replies .replyBtn').click();$('#editText').value='谢谢推荐，明天去试试！';editCounts()");
        await Until("editing.id===33 && editing.root===31");
        await Screenshot("reply");
        await Js("$('#sendEdit').click()");
        await Until("!editing && comments[0].replies[0].to==='湖边散步' && comments[0].replies[0].text.includes('谢谢推荐')");
        await Js("$('#detailbar .jump').click();$('#editText').value='太好啦';$('#sendEdit').click()");
        await Until("!editing && comments[0].text==='太好啦' && current.comments===6");
        await Js("$('#detailbar .jump').click();$('#editText').value='测'.repeat(201);$('#sendEdit').click()");
        await Until("editing && $('#editError').textContent.includes('字数')");
        await Js("$('#editText').value='';const testCanvas=document.createElement('canvas');testCanvas.toBlob(b=>attachFiles([b]),'image/png')");
        await Until("editing.pictures.length===1 && !editing.loading");
        await Js("$('#sendEdit').click()");
        await Until("!editing && comments[0].images.length===1 && current.comments===7");
        await Js("$('#back').click();$('#fab').click();$('#sendEdit').click()");
        await Until("editing && $('#editError').textContent.includes('标题')");
        await Js("$('#postTitle').value='想看大家镜头里的校园';$('#editText').value='分享三张不同时间的校园风景。\\n\\n你最喜欢哪一张？';editCounts();$('#cancelEdit').click();$('#fab').click()");
        await Until("$('#postTitle').value==='想看大家镜头里的校园'");
        await Js("$('#campus').value='2';$('#topic').click()");
        await Until("$('#topicRows button')");
        await Js("$('#topicRows button').click();const cn=document.createElement('canvas');cn.width=400;cn.height=400;const ctx=cn.getContext('2d');Promise.all(samples().map(async s=>{const img=new Image();img.src=s;await img.decode();ctx.drawImage(img,0,0,400,400);return await new Promise(r=>cn.toBlob(r,'image/png'))})).then(attachFiles)");
        await Until("editing.pictures.length===3 && !editing.loading");
        await Screenshot("compose");
        await Js("$('.attachment .shade').click();$('#sendEdit').click();$('#sendEdit').click()");
        await Until("!editing && current?.title==='想看大家镜头里的校园' && current.images.length===2 && current.type===2");
        await Until("$('#detail .tile img').naturalWidth>0");
        await Js("$('#detailbar .favorite').click()");
        await Until("current.look.fav");
        await Js("$('#back').click();$('#go-my').click()");
        await Until("$('#sideRows .item')");
        await Js("$('.shortcuts button:last-child').click()");
        await Until("$('#sideRows .item .title')?.textContent==='想看大家镜头里的校园'");
        await Js("$('#sideRows .item').click()");
        await Until("current?.title==='想看大家镜头里的校园'");
        await Js("$('#detailbar .favorite').click()");
        await Until("!current.look.fav && document.querySelectorAll('#sideRows .item').length===2");
        await Js("$('#back').click();$('#go-lake').click();$('#fab').click();$('#boards button:nth-child(2)').click()");
        await Until("$('#department').options.length===2");
        await Js("$('#postTitle').value='建议';$('#editText').value='建议增设座椅';$('#sendEdit').click()");
        await Until("$('#editError').textContent.includes('部门')");
        await Js("$('#department').selectedIndex=1;$('#sendEdit').click()");
        await Until("!editing && current?.type===1 && current.title==='建议'");
        await Js("show({id:8003})");
        await Until("$('.official .replyBtn')");
        await Js("$('.official .replyBtn').click();$('#editText').value='感谢！';$('#sendEdit').click()");
        await Until("!editing && official.length===2 && official[0].text==='感谢！'");
        await Js("$('#back').click();$('#go-lake').click();$('#fab').click();$('#variant').value='poll';$('#variant').onchange();$('#postTitle').value='你喜欢哪个季节？';$('#pollRows input').value='春天';$('#pollRows .pickers:last-child input').value='秋天';$('#sendEdit').click()");
        await Until("!editing && current?.poll.length===2");
        await Js("$('#detailbar .jump').click();$('#editText').value='测试评论';$('#sendEdit').click()");
        await Until("!editing && comments[0]?.text==='测试评论'");
        await Js("$('#floors .replyBtn').click();$('#editText').value='测试回复';$('#sendEdit').click()");
        await Until("!editing && comments[0].replies[0]?.text==='测试回复'");
        await Js("$('.replies .dotsbtn').click();$('#actions .danger').click()");
        await Until("sheet.open && $('.deletion').textContent.includes('测试回复')");
        await Screenshot("confirm-delete");
        await Js("$('#actions button').click()");
        await Until("!sheet.open && comments[0].replies.length===1");
        await Js("$('.replies .dotsbtn').click();$('#actions .danger').click();$('#actions .danger').click()");
        await Until("!sheet.open && comments[0]?.replyCount===0 && !$('.replies') && current.comments===1");
        await Js("$('#floors .dotsbtn').click();$('#actions .danger').click();$('#actions .danger').click()");
        await Until("!sheet.open && $('#floors .empty') && current.comments===0");
        await Js("$('#options').click();$('#actions .danger').click();$('#actions .danger').click()");
        await Until("!sheet.open && $('.item') && !$('#list').textContent.includes('你喜欢哪个季节')");
        await Js("show({id:8002})");
        await Until("current?.id===8002");
        await Js("$('#options').click()");
        await Until("sheet.open && !$('#actions .danger')");
        await Js("$('#close').click()");
        await Js("$('#go-ai').click();$('#exit').click()");
        await Until("!$('#welcome').hidden");
        await Js("$('#consent').click();$('#sample').click()");
        await Until("sharing && suggest && $('.item')");
    }
}

static class InteractionChecks {
    static void Expect(bool b){if(!b)throw new Exception("Unexpected write protocol");}
    static System.Collections.Generic.Dictionary<string,object> Obj(string raw){
        return Json.Read<System.Collections.Generic.Dictionary<string,object>>(raw);
    }
    public static async Task Run(Forum f) {
        int calls=0;string path="",form="";
        f.TestSend=async req=>{
            calls++;
            Expect(req.Method.Method=="POST" && req.Headers.Contains("token"));
            Expect(req.Content.Headers.ContentType.MediaType=="multipart/form-data");
            path=req.RequestUri.AbsolutePath;
            form=await req.Content.ReadAsStringAsync();
            if(req.RequestUri.Host=="qnhdpic.twt.edu.cn"){
                Expect(path=="/upload/image"&&form.Contains("name=images")&&form.Contains("image/jpeg"));
                return Obj("{\"code\":200,\"data\":{\"urls\":[\"first.jpg\",\"next.jpg\"]}}");
            }
            Expect(req.RequestUri.Host=="qnhd.twt.edu.cn");
            return Obj("{\"code\":200,\"data\":null}");
        };
        foreach(string item in new[]{"like:post/like","dislike:post/dis","favorite:post/fav","floorLike:floor/like","floorDislike:floor/dis"}){
            var pair=item.Split(':');
            foreach(bool enable in new[]{true,false}){
                await f.Interact(Obj("{\"id\":12,\"kind\":\""+pair[0]+"\",\"on\":"+(enable?"true":"false")+"}"));
                Expect(path=="/api/v1/f/"+pair[1] && form.Contains((pair[1].StartsWith("floor")?"floor":"post")+"_id\r\n\r\n12") && form.Contains("op\r\n\r\n"+(enable?1:0)));
            }
        }
        await f.Interact(Obj("{\"kind\":\"comment\",\"id\":123,\"text\":\"你好 & 测试\"}"));
        Expect(path=="/api/v1/f/floor" && form.Contains("post_id\r\n\r\n123") && form.Contains("你好 & 测试") && form.Contains("name=images"));
        await f.Interact(Obj("{\"kind\":\"reply\",\"id\":44,\"postId\":123,\"text\":\"答复\"}"));
        Expect(path=="/api/v1/f/floor/reply"&&form.Contains("reply_to_floor\r\n\r\n44")&&!form.Contains("post_id"));
        await f.Interact(Obj("{\"kind\":\"publish\",\"title\":\"标题\",\"text\":\"正文\",\"type\":2,\"campus\":1,\"tag\":32,\"pictures\":[{\"src\":\"data:image/jpeg;base64,/9j/2Q==\"},{\"src\":\"data:image/jpeg;base64,/9j/2Q==\",\"masked\":true}]}"));
        Expect(path=="/api/v1/f/post" && form.Contains("masked\r\n\r\n1")&&form.Contains("campus\r\n\r\n1")&&form.Contains("tag_id\r\n\r\n32")&&form.Contains("first.jpg")&&form.Contains("next.jpg"));
        await f.Interact(Obj("{\"kind\":\"poll\",\"type\":2,\"title\":\"投票\",\"max\":1,\"options\":[\"A\",\"B\"]}"));
        Expect(path=="/api/v1/f/post/vote/new" && form.Contains("max_selection\r\n\r\n1") && form.Contains("options\r\n\r\nB"));
        await f.Interact(Obj("{\"kind\":\"publish\",\"type\":1,\"title\":\"建议\",\"text\":\"加一张椅子\",\"department\":17,\"tag\":44}"));
        Expect(path=="/api/v1/f/post" && form.Contains("department_id\r\n\r\n17") && !form.Contains("tag_id\r\n\r\n44"));
        int before=calls;
        foreach(var json in new[]{"{\"kind\":\"publish\",\"type\":1,\"title\":\"标题\",\"text\":\"正文\"}","{\"kind\":\"comment\",\"id\":1}","{\"kind\":\"reply\",\"id\":0,\"text\":\"hello\"}","{\"kind\":\"delete\",\"id\":1}"}){
            try{await f.Interact(Obj(json));throw new Exception("validation");}catch(ReadError){}
        }
        Expect(calls==before);
        f.TestSend=req=>{calls++;return Task.FromResult(Obj("{\"code\":401}"));};
        try{await f.Interact(Obj("{\"kind\":\"reply\",\"id\":31,\"text\":\"一次\"}"));throw new Exception("auth");}catch(ReadError){}
        Expect(calls==before+1);
        var pending=new TaskCompletionSource<System.Collections.Generic.Dictionary<string,object>>();
        f.TestSend=req=>{calls++;return pending.Task;};
        var first=f.Interact(Obj("{\"kind\":\"like\",\"id\":1,\"on\":true}"));
        try{await f.Interact(Obj("{\"kind\":\"dislike\",\"id\":1,\"on\":true}"));throw new Exception("duplicate");}catch(ReadError){}
        pending.SetResult(Obj("{\"code\":200}"));await first;Expect(calls==before+2);
        var comment=Obj("{\"kind\":\"comment\",\"id\":123,\"text\":\"一次\"}");
        f.TestSend=req=>{calls++;throw new TaskCanceledException();};
        try{await f.Interact(comment,()=>false);throw new Exception("Revocation ignored");}catch(ReadError){}
        Expect(calls==before+2);
        try{await f.Interact(comment,()=>true);throw new Exception("Timeout");}catch(ReadError e){Expect(e.Message.Contains("无法确认"));}
        Expect(calls==before+3);
        int deletes=0;bool mine=false;
        f.TestSend=req=>{
            Expect(req.Method.Method=="GET" && req.Headers.Contains("token"));
            path=req.RequestUri.PathAndQuery;
            if(path.Contains("/delete?")){
                deletes++;
                return Task.FromResult(Obj("{\"code\":200,\"data\":null}"));
            }
            bool post=path=="/api/v1/f/post?id=123";
            Expect(post || path=="/api/v1/f/floor?floor_id=44");
            var row=Obj(post?"{\"id\":123}":"{\"id\":44,\"post_id\":123}");
            row["is_owner"]=mine;
            var result=Obj("{\"code\":200,\"data\":{}}");result.Obj("data")[post?"post":"floor"]=row;
            return Task.FromResult(result);
        };
        var dp=Obj("{\"kind\":\"deletePost\",\"id\":123,\"is_owner\":true}");
        var df=Obj("{\"kind\":\"deleteFloor\",\"id\":44,\"postId\":123}");
        foreach(var x in new[]{dp,df}){
            try{await f.Interact(x);throw new Exception("not owner");}catch(ReadError){}
        }
        mine=true;df["postId"]=124;
        try{await f.Interact(df);throw new Exception("wrong post");}catch(ReadError){}
        Expect(deletes==0);df["postId"]=123;
        await f.Interact(df);Expect(path=="/api/v1/f/floor/delete?floor_id=44");
        await f.Interact(dp);Expect(path=="/api/v1/f/post/delete?post_id=123"&&deletes==2);
    }
}



static class ArchiveChecks {
    static Map AsMap(object obj){return Json.Read<Map>(Json.Write(obj));}
    static int Hits(Forum.Archive a,string query,string scope){
        return System.Linq.Enumerable.Count(AsMap(a.Search(query,scope,0,0,true)).Rows("items"));
    }
    static void Check(bool ok,string stage){if(!ok)throw new Exception("Index test failed: "+stage);}
    static Map ListOf(params Map[] rows){return new Map{{"list",rows}};}
    static void EstimateTests(){
        Check(Forum.SyncDelay(120,0)==210&&Forum.SyncDelay(2000,0)==130&&Forum.SyncDelay(120,1200)>1200&&Forum.SyncDelay(120,0,false)==780,"adaptive timing");
        using(var a=new Forum.Archive(":memory:")){
            a.Apply(new Forum.Archive.Page{feed="history",page=1},ListOf(new Map{{"id",77},{"comment_count",0}}));
            int requests=0;
            while(true){
                var j=a.EstimatePage();if(j==null)break;
                Check(++requests<=30,"bounded samples");
                var sample=new Map[j.page<=23123?10:0];
                for(int i=0;i<sample.Length;i++)sample[i]=new Map{{"id",10*j.page+i},{"type",i==0?1:2},{"comment_count",i%2}};
                a.Apply(j,ListOf(sample));
            }
            var status=AsMap(a.Status());var e=status.Obj("estimate");
            Check(e.N("lower")<=23123&&e.N("upper")>23123&&e.N("upper")-e.N("lower")<=64,"page estimate");
            Check(e.N("withComments")==40&&e.N("measuredPosts")==80&&e.N("official")==8,"sample model");
            Check(status.N("posts")==1&&status.N("page")==1&&status.N("pending")==0,"no data or cursor change");
            a.Control("clear");Check(AsMap(a.Status()).Obj("estimate").N("historyPages")==0,"clear estimate");
        }
    }
    static Map[] BatchRows(int start,int n){
        var rows=new Map[n];
        for(int i=0;i<n;i++)rows[i]=new Map{{"id",start+i},{"type",2},{"comment_count",0},{"content","合批测试"}};
        return rows;
    }
    static Forum.Archive.Page Work(Forum.Archive a,int kind){
        for(int i=0;i<12;i++){
            var j=a.Next();if(j==null)break;
            if(j.feed==null&&kind==j.kind||kind==0&&j.feed=="history")return j;
            Check(j.feed!=null,"unexpected task");a.Apply(j,ListOf());
        }
        throw new Exception("Missing batch task "+kind);
    }
    static void BatchChecks(){
        using(var a=new Forum.Archive(":memory:")){
            var first=Work(a,0);Check(first.size==40&&first.page==1,"first bulk page");
            a.Apply(first,ListOf(BatchRows(71,10)));
            var retry=Work(a,0);
            Check(retry.size==10&&retry.page==1&&AsMap(a.Status()).N("posts")==0,"silent cap fallback");
            a.Apply(retry,ListOf(BatchRows(71,10)));Check(Work(a,0).page==2,"cap resumed");
        }
        var file=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"qa-speed-"+Guid.NewGuid().ToString("N")+".sqlite");
        using(var a=new Forum.Archive(file)){
            var rows=BatchRows(200,40);rows[0]["comment_count"]=85;
            a.Apply(Work(a,0),ListOf(rows));
            Check(AsMap(a.Status()).N("page")==4,"history logical offset");
            var root=Work(a,1);Check(root.size==40&&root.Path().Contains("page=1&page_size=40"),"comment batch");
            var comments=BatchRows(400,40);comments[0]["sub_floor_cnt"]=43;
            comments[0]["sub_floors"]=BatchRows(500,1);a.Apply(root,ListOf(comments));
        }
        using(var a=new Forum.Archive(file)){
            var second=Work(a,1);Check(second.page==5&&second.Path().Contains("page=2&page_size=40"),"resume 40");
            a.Apply(second,ListOf(BatchRows(440,2)));
            var nested=Work(a,2);Check(nested.Path().Contains("page=0&page_size=40"),"zero-based batch");
            a.Apply(nested,ListOf(BatchRows(500,40)));
            var next=Work(a,2);Check(next.page==5&&next.Path().Contains("page=1&page_size=40"),"zero-based offset");
            a.Apply(next,ListOf(BatchRows(540,3)));
            var totals=AsMap(a.Status());
            Check(totals.N("comments")==42&&totals.N("replies")==43&&totals.N("skipped")==0,"bulk replies and preview");
        }
        File.Delete(file);
    }
    public static void Run(){
        BatchChecks();EstimateTests();
        var file=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"qa-"+Guid.NewGuid().ToString("N")+".sqlite");
        var p=new Map{{"id",91},{"type",2},{"title","三食堂牛肉面"},{"content","<mask>不能显示</mask>考试复习✨"},{"nickname","测试同学"},{"comment_count",1}};
        var c=new Map{{"id",20},{"post_id",91},{"content","下午开门"},{"nickname","回帖人"},{"sub_floor_cnt",11},
            {"sub_floors",new[]{new Map{{"id",100},{"content","中午关门"}}}}};
        var z=new Map{{"id",93},{"type",2},{"title","新增帖子"},{"comment_count",0}};
        using(var a=new Forum.Archive(file)){
            for(int i=0;i<20;i++){
                var j=a.Next();Check(j!=null,"first round ended early");
                if(j.kind==2)break;
                a.Apply(j,j.feed!=null?(j.page==1?ListOf(p):ListOf()):ListOf(c));
            }
            Check(Hits(a,"食堂","posts")==1&&Hits(a,"牛","posts")==1&&Hits(a,"考试 复习 -数学","posts")==1,"Chinese");
            Check(Hits(a,"@测试同学","posts")==1&&Hits(a,"不能显示","posts")==0&&Hits(a,"下午 | 晚上","comments")==1,"author mask");
            Check(Hits(a,"中午","replies")==1,"preview");
        }
        using(var a=new Forum.Archive(file)){
            p["comment_count"]=2;p["title"]="四食堂排骨";bool last=false;
            for(int i=0;i<50;i++){
                var j=a.Next();if(j==null)break;
                if(j.feed!=null)a.Apply(j,j.page==1?ListOf(z,p):ListOf());
                else if(j.kind==1)a.Apply(j,ListOf(c,new Map{{"id",54},{"content","新评论"}}));
                else if(j.page==1){
                    var entries=new Map[10];for(int k=0;k<10;k++)entries[k]=new Map{{"id",100+k},{"content",k==0?"中午关门":"回复"+k}};
                    a.Apply(j,ListOf(entries));
                }else{last=true;a.Apply(j,ListOf(new Map{{"id",110},{"content","末页命中"}}));}
            }
            var status=AsMap(a.Status());
            Check(last&&status.N("posts")==2&&status.N("comments")==2&&status.N("replies")==11,"restart count "+Json.Write(status));
            a.Observe("floors?post_id=91&page=1",ListOf(new Map{{"id",55},{"content","浏览时更新"}}));
            Check(Hits(a,"浏览时","comments")==1,"foreground");
            a.Observe("posts/user?page=1",ListOf(new Map{{"id",123},{"title","不应收录"}}));
            Check(Hits(a,"不应收录","posts")==0,"personal endpoints");
            Check(Hits(a,"末页","replies")==1&&Hits(a,"新评论","comments")==1&&Hits(a,"新增","posts")==1,"update");
            Check(Hits(a,"牛肉","posts")==0&&Hits(a,"四食堂","posts")==1,"reindex");
            a.Deleted(false,20,91);Check(Hits(a,"末页","replies")==0,"delete child");
            a.Control("pause");Check(a.Next()==null,"pause");
        }
        using(var a=new Forum.Archive(file)){
            Check(a.paused,"pause persisted");a.Control("resume");Check(a.Next()!=null,"resume");
            a.Deleted(true,91,91);Check(Hits(a,"新评论","comments")==0,"delete post");
            a.Control("clear");Check(AsMap(a.Status()).N("posts")==0,"clear");
        }
        File.Delete(file);
    }
}
