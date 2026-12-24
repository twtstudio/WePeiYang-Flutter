using System;
using System.IO;
using System.IO.Pipes;
using System.Text;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Threading.Tasks;
using System.Web.Script.Serialization;

static class Bridge {
    const int MaxLine=8192;
    public static readonly SecurityIdentifier User=WindowsIdentity.GetCurrent().User;
#if QA
    public static readonly string Name="WePeiYang.Read.Tests."+User.Value;
#else
    public static readonly string Name="WePeiYang.Read.1."+User.Value;
#endif
    public static readonly Encoding Utf8=new UTF8Encoding(false);
    public static string Serialize(object value) {return new JavaScriptSerializer().Serialize(value);}
    public static string Error(string message) {return Serialize(new{ok=false,error=message});}
#if CLI
    public static int Main(string[] args) {
        Console.OutputEncoding=Utf8;
        if(args.Length==0 || args[0]=="help" || args[0]=="--help") {
            Console.WriteLine(@"青年湖底 · Windows 客户端工具
wpy status | tabs | notices
wpy local [关键词或 @昵称] [posts|comments|replies] [offset]  本地库进度或本机搜索，每批最多 50 条
wpy list [分区ID，默认0为全站] [页码] [排序]
wpy featured [页码] [排序]
wpy search 关键词 [页码] [排序] [分区ID]
wpy find 关键词 [页码] [排序] [分区ID]   空格同时包含，| 或，- 排除，双引号连续匹配
find 每组每页核对 10 个候选，items 可为空，页数看 pages。最多 3 组。
wpy discuss 关键词 [分区ID，0为全站] [cursor]  分批查评论、楼中楼及校务回复
wpy discuss '@完整昵称' 0 [cursor]  按显示昵称查帖子 postHits 和讨论 items
每批最多 8 个页面，返回本批匹配与累计进度。使用同一关键词、分区及返回的 cursor 继续。
wpy post 帖子ID
wpy comments 帖子ID [页码]
wpy replies 评论ID [页码]
wpy official 校务帖子ID
wpy prepare post 分区ID 标题 正文 [校区 0双校区 1卫津路 2北洋园]
wpy prepare comment 帖子ID 正文
wpy prepare reply 帖子ID 评论ID 正文
wpy send 草稿编号 | cancel 草稿编号
需在 AI 手动开启自动发帖和评论。prepare 只预览，最新的 ticket 五分钟内可使用一次。核对后再 send。
页码从 1 开始。排序 0 按发帖，1 按更新。返回 JSON。demo 为 true 时均为虚构内容。");
            return 0;
        }
        try {
            using(var pipe=new NamedPipeClientStream(".",Name,PipeDirection.InOut,PipeOptions.Asynchronous,TokenImpersonationLevel.Identification)) {
                pipe.Connect(1200);
                var line=Serialize(args);
                if(line.Length>MaxLine){Console.WriteLine(Error("命令过长，未提交。"));return 1;}
                var stream=new StreamWriter(pipe,Utf8){AutoFlush=true};
                stream.WriteLine(line);
                var answer=new StreamReader(pipe,Utf8).ReadLineAsync();
                if(!answer.Wait(48000) || String.IsNullOrEmpty(answer.Result)) throw new IOException();
                Console.WriteLine(answer.Result);
                return answer.Result.StartsWith("{\"ok\":true")?0:1;
            }
        } catch {
            Console.WriteLine(Error(args[0]=="send"?"无法确认是否已提交，请先核对论坛内容，勿自动重发。":"未连接。请先打开微北洋客户端并登录，若已打开请稍后重试。"));
            return 2;
        }
    }
#else
    public static async Task Listen(Func<string[],Task<string>> query) {
        var acl=new PipeSecurity();
        acl.SetAccessRuleProtection(true,false);
        acl.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(WellKnownSidType.NetworkSid,null),PipeAccessRights.FullControl,AccessControlType.Deny));
        acl.AddAccessRule(new PipeAccessRule(User,PipeAccessRights.FullControl,AccessControlType.Allow));
        while(true) {
            try {
                using(var server=new NamedPipeServerStream(Name,PipeDirection.InOut,1,PipeTransmissionMode.Byte,PipeOptions.Asynchronous,8192,8192,acl)) {
                    await server.WaitForConnectionAsync().ConfigureAwait(false);
                    var input=new StreamReader(server,Utf8);
                    var chars=new char[MaxLine+2]; int used=0;
                    while(used<chars.Length) {
                        var pending=input.ReadAsync(chars,used,chars.Length-used);
                        if(await Task.WhenAny(pending,Task.Delay(3000))!=pending || pending.Result==0) break;
                        used+=pending.Result;
                        if(chars[used-1]=='\n') break;
                    }
                    if(used==0 || chars[used-1]!='\n') continue;
                    string reply;
                    try { reply=await query(Json.Read<string[]>(new string(chars,0,used))).ConfigureAwait(false); }
                    catch(Exception e) { reply=Error(Json.Error(e)); }
                    var write=new StreamWriter(server,Utf8){AutoFlush=true}.WriteLineAsync(reply);
                    if(await Task.WhenAny(write,Task.Delay(6000))==write) await write;
                }
            } catch(IOException) { System.Threading.Thread.Sleep(100); }
              catch(Exception) { System.Threading.Thread.Sleep(1000); }
        }
    }
#endif
}
