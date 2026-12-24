// SPDX-License-Identifier: GPL-3.0
using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Security.Cryptography;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using Map=System.Collections.Generic.Dictionary<string,object>;

partial class Forum {
    // The mobile app's public academic calendar. No personal token is needed.
    internal static async Task<string> TermStart(){
#if QA
        return await Task.FromResult("2026-08-31");
#else
        try{
            using(var req=new System.Net.Http.HttpRequestMessage(System.Net.Http.HttpMethod.Get,"https://api.twt.edu.cn/api/semester"))
            using(var timeout=new System.Threading.CancellationTokenSource(4500)){
                await PublicConfig.Apply(req).ConfigureAwait(false);
                using(var response=await client.SendAsync(req,timeout.Token).ConfigureAwait(false)){
                    var info=Json.Read<Map>(await response.Content.ReadAsStringAsync().ConfigureAwait(false)).Obj("result");
                    string date=info.S("semesterStartAt");
                    DateTime start;
                    if(DateTime.TryParseExact(date,"yyyy-MM-dd",System.Globalization.CultureInfo.InvariantCulture,
                        System.Globalization.DateTimeStyles.None,out start)&&start.DayOfWeek==DayOfWeek.Monday)
                        return date;
                }
            }
        }catch{}
        return "";
#endif
    }
    internal Map SchoolCache(Map value=null,bool erase=false){
        if(String.IsNullOrWhiteSpace(schoolNumber))throw new ReadError("缺少账号标识，请重新登录。");
        var dir=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"WePeiYangReader","Academics");
#if QA
        dir=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"test-academic");
#endif
        byte[] key;
        using(var hash=SHA256.Create())key=hash.ComputeHash(Encoding.UTF8.GetBytes("WPY/EAMS/1/"+schoolNumber));
        var path=Path.Combine(dir,BitConverter.ToString(key).Replace("-","")+".bin");
        if(erase){if(File.Exists(path))File.Delete(path);return new Map();}
        if(value==null){
            if(!File.Exists(path))return new Map();
            var plain=ProtectedData.Unprotect(File.ReadAllBytes(path),key,DataProtectionScope.CurrentUser);
            try{return Json.Read<Map>(Encoding.UTF8.GetString(plain));}
            finally{Array.Clear(plain,0,plain.Length);}
        }
        var raw=Encoding.UTF8.GetBytes(Json.Write(value));
        if(raw.Length>1500000)throw new ReadError("教务数据异常，已保留原缓存。");
        Directory.CreateDirectory(dir);
        var tmp=path+"."+Guid.NewGuid().ToString("N");
        try{
            File.WriteAllBytes(tmp,ProtectedData.Protect(raw,key,DataProtectionScope.CurrentUser));
            if(File.Exists(path))File.Replace(tmp,path,null);else File.Move(tmp,path);
        }finally{Array.Clear(raw,0,raw.Length);if(File.Exists(tmp))File.Delete(tmp);}
        return value;
    }
}

