// SPDX-License-Identifier: GPL-3.0
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

// All SQL is fixed by the caller. Values are copied by SQLite, never interpolated.
sealed class LocalSql:IDisposable {
    const string Library="winsqlite3.dll";
    [DllImport(Library,ExactSpelling=true,CharSet=CharSet.Unicode)]static extern int sqlite3_open16(string file,out IntPtr db);
    [DllImport(Library)]static extern int sqlite3_close_v2(IntPtr db);
    [DllImport(Library,ExactSpelling=true,CharSet=CharSet.Unicode)]static extern int sqlite3_prepare16_v2(IntPtr db,string sql,int n,out IntPtr stmt,IntPtr tail);
    [DllImport(Library,ExactSpelling=true,CharSet=CharSet.Unicode)]static extern int sqlite3_bind_text16(IntPtr stmt,int i,string v,int n,IntPtr destroy);
    [DllImport(Library)]static extern int sqlite3_step(IntPtr stmt);
    [DllImport(Library)]static extern int sqlite3_finalize(IntPtr stmt);
    [DllImport(Library)]static extern int sqlite3_column_count(IntPtr stmt);
    [DllImport(Library)]static extern IntPtr sqlite3_column_text16(IntPtr stmt,int col);
    [DllImport(Library)]static extern IntPtr sqlite3_errmsg16(IntPtr db);
    IntPtr db;
    public LocalSql(string file){
        try{
            Check(sqlite3_open16(file,out db));
            Q("PRAGMA busy_timeout=3000");Q("PRAGMA journal_mode=WAL");
            Q("PRAGMA synchronous=NORMAL");Q("PRAGMA temp_store=MEMORY");
        }catch{Dispose();throw;}
    }
    void Check(int rc){
        if(rc==0)return;
#if QA
        throw new Exception(db==IntPtr.Zero?"sqlite open":Marshal.PtrToStringUni(sqlite3_errmsg16(db)));
#else
        throw new ReadError(rc==13?"磁盘空间不足，已暂停收录。":"本地数据库操作失败，请检查文件权限或磁盘空间。");
#endif
    }
    public List<string[]> Q(string sql,params object[] args){
        if(db==IntPtr.Zero)throw new ObjectDisposedException("index");
        IntPtr st;Check(sqlite3_prepare16_v2(db,sql,-1,out st,IntPtr.Zero));
        try{
            for(int i=0;i<args.Length;i++){
                string arg=Convert.ToString(args[i],System.Globalization.CultureInfo.InvariantCulture);
                Check(sqlite3_bind_text16(st,i+1,arg,arg.Length*2,new IntPtr(-1)));
            }
            var result=new List<string[]>();int rc;
            while((rc=sqlite3_step(st))==100){
                var row=new string[sqlite3_column_count(st)];
                for(int i=0;i<row.Length;i++)row[i]=Marshal.PtrToStringUni(sqlite3_column_text16(st,i))??"";
                result.Add(row);
            }
            if(rc!=101)Check(rc);
            return result;
        }finally{sqlite3_finalize(st);}
    }
    public string One(string sql,params object[] args){
        var rows=Q(sql,args);return rows.Count==0?"":rows[0][0];
    }
    public void Save(Action action){
        Q("BEGIN IMMEDIATE");
        try{action();Q("COMMIT");}catch{try{Q("ROLLBACK");}catch{}throw;}
    }
    public void Dispose(){if(db!=IntPtr.Zero){sqlite3_close_v2(db);db=IntPtr.Zero;}}
}
