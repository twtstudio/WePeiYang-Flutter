// Fictional, offline data. Exercise the same field mapping as the online client.
using System;
using System.Linq;
using System.Web;
using Map = System.Collections.Generic.Dictionary<string,object>;
static class Examples {
    static readonly string[][] posts={
        new[]{"2","自习","图书馆里，哪一扇窗最适合读书？","最近开始每天带一本书去图书馆。上周坐在靠湖的窗边，下午四点多，阳光刚好落到桌角。\n\n想找一个安静、有插座、能看到树的座位。大家还有什么喜欢的角落吗？北洋园和卫津路都可以。","湖边散步"},
        new[]{"3","选课","想选一门通识课，大家有什么建议？","想在专业课之外学点新的东西，在摄影和建筑之间犹豫。有没有同学愿意分享一下自己的选课思路？","晚风来信"},
        new[]{"1","校园服务","建议在湖边增加自行车停车指引","经过湖边时经常找不到停车区域，建议在路口增加几块小指示牌。","夏木"},
        new[]{"2","运动","找搭子，周末一起绕湖慢跑","从图书馆门口出发，配速随意，跑两圈就收工，有人一起吗？","风筝线"},
        new[]{"3","学习","概率论复习，你们怎么整理错题？","我把同一个知识点下的典型错误单独列了一页，复习的时候感觉快多了。","半杯乌龙"},
        new[]{"2","摄影","今天的晚霞像一幅水彩画","刚好在桥上看到，湖面是金色的。","北洋拾光"}
    };
    static Map Row(int n) {
        var p=posts[n%posts.Length];
        return new Map{{"id",8001+n},{"title",p[2]},{"type",int.Parse(p[0])},{"content",p[3]},{"nickname",p[4]},
            {"tag",new Map{{"name",p[1]}}},{"created_at","2026-09-0"+(8-n%6)+"T15:2"+(8-n%6)+":00+08:00"},
            {"user_info",new{level=new[]{24,44,36,49,60,27}[n]}},{"e_tag",n==0?"top":""},{"fav_count",5},
            {"comment_count",n==0?4:0},{"like_count",27-n%6*4},{"visit_count",321-n%6*33},{"uid",99229}};
    }
    static Map Floor(int id,string who,string text) {
        return new Map{{"id",id},{"nickname",who},{"user_info",new{level=id%2==1?49:38}},{"content",text},{"created_at","2026-09-08T16:12:00+08:00"},{"like_count",id%7}};
    }
    static Map List(params object[] list) {return new Map{{"list",list},{"total",1}};}
    public static Map Fetch(string path) {
        var u=new Uri("https://example.invalid/"+path);
        var q=HttpUtility.ParseQueryString(u.Query);
        var sub=Floor(33,"湖边散步","谢谢！打算明天就去看看。");
        switch(u.AbsolutePath) {
        case "/posttypes":return List(new{id=2,name="青年湖底"},new{id=1,name="校务专区"},new{id=3,name="学习新知"},new{id=10,name="Bugs反馈"},new{id=4,name="交友恋爱"},new{id=13,name="美食专区"},new{id=6,name="摆摊"});
        case "/user":return new Map{{"user",new{id=1234,nickname="湖边散步",level_point=1367,level_info=new{level=41,cur_level_point=1306,next_level_point=1411}}}};
        case "/tag/recommend":return new Map{{"tag",new{name="图书馆"}}};
        case "/banners":return List();
        case "/departments":return List(new{id=1,name="示例部门"});
        case "/posts/user":return List(Row(0));
        case "/posts/history":return List(Row(2),Row(0),Row(1));
        case "/posts/fav":return List(Row(1),Row(0));
        case "/message/count":return new Map{{"count",new{like=2,floor=0,reply=0,notice=0}}};
        case "/message/likes":return List(new{type=1,post=Row(0),floor=sub},new{type=0,post=Row(1)});
        case "/message/floors":return List(new{post=Row(0),floor=Floor(32,"松果","我喜欢雨天的图书馆。")});
        case "/message/replys":return List(new{post=Row(2),reply=Floor(50,"示例部门","谢谢反馈。")});
        case "/message/notices":return List(new{title="青年湖底",content="这是一条示例通知。",sender="示例部门"});
        case "/posts":
            var rows=Enumerable.Range(0,6).Select(Row).Where(p=>(q["type"]=="0" || p.S("type")==q["type"]) &&
                (p.S("title")+p.S("content")).Contains(q["content"])).ToArray();
            if(q["search_mode"]=="0") Array.Reverse(rows);
            return List(rows);
        case "/post":
            int n=int.Parse(q["id"])-8001;
            if(n<0||n>=6) throw new ReadError("示例模式可查看 #MP8001 至 #MP8006。");
            return new Map{{"post",Row(n)}};
        case "/floors":
            if(q["post_id"]!="8001" || q["page"]!="1") return List();
            var first=Floor(31,"一只白鹭","试试靠东侧的长桌，上午树影会落在窗台上，很安静。");
            if(q["only_owner"]=="1") return List();
            first["sub_floor_cnt"]=2; first["sub_floors"]=new[]{sub};
            return List(first,Floor(32,"松果","我喜欢雨天去靠窗的位置，听雨声看书特别舒服。"));
        case "/floor/replys":return q["page"]=="0"?List(sub,Floor(34,"一只白鹭","记得带充电线。")):List();
        case "/post/replys":return List(Floor(50,"示例部门","谢谢你的反馈，我们会留意这处路口。"));
        case "/message/notices/department":return List(new{title="这是离线演示公告",sender="示例部门",id=7,content="此处展示校务公告。登录后可查看账号有权访问的内容。",created_at="2026-09-08"});
        default: throw new ReadError("没有相应的示例。");
        }
    }
    public static Map Response(string path) { return Json.Read<Map>(Json.Write(Fetch(path))); }
}
