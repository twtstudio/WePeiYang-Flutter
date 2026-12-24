// SPDX-License-Identifier: GPL-3.0
using System;
using System.IO;
using System.Diagnostics;
using System.Drawing;
using System.Net;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using Map=System.Collections.Generic.Dictionary<string,object>;

sealed partial class Reader : Form {
    readonly WebView2 browser=new WebView2 {Dock=DockStyle.Fill};
    volatile Forum active;
    volatile bool shared;
    int generation;
    readonly string profile=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"WePeiYangReader","WebView");
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [STAThread] static void Main() {
        SetProcessDPIAware();
        ServicePointManager.SecurityProtocol=SecurityProtocolType.Tls12;
        using(var instance=new Mutex(true,@"Local\"+Bridge.Name,out owns)) {
            if(!owns) { MessageBox.Show("客户端已经打开，请在任务栏切换到微北洋。","青年湖底"); return; }
            Application.EnableVisualStyles();
            Application.Run(new Reader());
        }
    }
    static bool owns;
    Reader() {
        Text="微北洋  ·  青年湖底     |     非官方 Windows 客户端";
        Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        StartPosition=FormStartPosition.CenterScreen;
        float scale; using(var g=CreateGraphics()) scale=g.DpiX/96;
        var area=Screen.PrimaryScreen.WorkingArea;
        MinimumSize=new Size(Math.Min(area.Width,(int)(382*scale)),Math.Min(area.Height,(int)(540*scale)));
        Size=new Size(Math.Min(area.Width,(int)(1240*scale)),Math.Min(area.Height,(int)(820*scale)));
        Controls.Add(browser);
        Shown+=Start;
        FormClosing+=(s,e)=>EndSession();
#if QA
        StartPosition=FormStartPosition.Manual; Location=new Point(-12000,-12000);ShowInTaskbar=false;
#endif
    }
    void EndSession() {
        StopSchool();
        shared=false; SetPublishing(false); Interlocked.Increment(ref generation);
        var previous=active; active=null; if(previous!=null) previous.Close();
    }
    async Task<string> ReadLocal(string[] a) {
        var version=Volatile.Read(ref generation);
        var forum=active;
        if(a==null || a.Length==0 || a.Length>(a[0]=="prepare"?6:5)) return Bridge.Error("参数无效。");
        if(a[0]=="status") return Json.Write(new{ok=true,session=forum!=null,demo=forum!=null && forum.demo,enabled=shared,publishing=shared&&grant!=null});
        if(forum==null || !shared) return Bridge.Error("请先登录，然后在底栏 AI 中打开「Codex 读取」。");
        bool publish=a[0]=="prepare"||a[0]=="send"||a[0]=="cancel";
        var result=await (publish?PublishLocal(forum,a):forum.Read(a)).ConfigureAwait(false);
        // A completed send must report its outcome even if the grant was revoked in flight.
        if(a[0]!="send" && (version!=Volatile.Read(ref generation) || active!=forum || !shared))
            return Bridge.Error("本次读取已关闭。");
        return Json.Write(new{ok=true,demo=forum.demo,source="青年湖底",data=result});
    }
    static string Resource(string name) {
        using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream(name))
        using(var reader=new StreamReader(stream)) return reader.ReadToEnd();
    }
    async void Start(object sender,EventArgs e) {
        try {
            #if QA
            var env=await CoreWebView2Environment.CreateAsync(null,profile+"-test");
#else
            var env=await CoreWebView2Environment.CreateAsync(null,profile);
#endif
            var options=env.CreateCoreWebView2ControllerOptions();
            options.IsInPrivateModeEnabled=true;
            await browser.EnsureCoreWebView2Async(env,options);
            var core=browser.CoreWebView2;
            const string fontUrl="https://local.wpy.invalid/NotoSansSC.otf";
            core.AddWebResourceRequestedFilter(fontUrl,CoreWebView2WebResourceContext.Font);
            const string campusUrl="https://local.wpy.invalid/campus/";
            core.AddWebResourceRequestedFilter(campusUrl+"*",CoreWebView2WebResourceContext.Image);
            core.WebResourceRequested+=(s,x)=>{
                if(x.Request.Uri.StartsWith(campusUrl,StringComparison.Ordinal)){
                    var file=x.Request.Uri.Substring(campusUrl.Length);
                    var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("campus."+file);
                    if(stream!=null)x.Response=env.CreateWebResourceResponse(stream,200,"OK","Content-Type: image/"+(file.EndsWith(".png")?"png":"jpeg"));
                }
                if(x.Request.Uri==fontUrl) x.Response=env.CreateWebResourceResponse(
                    Assembly.GetExecutingAssembly().GetManifestResourceStream("noto"),
                    200,"OK","Content-Type: font/otf\r\nAccess-Control-Allow-Origin: *");
            };
            var prefs=core.Settings;
            prefs.IsPasswordAutosaveEnabled=false; prefs.IsGeneralAutofillEnabled=false;
            prefs.AreDefaultContextMenusEnabled=false; prefs.AreDevToolsEnabled=false;
            prefs.AreHostObjectsAllowed=false; prefs.IsStatusBarEnabled=false;
            prefs.AreBrowserAcceleratorKeysEnabled=false;
            core.NewWindowRequested+=(s,x)=>x.Handled=true;
            core.DownloadStarting+=(s,x)=>x.Cancel=true;
            core.PermissionRequested+=(s,x)=>x.State=CoreWebView2PermissionState.Deny;
            bool first=true;
            core.NavigationStarting+=(s,x)=>{ x.Cancel=!first; first=false; };
            core.WebMessageReceived+=HandleMessage;
            var listener=Task.Run(()=>Bridge.Listen(ReadLocal));
#if QA
            core.NavigationCompleted+=RunChecks;
#endif
            core.NavigateToString(Resource("index").Replace("/*STYLE*/",Resource("style")+"\n"+Resource("campusStyle")).Replace("/*SCRIPT*/",Resource("script")+"\n"+Resource("search")+"\n"+Resource("visitor")+"\n"+Resource("local")+"\n"+Resource("progress")+"\n"+Resource("campus")).Replace("/*ART*/",Resource("art")));
        } catch(Exception ex) {
#if QA
            File.WriteAllText("qa-error.txt",ex.ToString());
#else
            MessageBox.Show("无法打开阅读窗口，请检查 WebView2 运行时和程序目录中的 DLL。\n"+ex.GetType().Name,"微北洋");
#endif
            Close();
        }
    }
    async Task<object> SignIn(string op,Map msg) {
        if(active!=null)throw new ReadError("请先退出当前账号。");
        int start=Interlocked.Increment(ref generation);
        bool restoring=op=="restore";
        var next=new Forum(op=="demo");
#if QA
        if(!next.demo)next.TestSend=MockSignIn;
#endif
        try{
            if(restoring){
                try{
                    if(!await next.Restore())return new {signedIn=false};
                }catch(InvalidSession ex){
                    if(start==generation)SessionStore.Forget();
                    return new {signedIn=false,warning=ex.Message};
                }
            }else if(!next.demo)await next.Login(msg.S("account"),msg.S("password"));
            if(IsDisposed || start!=generation)throw new ReadError("登录已取消。");
            bool allow=restoring?next.SavedSharing==true:Object.Equals(msg.At("allow"),true);
            string warning="";
            if(!restoring && !next.demo){
                SessionStore.Forget();
                if(msg.S("remember")=="True"){
                    try{next.Remember(true,allow);}
                    catch(ReadError ex){warning=ex.Message;}
                }
            }
            await next.StartArchive();
            if(IsDisposed||start!=generation)throw new ReadError("登录已取消。");
            active=next;shared=allow;
            return new {signedIn=true,remember=next.SavedSharing.HasValue,sharing=shared,warning=warning};
        }finally{if(active!=next)next.Close();}
    }
    object SetSharing(bool allow){
        // Revoke in-flight reads immediately. Enable only after the saved preference is committed.
        shared=false;SetPublishing(false);Interlocked.Increment(ref generation);
        string warning="";
        if(active.SavedSharing.HasValue){
            try{active.Remember(true,allow);}
            catch(ReadError){
                if(allow)warning="无法保存读取授权，读取仍关闭。请检查本机存储空间和文件权限。";
                else{
                    try{
                        active.Remember(false,false);
                        warning="读取已关闭。因无法更新记录，已一并关闭自动登录。";
                    }catch(ReadError){
                        warning="本次读取已关闭，但无法更新本机记录。下次启动可能重新开启，请检查文件权限后重试。";
                    }
                }
            }
        }
        shared=allow && warning.Length==0;
        return new {sharing=shared,remember=active.SavedSharing.HasValue,warning=warning};
    }
    async void HandleMessage(object sender,CoreWebView2WebMessageReceivedEventArgs e) {
        if(e.Source!="about:blank") return;
        int seq=0; string reply;
        try {
            var parser=new System.Web.Script.Serialization.JavaScriptSerializer { MaxJsonLength=10000000 };
            var msg=parser.Deserialize<Map>(e.WebMessageAsJson);
            seq=msg.N("seq"); var op=msg.S("op");
            object data=true;
            if(op=="logout"){
                bool forget=active!=null && !active.demo;
                EndSession();
                if(forget)SessionStore.Forget();
            }else if(op=="forget" && active==null){EndSession();SessionStore.Forget();}
            else if(op=="login" || op=="demo" || op=="restore")data=await SignIn(op,msg);
            else if(active==null) throw new ReadError("请重新登录。");
            else if(op=="remember"){
                bool on=msg.S("enable")=="True";
                active.Remember(on,shared);data=on;
            }
            else if(op=="share") {
                data=SetSharing(Object.Equals(msg.At("allow"),true));
            } else if(op=="allowPublishing") {
                data=SetPublishing(Object.Equals(msg.At("allow"),true));
            } else if(op=="copy") {
                Clipboard.SetText(msg.S("text"));
            } else if(op=="save") {
                using(var dialog=new SaveFileDialog {Filter="纯文本文件 (*.txt)|*.txt",FileName="青年湖底-"+msg.N("id")+".txt"}) {
                    data=dialog.ShowDialog(this)==DialogResult.OK;
                    if((bool)data) File.WriteAllText(dialog.FileName,msg.S("text"),System.Text.Encoding.UTF8);
                }
            } else if(op=="saveWeek"){
                var bytes=Convert.FromBase64String(msg.S("png"));
                if(bytes.Length>6000000||!bytes.Take(8).SequenceEqual(new byte[]{137,80,78,71,13,10,26,10}))
                    throw new ReadError("课表图片格式异常。");
                using(var dialog=new SaveFileDialog{Filter="PNG 图片 (*.png)|*.png",FileName="微北洋周课表.png"}){
                    data=dialog.ShowDialog(this)==DialogResult.OK;
                    if((bool)data)File.WriteAllBytes(dialog.FileName,bytes);
                }
            } else if(op=="campusLink") Campus.Open(msg.S("key"));
            else if(op=="school"){
                var owner=active;
                data=await School(owner,msg.S("action"));
                if(owner!=active)throw new ReadError("本次登录已结束。");
            }
            else if(op=="campusCourses") data=active.Courses(msg);
            else if(op=="studyRooms"){
                var owner=active;data=await owner.Study(msg);
                if(active!=owner)throw new ReadError("本次登录已结束。");
            }
            else if(op=="read") data=await active.Read(msg.Items("args").Select(Convert.ToString).ToArray(),true);
            else if(op=="progress"){
                var owner=active;
                data=await owner.Progress(msg);
                if(active!=owner)throw new ReadError("本次登录已结束。");
            }
            else if(op=="archive"){
                var owner=active;
                data=await owner.Local(msg);
                if(active!=owner)throw new ReadError("本次登录已结束。");
            }
            else if(op=="discussionDelay"){
                // Keep pacing outside the forum gate and independent of WebView timer throttling.
#if QA
                await Task.Delay(35);
#else
                await Task.Delay(1100);
#endif
            }
            else if(op=="interact") data=await active.Interact(msg.Obj("payload"));
            else throw new ReadError("无效请求。");
            reply=Json.Write(new{seq=seq,data=data});
        } catch(Exception ex) {reply=Json.Write(new{seq=seq,error=Json.Error(ex)});}
        if(!IsDisposed && browser.CoreWebView2!=null) browser.CoreWebView2.PostWebMessageAsJson(reply);
    }
}
