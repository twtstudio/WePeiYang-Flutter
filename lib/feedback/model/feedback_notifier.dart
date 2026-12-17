import 'dart:io';

import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/util/toast_provider.dart';
import 'package:we_pei_yang_flutter/feedback/network/post.dart';

class NewPostProvider {
  String title = "";
  String content = "";
  int type = 1;
  Department? department;
  Tag? tag;
  ValueNotifier<int> postTypeNotifier = ValueNotifier(0);

  List<File> images = [];
  List<int> masked = [];

  ///标题非空且内容非空为必要，非校务贴或者校务贴时部门不能为空
  bool get check =>
      title.isNotEmpty &&
      content.isNotEmpty &&
      ((type == 1 && department != null) || (type != 1));

  void removeImage(int index) {
    images.removeAt(index);
    masked = [
      for (final i in masked)
        if (i != index) i > index ? i - 1 : i,
    ];
  }

  void clear() {
    title = "";
    content = "";
    type = 1;
    images = [];
    tag = null;
    department = null;
    masked = [];
  }
}

class ScreenshotNotifier extends ChangeNotifier {
  List<int> screenshotList = [];
  int _revision = 0;

  List<int> get list => screenshotList;
  int get revision => _revision;

  void empty() {
    screenshotList = [];
    _revision++;
    notifyListeners();
  }

  void update() {
    _revision++;
    notifyListeners();
  }
}

class NewFloorProvider extends ChangeNotifier {
  int replyTo = 0;
  List<File> images = [];
  String floorSentContent = '';
  bool inputFieldEnabled = false;
  FocusNode focusNode = FocusNode();

  void update() {
    notifyListeners();
  }

  void inputFieldOpenAndReplyTo(int rep) {
    // 负数是刚发送、还没拿到真实 id 的本地楼层，此时回复必然失败
    if (rep < 0) {
      ToastProvider.running('评论正在发送，请稍后再回复');
      return;
    }
    inputFieldEnabled = true;
    replyTo = rep;
    notifyListeners();
  }

  void inputFieldClose() {
    inputFieldEnabled = false;
    notifyListeners();
  }

  void clearAndClose() {
    focusNode.unfocus();
    inputFieldEnabled = false;
    replyTo = 0;
    images = [];
    notifyListeners();
  }
}
