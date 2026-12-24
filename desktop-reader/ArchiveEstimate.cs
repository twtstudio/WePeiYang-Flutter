// SPDX-License-Identifier: GPL-3.0
using System;
using System.Diagnostics;
using System.Collections.Generic;
using System.Linq;
using Map=System.Collections.Generic.Dictionary<string,object>;

partial class Forum {
    // One in-flight page; count the HTTP + indexing time towards the interval.
    // Keep a rest after slow requests, and slow down for a while after a retry.
    internal static int SyncDelay(long spent,int penalty,bool history=true){
        return (int)Math.Max(history?130:300,(history?330L:900L)+penalty-spent);
    }
    internal sealed partial class Archive {
        readonly Stopwatch clock=Stopwatch.StartNew();
        readonly Queue<long> samples=new Queue<long>();
        int probeTurn;
        internal void RecordPage(){
            lock(this){
                long t=clock.ElapsedMilliseconds;
                if(samples.Count>0 && t-samples.Last()>30000)samples.Clear();
                samples.Enqueue(t);
                if(samples.Count>121)samples.Dequeue();
            }
        }
        // The unfiltered API's total is often just this page's count. Bound the
        // visible tail once by doubling and bisection, then sample eight strata.
        // These reads never move the actual history cursor or enqueue any jobs.
        internal Page EstimatePage(){
            if(Num("ended")!=0||Num("estStop")!=0||Num("history")==0)return null;
            int lo=Num("estLo"),hi=Num("estHi"),i=Num("estBand");
            bool sampling=hi>0&&hi-lo<=64;
            if(sampling&&i>=8)return null;
            int page=sampling?Math.Max(1,(2*i+1)*lo/16):hi>0?(lo+hi)/2:Math.Max(1024,lo*2);
            if(page>131072||Num("estTries")>=30){Set("estStop",1);return null;}
            return new Page{feed="estimate",page=page,kind=sampling?1:0};
        }
        internal void EstimateResult(Page page,Map[] rows){
            Set("estTries",Num("estTries")+1);
            if(rows==null){Set("estStop",1);return;}
            var usable=rows.Where(p=>p.S("e_tag")!="top"&&p.N("id")>0).ToArray();
            if(page.kind==1){
                if(usable.Length>0){
                    AddEstimate("estPosts",usable.Length);
                    AddEstimate("estRoots",usable.Count(p=>p.At("comment_count")==null||p.N("comment_count")>0));
                    AddEstimate("estOfficial",usable.Count(p=>p.N("type")==1));
                    AddEstimate("estComments",usable.Sum(p=>Math.Max(0,p.N("comment_count"))));
                }
                AddEstimate("estBand",1);return;
            }
            if(usable.Length==0){Set("estHi",page.page);return;}
            var signature=String.Join(",",usable.Select(p=>p.S("id")).OrderBy(x=>x));
            if(signature==State("estLast")){Set("estStop",1);return;}
            Set("estLast",signature);
            Set("estLo",page.page);
        }
        void AddEstimate(string key,int n){if(n>0)Set(key,Num(key)+n);}
        object Estimate(int queued){
            int lo=Num("estLo"),hi=Num("estHi"),history=Num("history");
            int posts=Num("estPosts"),roots=Num("estRoots"),official=Num("estOfficial");
            int observed=Num("dailyRoots"),extra=Num("dailyExtra"),ended=Num("ended");
            int units=Num("dailyListUnits"),listCalls=Num("dailyListCalls");
            double minutes=samples.Count<2?0:(samples.Last()-samples.Peek())/60000.0;
            double rate=minutes>0&&clock.ElapsedMilliseconds-samples.Last()<30000?(samples.Count-1)/minutes:0;
            double perThread=observed==0?1:1.0+(double)extra/observed;
            double listCost=units==0?1:(double)listCalls/units;
            double pagesPerList=posts==0?0:listCost+10*(roots*perThread+official)/posts;
            int total=hi>0&&hi-lo<=64&&Num("estStop")==0?(lo+hi)/2:0;
            // Work units are HTTP pages, not documents. Include the queue, and
            // allow for the fact that new posts move the end of the list.
            int left=Math.Max(0,total-history);
            double work=left*pagesPerList+queued*perThread;
            bool ready=total>0&&posts>=30&&observed>=15&&samples.Count>=16&&rate>0&&ended==0&&left>0;
            return new{pagesPerMinute=Math.Round(rate,1),historyPages=total,lower=lo,upper=hi,
                measuredPosts=posts,withComments=roots,official=official,reportedComments=Num("estComments"),
                observedThreads=observed,extraPages=extra,pagesPerList=Math.Round(pagesPerList,2),
                batchCalls=Num("dailyBatches"),listCalls=listCalls,listUnits=units,
                listSize=Num("small0")==0?40:10,commentSize=Num("small1")==0?40:10,replySize=Num("small2")==0?40:10,
                days=ready?Math.Round(work/rate/1440,2):0,hours=ready?Math.Round(work/rate/60,1):0,
                steps=samples.Count,ended=ended};
        }
    }
}
