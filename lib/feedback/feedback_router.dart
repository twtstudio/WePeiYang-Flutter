import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/widgets/invisible_watermark.dart';
import 'package:we_pei_yang_flutter/feedback/view/History_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/collection_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/image_view/image_view_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/image_view/local_image_view_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/new_post_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/official_reply_detail_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/open_the_box.dart';
import 'package:we_pei_yang_flutter/feedback/view/person_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/post_detail_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/profile_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/reply_detail_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/report_question_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/search_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/search_result_page.dart';
import 'package:we_pei_yang_flutter/home/view/home_page.dart';
import 'package:we_pei_yang_flutter/home/view/web_views/festival_page.dart';
import 'package:we_pei_yang_flutter/home/view/web_views/summary_page.dart';
import 'package:we_pei_yang_flutter/message/feedback_message_page.dart';
import 'package:we_pei_yang_flutter/message/feedback_notice_page.dart';

class FeedbackRouter {
  static String home = 'feedback/home';
  static String profile = 'feedback/profile';
  static String detail = 'feedback/detail';
  static String commentDetail = 'feedback/comment_detail';
  static String officialCommentDetail = 'feedback/offical_comment_detail';
  static String newPost = 'feedback/new_post';
  static String officialComment = 'feedback/official_comment';
  static String search = 'feedback/search';
  static String searchResult = 'feedback/search_result';
  static String mailbox = 'feedback/mailbox';
  static String imageView = 'feedback/image_view';
  static String localImageView = 'feedback/local_image_view';
  static const forumImageView = 'feedback/forum_image_view';
  static const forumLocalImageView = 'feedback/forum_local_image_view';
  static String report = 'feedback/report';
  static String reportOther = 'feedback/report_other_reason';
  static String notice = 'feedback/notice';
  static String summary = 'feedback/summary';
  static String haitang = 'feedback/haitang';
  static String openBox = 'feedback/openbox';
  static String collection = 'feedback/collection';
  static String person = 'feedback/person';
  static String history = 'feedback/history';

  static Widget _forum(Widget page) => InvisibleWatermarkOverlay(child: page);

  static final Map<String, Widget Function(dynamic arguments)> routers = {
    home: (args) => HomePage(args),
    profile: (_) => ProfilePage(),
    detail: (args) => _forum(PostDetailPage(args)),
    commentDetail: (args) => _forum(ReplyDetailPage(args)),
    officialCommentDetail: (args) => _forum(OfficialReplyDetailPage(args)),
    newPost: (args) => _forum(NewPostPage(args)),
    search: (_) => _forum(SearchPage()),
    searchResult: (args) => _forum(SearchResultPage(args)),
    imageView: (args) => ImageViewPage(args),
    localImageView: (args) => LocalImageViewPage(args),
    forumImageView: (args) => _forum(ImageViewPage(args)),
    forumLocalImageView: (args) => _forum(LocalImageViewPage(args)),
    mailbox: (_) => _forum(FeedbackMessagePage()),
    report: (args) => _forum(ReportQuestionPage(args)),
    notice: (args) => _forum(FeedbackNoticePage(args)),
    summary: (_) =>
        Builder(builder: (context) => FeedbackSummaryPage(context: context)),
    haitang: (args) =>
        Builder(builder: (context) => FestivalPage(args, context: context)),
    openBox: (args) => _forum(OpenBox(args)),
    collection: (_) => _forum(CollectionPage()),
    person: (args) => _forum(PersonPage(args)),
    history: (_) => _forum(HistoryPage()),
  };
}