sealed partial class Reader {
    Form schoolWindow;
    bool schoolBusy;
    void StopSchool(){
        var f=schoolWindow;schoolWindow=null;schoolBusy=false;
        if(f!=null&&!f.IsDisposed)f.Close();
    }
    static bool SchoolHost(Uri u){
        return u.Scheme=="https"&&u.IsDefaultPort&&u.UserInfo==""&&(u.Host=="sso.tju.edu.cn"||u.Host=="classes.tju.edu.cn");
    }
    // Only the embedded EAMS profile for the current binding is used. WebView2
    // manages persistent cookies itself. Restore session-only state as session-only.
    static readonly string[] SessionPages={Campus.Link("schedule"),"https://sso.tju.edu.cn/cas/login"};
    static bool SchoolSessionKey(string host,string domain,string name,string path){
        if(domain!=host&&domain!="."+host&&domain!=".tju.edu.cn")return false;
        if(path!="/"&&path!=(host=="classes.tju.edu.cn"?"/eams":"/cas")&&path!=(host=="classes.tju.edu.cn"?"/eams/":"/cas/"))return false;
        return name=="JSESSIONID"||host=="sso.tju.edu.cn"&&(name=="CASTGC"||name=="TGC");
    }
    static async Task SaveSchoolSession(CoreWebView2CookieManager manager,Map saved){
        saved.Remove("session");
        if(Object.Equals(saved.At("remember"),false))return;
        var entries=new System.Collections.Generic.List<Map>();
        foreach(var url in SessionPages){
            var host=new Uri(url).Host;
            foreach(var c in await manager.GetCookiesAsync(url)){
                if(!c.IsSession||!SchoolSessionKey(host,c.Domain,c.Name,c.Path)||String.IsNullOrEmpty(c.Value))continue;
                entries.Add(new Map{{"host",host},{"domain",c.Domain},{"path",c.Path},{"name",c.Name},{"value",c.Value},
                    {"httpOnly",c.IsHttpOnly},{"secure",c.IsSecure},{"sameSite",(int)c.SameSite}});
            }
        }
        if(entries.Count>0)saved["session"]=entries;
    }
    static async Task RestoreSchoolSession(CoreWebView2CookieManager manager,Map saved){
        if(Object.Equals(saved.At("remember"),false)||saved.At("session")==null)return;
        foreach(var url in SessionPages){
            var host=new Uri(url).Host;
            var existing=await manager.GetCookiesAsync(url);
            foreach(var item in saved.Rows("session")){
                string domain=item.S("domain"),name=item.S("name"),path=item.S("path");
                if(item.S("host")!=host||!SchoolSessionKey(host,domain,name,path)||item.S("value")=="")continue;
                if(existing.Any(c=>c.Name==name&&c.Path==path&&c.Domain==domain))continue;
                var cookie=manager.CreateCookie(name,item.S("value"),domain,path);
                cookie.IsHttpOnly=Object.Equals(item.At("httpOnly"),true);
                cookie.IsSecure=Object.Equals(item.At("secure"),true);
                cookie.SameSite=(CoreWebView2CookieSameSiteKind)item.N("sameSite");
                manager.AddOrUpdateCookie(cookie);
            }
        }
    }
    static object SchoolStatus(Map saved){
        return new {enabled=saved.S("profile")!="",data=saved.Obj("data"),remember=!Object.Equals(saved.At("remember"),false)};
    }
    async Task<object> School(Forum owner,string action){
        var result=await SchoolAttempt(owner,action,false);
        if(result!=null||owner!=active)return result;
        // One fresh top-level navigation lets CAS issue a new service ticket if
        // the EAMS session expired between the landing page and the data request.
        return await SchoolAttempt(owner,action,true);
    }
    async Task<object> SchoolAttempt(Forum owner,string action,bool retry){
#if !QA
        if(owner.demo)return new {enabled=false};
#endif
        var saved=owner.SchoolCache();
        var id=saved.S("profile");
        bool bound=id.Length>0;
        if(action=="status"||(action=="auto"&&!bound))return SchoolStatus(saved);
        if(action!="connect"&&action!="auto"&&action!="clear"&&action!="forgetLogin"&&action!="rememberLogin")throw new ReadError("未知教务操作。");
        if(schoolBusy)throw new ReadError("正在更新教务数据。");
        if(action=="rememberLogin"){
            if(!bound)throw new ReadError("请先绑定教务系统。");
            saved["remember"]=true;owner.SchoolCache(saved);return SchoolStatus(saved);
        }
        if(!bound&&action=="forgetLogin")return SchoolStatus(saved);
        if(!bound&&action=="clear")return new {enabled=false};
        if(!bound)id="tju-"+Guid.NewGuid().ToString("N");
        bool interactive=action=="connect";
        schoolBusy=true;
        using(var window=new Form{Text="天津大学统一认证 · 微北洋教务同步",StartPosition=FormStartPosition.CenterParent,
            Width=Math.Min(1080,Width),Height=Math.Min(800,Height),ShowInTaskbar=false,Icon=Icon}){
            schoolWindow=window;
            var web=new WebView2{Dock=DockStyle.Fill};
            var status=new Label{Dock=DockStyle.Top,Height=36,TextAlign=System.Drawing.ContentAlignment.MiddleCenter,Text="正在连接天津大学教务系统…"};
            window.Controls.Add(web);window.Controls.Add(status);
            var loaded=new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
            window.FormClosed+=(s,e)=>loaded.TrySetCanceled();
            CoreWebView2 core=null;
            try{
                window.StartPosition=FormStartPosition.Manual;
                window.Location=new System.Drawing.Point(Left+(Width-window.Width)/2,Top+(Height-window.Height)/2);
                var handle=window.Handle;
                var env=browser.CoreWebView2.Environment;
                var options=env.CreateCoreWebView2ControllerOptions();options.ProfileName=id;
                options.IsInPrivateModeEnabled=Object.Equals(saved.At("remember"),false)&&action!="clear"&&action!="forgetLogin";
                await web.EnsureCoreWebView2Async(env,options);
                if(active!=owner||window.IsDisposed)throw new ReadError("登录已结束。");
                core=web.CoreWebView2;
                if(action=="clear"||action=="forgetLogin"){
                    await core.Profile.ClearBrowsingDataAsync();
                    if(active!=owner)throw new ReadError("登录已结束。");
                    if(action=="forgetLogin"){
                        saved.Remove("session");saved["remember"]=false;
                        saved["profile"]="tju-"+Guid.NewGuid().ToString("N");
                        owner.SchoolCache(saved);return SchoolStatus(saved);
                    }
                    owner.SchoolCache(null,true);
                    return new {enabled=false};
                }
                core.Settings.IsPasswordAutosaveEnabled=false;core.Settings.IsGeneralAutofillEnabled=false;
                core.Settings.AreBrowserAcceleratorKeysEnabled=false;
                core.Settings.AreDevToolsEnabled=false;core.Settings.AreDefaultContextMenusEnabled=false;
                core.Settings.IsWebMessageEnabled=false;core.Settings.AreHostObjectsAllowed=false;
                core.NewWindowRequested+=(s,e)=>e.Handled=true;
                core.DownloadStarting+=(s,e)=>e.Cancel=true;
                core.PermissionRequested+=(s,e)=>e.State=CoreWebView2PermissionState.Deny;
#if QA
                await CheckRestore(core.CookieManager,saved);
#endif
                await RestoreSchoolSession(core.CookieManager,saved);
                if(active!=owner||window.IsDisposed)throw new ReadError("登录已结束。");
                // A blank, local document in the EAMS origin shares only this browser profile.
                // No login form, password, cookie or school page is sent to the forum WebView.
                var blank="https://classes.tju.edu.cn/eams/wpy-"+Guid.NewGuid().ToString("N")+".html";
                core.AddWebResourceRequestedFilter(blank,CoreWebView2WebResourceContext.Document);
                core.WebResourceRequested+=(s,e)=>{
                    if(e.Request.Uri==blank)e.Response=env.CreateWebResourceResponse(
                        new MemoryStream(Encoding.UTF8.GetBytes("<!doctype html><meta charset=utf-8>正在同步教务信息…")),200,"OK",
                        "Content-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nContent-Security-Policy: default-src 'none'; connect-src 'self'");
                };
#if QA
                if(!schoolSmoke)MockSchool(core,env,blank);
#endif
                bool reading=false;
                core.NavigationStarting+=(s,e)=>{
                    Uri uri;
                    if(!Uri.TryCreate(e.Uri,UriKind.Absolute,out uri)||!SchoolHost(uri)||(reading&&e.Uri!=blank)){
                        e.Cancel=true;loaded.TrySetException(new ReadError("教务页面出现未预期跳转，已停止同步。"));return;
                    }
                    status.Text=uri.Host+"   ·   请仅在学校页面完成本人认证，成功后自动返回";
                };
                core.NavigationCompleted+=async (s,e)=>{
                  try{
                    if(window.IsDisposed||loaded.Task.IsCompleted||e.WebErrorStatus==CoreWebView2WebErrorStatus.OperationCanceled)return;
                    if(!e.IsSuccess||e.HttpStatusCode>=400){
                        loaded.TrySetException(new ReadError("无法访问教务系统，请检查校园网或 VPN。"));return;
                    }
                    var uri=new Uri(core.Source);
                    if(!SchoolHost(uri))return;
                    if(core.Source==blank){loaded.TrySetResult(true);return;}
                    if(uri.Host=="sso.tju.edu.cn"){
#if QA
                        if(schoolSmoke){loaded.TrySetResult(false);return;}
#endif
                        // Allow automatic CAS relay documents to finish redirecting.
                        await Task.Delay(1100);
                        if(window.IsDisposed||loaded.Task.IsCompleted||reading||active!=owner||core.Source!=uri.OriginalString)return;
                        if(saved.Remove("session"))owner.SchoolCache(saved);
                        if(!interactive){loaded.TrySetResult(false);return;}
                        if(!window.Visible)window.Show(this);
                        return;
                    }
                    if(!reading&&uri.AbsolutePath.StartsWith("/eams/")){
                        reading=true;window.Hide();core.Navigate(blank);
                    }
                  }catch(Exception){loaded.TrySetException(new ReadError("无法恢复教务登录，请重新认证。"));}
                };
                core.Navigate(Campus.Link("schedule"));
                if(await Task.WhenAny(loaded.Task,Task.Delay(interactive?300000:25000))!=loaded.Task)
                    throw new ReadError("连接教务系统超时，请检查校园网或 VPN 后重试。");
                if(!await loaded.Task)throw new ReadError("学校要求重新登录，点「刷新」完成本人验证。");
                var monday=await Forum.TermStart();
                if(window.IsDisposed||core.Source!=blank||owner!=active)throw new ReadError("教务同步已结束。");
                await core.ExecuteScriptAsync("window.__wpyMonday="+Json.Write(monday)+";\n"+Resource("eams"));
                for(int i=0;i<400;i++){
                    await Task.Delay(200);
                    if(window.IsDisposed||active!=owner||core.Source!=blank)throw new ReadError("教务同步已取消。");
                    string raw=await core.ExecuteScriptAsync("window.__wpySync||null");
                    if(raw=="null")continue;
                    var result=Json.Read<Map>(raw);
                    if(active!=owner)throw new ReadError("登录已结束。");
                    if(Object.Equals(result.At("login"),true)&&!retry&&bound){
                        foreach(var c in await core.CookieManager.GetCookiesAsync(Campus.Link("schedule"))){
                            if(c.Name=="JSESSIONID"&&c.Domain.TrimStart('.')=="classes.tju.edu.cn")core.CookieManager.DeleteCookie(c);
                        }
                        if(active!=owner)throw new ReadError("登录已结束。");
                        saved["session"]=saved.Rows("session").Where(x=>x.S("host")=="sso.tju.edu.cn").ToArray();
                        owner.SchoolCache(saved);
                        return null;
                    }
                    if(result.At("failed")!=null)throw new ReadError("未能获取教务身份，请检查校园网或重新认证。");
                    var cache=saved.Obj("data")??new Map();
                    bool any=false;
                    foreach(string k in new[]{"schedule","grades","exams"}){
                        if(result.At(k)==null)continue;
                        any=true;cache[k]=result.At(k);cache[k+"Time"]=DateTime.Now.ToString("yyyy-MM-dd HH:mm");
                    }
                    if(any){
                        if(result.At("login")==null)await SaveSchoolSession(core.CookieManager,saved);
                        else saved.Remove("session");
                        if(active!=owner||window.IsDisposed)throw new ReadError("登录已结束。");
                        saved["profile"]=id;saved["data"]=cache;
                        owner.SchoolCache(saved);
                        bound=true;
                    }
                    return new {enabled=bound,data=cache,errors=result.Obj("errors"),login=result.At("login"),remember=!Object.Equals(saved.At("remember"),false)};
                }
                throw new ReadError("教务同步超时，已保留上次数据。");
            }catch(TaskCanceledException){throw new ReadError("已取消教务认证。");}
            finally{
                if((!bound||action=="clear"||action=="forgetLogin")&&core!=null&&!window.IsDisposed)try{core.Profile.Delete();}catch{}
                if(schoolWindow==window){schoolWindow=null;schoolBusy=false;}
            }
        }
    }
}
