// SPDX-License-Identifier: GPL-3.0
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using Map=System.Collections.Generic.Dictionary<string,object>;

partial class Forum {
    sealed class SearchGroup {
        public readonly List<string> words=new List<string>();
        public readonly List<string> excluded=new List<string>();
        public bool literal;
        public string Query {get{return String.Join(" ",words);}}
        public static SearchGroup[] Parse(string input){
            if(input.Length==0 || input.Length>120)throw new ReadError("请输入 1 到 120 个字符的关键词。");
            input=input.Normalize(NormalizationForm.FormKC).Replace('“','"').Replace('”','"');
            if(input.Count(x=>x=='"')%2!=0)throw new ReadError("请补全短语两侧的引号。");
            var group=new SearchGroup();var groups=new List<SearchGroup>{group};
            foreach(Match match in Regex.Matches(input,@"-?""[^""]*""|\||[^\s|""]+")){
                string token=match.Value;
                if(token=="|"){
                    if(groups.Count==3)throw new ReadError("一次最多搜索三组关键词。");
                    group=new SearchGroup();groups.Add(group);continue;
                }
                bool negative=token.StartsWith("-")&&token.Length>1;
                if(negative)token=token.Substring(1);
                if(token.StartsWith("\"")&&!negative)group.literal=true;
                token=token.Trim('"').Trim();
                if(token.Length>2&&token.StartsWith("#")&&token.EndsWith("#"))token=token.Substring(1,token.Length-2);
                if(token.Length==0)continue;
                (negative?group.excluded:group.words).Add(token);
            }
            if(groups.Any(g=>g.words.Count==0))throw new ReadError("每组至少需要一个要查找的词，例如「概率论 期末 -出书」。");
            return groups.ToArray();
        }
        // The service sometimes segments unspaced Chinese queries. Only keep a split
        // when every piece is visible, and never apply it to identifiers like C++.
        static string[] SplitWords(string word,string body){
            if(!Regex.IsMatch(word,@"^[\u3400-\u9fff]{4,24}$"))return null;
            var paths=new string[word.Length+1][];paths[0]=new string[0];
            for(int i=0;i<word.Length;i++){
                if(paths[i]==null)continue;
                for(int j=i+2;j<=word.Length;j++){
                    if(paths[j]!=null && paths[j].Length<=paths[i].Length+1)continue;
                    string part=word.Substring(i,j-i);
                    if(body.Contains(part))paths[j]=paths[i].Concat(new[]{part}).ToArray();
                }
            }
            return paths[word.Length];
        }
        public string[] MatchTerms(Map post){
            return MatchText(Visible(post,"title")+"\n"+Visible(post,"content"));
        }
        public string[] MatchText(string value){
            string text=value.Normalize(NormalizationForm.FormKC);
            Func<string,bool> has=w=>text.IndexOf(w,StringComparison.OrdinalIgnoreCase)>=0;
            if(excluded.Any(has))return null;
            if(words.All(has))return words.ToArray();
            return !literal&&words.Count==1?SplitWords(words[0],text):null;
        }
    }
    static string PostPath(int type,int sort,string term,int page,bool featured=false,string department="",int size=10){
        return "posts?type="+type+"&search_mode="+sort+"&etag="+(featured?"recommend":"")+
            "&content="+Uri.EscapeDataString(term)+"&tag_id=&department_id="+department+"&page_size="+size+"&page="+page;
    }
    async Task<object> FindPosts(string[] a,bool ui){
        var groups=SearchGroup.Parse(Arg(a,1).Trim());
        int page=Number(a,2,1,10000,"1"),sort=Number(a,3,0,1,"0"),type=Number(a,4,0,Int32.MaxValue,"0");
        var terms=new Dictionary<string,string[]>();
        var results=new List<object>();
        int scanned=0,pages=0,candidates=0;
        string newest="",oldest="";
        foreach(var group in groups){
            var data=await Get(PostPath(type,sort,group.Query,page)).ConfigureAwait(false);
            int total=data.N("total");
            candidates+=total;
            pages=Math.Max(pages,(int)Math.Ceiling(total/10.0));
            foreach(var p in data.Rows()){
                scanned++;
                string date=p.S("created_at");
                if(date.Length>=10){
                    date=date.Substring(0,10);
                    if(oldest==""||String.CompareOrdinal(date,oldest)<0)oldest=date;
                    if(String.CompareOrdinal(date,newest)>0)newest=date;
                }
                if(p.N("id")<=0||terms.ContainsKey(p.S("id"))||(type!=0&&p.N("type")!=type))continue;
                var hit=group.MatchTerms(p);
                if(hit==null)continue;
                terms.Add(p.S("id"),hit);results.Add(Post(p,ui));
            }
        }
        return new {page=page,pages=pages,candidates=candidates,scanned=scanned,groups=groups.Length,
            newest=newest,oldest=oldest,terms=terms,items=results};
    }
}
