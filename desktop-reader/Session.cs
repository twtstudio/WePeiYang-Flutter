// SPDX-License-Identifier: GPL-3.0
using System;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;
using Map=System.Collections.Generic.Dictionary<string,object>;

sealed class InvalidSession : ReadError {
    public InvalidSession() : base("已保存的登录状态失效，请重新登录。") {}
}

// Only the native client reads these fields. Neither the WebView nor the pipe receives the token.
static class SessionStore {
#if QA
    internal static readonly string FileName=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"fake-session.bin");
#else
    static readonly string FileName=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "WePeiYangReader","session.bin");
#endif
    static readonly byte[] Purpose=Encoding.UTF8.GetBytes("WePeiYangReader/Session/v1");
    public static void Forget(){
        try{File.Delete(FileName);}
        catch(DirectoryNotFoundException){}
        catch(Exception){throw new ReadError("未能清除本机登录记录，请检查文件权限后重试。");}
    }
    public static Map Load(){
        byte[] plain=null;
        try{
            var cipher=File.ReadAllBytes(FileName);
            plain=ProtectedData.Unprotect(cipher,Purpose,DataProtectionScope.CurrentUser);
            var fields=Json.Read<Map>(Encoding.UTF8.GetString(plain));
            if(String.IsNullOrWhiteSpace(fields.S("auth")))throw new InvalidSession();
            return fields;
        }catch(FileNotFoundException){return null;}
        catch(DirectoryNotFoundException){return null;}
        catch(CryptographicException){throw new InvalidSession();}
        catch(ArgumentException){throw new InvalidSession();}
        catch(InvalidOperationException){throw new InvalidSession();}
        finally{if(plain!=null)Array.Clear(plain,0,plain.Length);}
    }
    public static void Save(string auth,string school,bool share){
        if(String.IsNullOrWhiteSpace(auth))throw new InvalidSession();
        var plain=Encoding.UTF8.GetBytes(Json.Write(new {auth=auth,school=school,share=share}));
        string tmp=FileName+"."+Guid.NewGuid().ToString("N")+".tmp";
        try{
            var cipher=ProtectedData.Protect(plain,Purpose,DataProtectionScope.CurrentUser);
            Directory.CreateDirectory(Path.GetDirectoryName(FileName));
            File.WriteAllBytes(tmp,cipher);
            if(File.Exists(FileName))File.Replace(tmp,FileName,null);
            else File.Move(tmp,FileName);
        }catch(Exception){
            throw new ReadError("未能保存登录状态，请检查本机存储空间和文件权限。");
        }finally{
            Array.Clear(plain,0,plain.Length);
            try{File.Delete(tmp);}catch(IOException){}catch(UnauthorizedAccessException){}
        }
    }
}

partial class Forum {
    // null denotes a temporary login. The preference belongs to this saved session only.
    internal bool? SavedSharing {get;private set;}
    internal void Remember(bool enable,bool share){
        if(demo)throw new ReadError("离线示例不保存登录状态。");
        if(enable)SessionStore.Save(auth,schoolNumber,share);
        else SessionStore.Forget();
        SavedSharing=enable?(bool?)share:null;
    }
    internal async Task<bool> Restore(){
        if(demo)return false;
        var saved=SessionStore.Load();
        if(saved==null)return false;
        auth=saved.S("auth");schoolNumber=saved.S("school");
        await Exchange(true).ConfigureAwait(false);
        // Older saved logins have no share flag. Require an explicit boolean true.
        SavedSharing=Object.Equals(saved.At("share"),true);
        return true;
    }
}
