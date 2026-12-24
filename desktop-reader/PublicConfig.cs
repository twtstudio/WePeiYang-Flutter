// SPDX-License-Identifier: GPL-3.0-or-later
using System;
using System.IO;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

// Fetch only the fixed public upstream file. Never send any credentials, run
// downloaded code, or accept an endpoint from the downloaded configuration.
static class PublicConfig {
    const string FileName="auth_service.dart";
    const string Url="https://raw.githubusercontent.com/twtstudio/WePeiYang-Flutter/37c3090d0e073e750d15c037506755538d4d96d6/lib/auth/network/"+FileName;
    const string Digest="31C9F2BD12F06A5D7CA5EF2DBDA000AE8508567F6B27DBE0FA771CB311BBDAB0";
    static readonly SemaphoreSlim gate=new SemaphoreSlim(1,1);
    static string domain,ticket;
    static string Extract(string source,string field){
        var value=Regex.Match(source,"static const "+field+"\\s*=\\s*\"([^\"]+)\"").Groups[1].Value;
        if(value.Length==0)throw new InvalidDataException();
        return value;
    }
    static bool Verified(byte[] bytes){
        using(var hash=SHA256.Create())
            return BitConverter.ToString(hash.ComputeHash(bytes)).Replace("-","")==Digest;
    }
    static async Task Load(){
        await gate.WaitAsync().ConfigureAwait(false);
        try{
            if(ticket!=null)return;
            var folder=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"WePeiYangReader","PublicConfig");
            var cache=Path.Combine(folder,FileName);
            byte[] bytes=null;
            foreach(string path in new[]{cache,Path.Combine(AppDomain.CurrentDomain.BaseDirectory,FileName)}){
                var file=new FileInfo(path);
                if(file.Exists&&file.Length<=100000){
                    var candidate=File.ReadAllBytes(path);
                    if(Verified(candidate)){bytes=candidate;break;}
                }
            }
            if(bytes==null){
                using(var client=new HttpClient(new HttpClientHandler{AllowAutoRedirect=false,UseCookies=false}){
                    Timeout=TimeSpan.FromSeconds(20),MaxResponseContentBufferSize=100000}){
                    bytes=await client.GetByteArrayAsync(Url).ConfigureAwait(false);
                }
                if(!Verified(bytes))throw new InvalidDataException();
                try{Directory.CreateDirectory(folder);File.WriteAllBytes(cache,bytes);}
                catch(IOException){}catch(UnauthorizedAccessException){}
            }
            var source=Encoding.UTF8.GetString(bytes);
            domain=Extract(source,"DOMAIN");
            ticket=Convert.ToBase64String(Encoding.UTF8.GetBytes(Extract(source,"APP_KEY")+"."+Extract(source,"APP_SECRET")));
        }catch(Exception){
            throw new ReadError("无法加载或校验上游公开配置。请检查 GitHub 连接，或按说明.md 中的离线方法放置 auth_service.dart。");
        }finally{gate.Release();}
    }
    internal static async Task Apply(HttpRequestMessage request){
        if(request.RequestUri.GetLeftPart(UriPartial.Authority)!="https://api.twt.edu.cn")throw new InvalidOperationException();
#if QA
        if(Array.IndexOf(Environment.GetCommandLineArgs(),"--check-config")<0){
            request.Headers.Add("DOMAIN","offline.invalid");
            request.Headers.Add("ticket","offline-test");
            return;
        }
#endif
        await Load().ConfigureAwait(false);
        request.Headers.Add("DOMAIN",domain);
        request.Headers.Add("ticket",ticket);
    }
}
