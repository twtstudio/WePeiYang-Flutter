// SPDX-License-Identifier: GPL-3.0
using System;
using System.IO;
using System.Diagnostics;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Security.Cryptography;
using System.Threading;
using System.Threading.Tasks;
using Map=System.Collections.Generic.Dictionary<string,object>;

// Only HandleMessage in the local WebView can reach these operations.
static class Campus {
    internal static string Link(string key){
        switch(key){
        case "course":return "https://i.twt.edu.cn/course/";
        case "news":return "https://news.twt.edu.cn/";
        case "wiki":return "https://wiki.tjubot.cn/";
        case "library":return "https://www.lib.tju.edu.cn/";
        case "eams":return "https://classes.tju.edu.cn/";
        case "schedule":return "https://classes.tju.edu.cn/eams/courseTableForStd!index.action";
        case "grades":return "https://classes.tju.edu.cn/eams/teach/grade/course/person!historyCourseGrade.action?projectType=MAJOR";
        case "exams":return "https://classes.tju.edu.cn/eams/stdExamTable!examTable.action";
        default:throw new ReadError("未知的校园入口。");
        }
    }
#if QA
    internal static string LastLink;
#endif
    internal static void Open(string key){
        string url=Link(key);
#if QA
        LastLink=url;
#else
        try{Process.Start(new ProcessStartInfo(url){UseShellExecute=true});}
        catch{throw new ReadError("浏览器未能打开，请检查 Windows 默认浏览器设置。");}
#endif
    }

    // Public study-room data uses a separate cookie-free client, without forum headers.
    static readonly HttpClient rooms=new HttpClient(new HttpClientHandler{
        AllowAutoRedirect=false,UseCookies=false,AutomaticDecompression=DecompressionMethods.GZip|DecompressionMethods.Deflate
    }) {BaseAddress=new Uri("https://selfstudy.twt.edu.cn/"),Timeout=TimeSpan.FromSeconds(10),MaxResponseContentBufferSize=1000000};
    internal static async Task<object> Study(Map m,bool demo,CancellationToken token){
        string path="campus";
        int campus=m.N("campus"),building=m.N("building"),period=m.N("period");
        if(campus>0)path="campus/"+campus+"/building";
        if(building>0){
            DateTime date;
            if(period<1||period>12||!DateTime.TryParseExact(m.S("date"),"yyyy-MM-dd",System.Globalization.CultureInfo.InvariantCulture,System.Globalization.DateTimeStyles.None,out date))
                throw new ReadError("请选择日期和节次。");
            path="building/"+building+"/room/session/"+period+"/date/"+m.S("date");
        }
#if QA
        demo=true;
#endif
        if(demo){
            if(building>0)return new[]{new{id=1,name="101",free=true},new{id=2,name="102",free=false}};
            if(campus>0)return new[]{new{id=38,name="47楼"},new{id=39,name="58楼"},new{id=4,name="一教（44楼）"},new{id=16,name="二教（45楼、46楼）"},new{id=9,name="化（50楼）"}};
            return new[]{new{id=1,name="北洋园校区"},new{id=2,name="卫津路校区"}};
        }
        using(var response=await rooms.GetAsync(path,token).ConfigureAwait(false)){
            if(response.IsSuccessStatusCode){
                var data=Json.Read<Map>(await response.Content.ReadAsStringAsync().ConfigureAwait(false));
                if(data.N("code")==10000&&data.At("data") is System.Collections.IList)return data.At("data");
            }
            throw new ReadError("自习室数据暂不可用，请稍后重试。");
        }
    }
}

partial class Forum {
    object demoCourses;
    internal Task<object> Study(Map m){return Campus.Study(m,demo,lifetime.Token);}
    internal object Courses(Map m){
        var items=m.At("courses") as System.Collections.IList;
        if(demo){if(items!=null)demoCourses=items;return demoCourses;}
        if(String.IsNullOrWhiteSpace(schoolNumber))throw new ReadError("缺少账号标识，请重新登录后使用本地课表。");
        string folder=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"WePeiYangReader","Schedules");
#if QA
        folder=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"test-schedules");
#endif
        byte[] key;
        using(var hash=SHA256.Create())key=hash.ComputeHash(Encoding.UTF8.GetBytes("WPY/Courses/v1/"+schoolNumber));
        string path=Path.Combine(folder,BitConverter.ToString(key).Replace("-","")+".bin");
        if(items==null){
            if(!File.Exists(path))return new object[0];
            var bytes=ProtectedData.Unprotect(File.ReadAllBytes(path),key,DataProtectionScope.CurrentUser);
            return Json.Read<object[]>(Encoding.UTF8.GetString(bytes));
        }
        var plain=Encoding.UTF8.GetBytes(Json.Write(items));
        if(plain.Length>500000)throw new ReadError("本地课表过大，请先清理过期课程。");
        Directory.CreateDirectory(folder);
        var tmp=path+Guid.NewGuid().ToString("N");
        try{
            File.WriteAllBytes(tmp,ProtectedData.Protect(plain,key,DataProtectionScope.CurrentUser));
            if(File.Exists(path))File.Replace(tmp,path,null);else File.Move(tmp,path);
        }finally{if(File.Exists(tmp))File.Delete(tmp);}
        return true;
    }
}
