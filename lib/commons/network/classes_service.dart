import 'package:dio_cookie_caching_handler/dio_cookie_interceptor.dart';
import 'package:flutter/widgets.dart';
import 'package:mutex/mutex.dart';
import 'package:provider/provider.dart';
import 'package:we_pei_yang_flutter/auth/network/auth_service.dart';
import 'package:we_pei_yang_flutter/commons/extension/extensions.dart';
import 'package:we_pei_yang_flutter/commons/network/classes_backend_service.dart';
import 'package:we_pei_yang_flutter/commons/network/wpy_dio.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/util/toast_provider.dart';
import 'package:we_pei_yang_flutter/gpa/model/gpa_notifier.dart';
import 'package:we_pei_yang_flutter/schedule/model/course_provider.dart';
import 'package:we_pei_yang_flutter/schedule/model/exam_provider.dart';
import 'package:we_pei_yang_flutter/schedule/network/experiment_service.dart';

class _SpiderDio extends DioAbstract {
  @override
  List<Interceptor> interceptors = [
    // CookieManager(CookieJa r()),
    cookieCachedHandler(),
    ClassesErrorInterceptor()
  ];
}

class MajorProjectRestoreException extends WpyDioException {
  MajorProjectRestoreException({String? minorError, String? restoreError})
      : super(
          error: [
            if (minorError != null && minorError.isNotEmpty)
              minorError
            else if (restoreError != null && restoreError.isNotEmpty)
              restoreError,
            '切回主修失败，课表和考表未更新',
          ].join('。'),
        );
}

class ClassesService {
  /// 是否研究生
  static bool isMaster = false;

  /// 是否有辅修
  static bool hasMinor = false;

  /// 学期id
  static String semesterId = '';

  static final spiderDio = _SpiderDio();

  static bool _inProgress = false;

  /// 获取办公网GPA、课表、考表信息
  /// [code] 为空说明用户没有手动填图形验证码
  static Future<void> getClasses(BuildContext context, {String? code}) async {
    if (_inProgress) return;
    _inProgress = true;
    try {
      ToastProvider.running("刷新数据中……");
      var name = CommonPreferences.tjuuname.value;
      var pw = CommonPreferences.tjupasswd.value;
      await login(name, pw, code: code);
      var gpaProvider = Provider.of<GPANotifier>(context, listen: false);
      var courseProvider = Provider.of<CourseProvider>(context, listen: false);
      var examProvider = Provider.of<ExamProvider>(context, listen: false);
      var mtx = Mutex();

      DioException? lastError;
      bool courseUpdated = false;
      void onFailure(DioException e) {
        lastError = e;
        final message = e.error?.toString();
        ToastProvider.error(
            message == null || message.isEmpty ? '刷新失败，请稍后重试' : message);
        mtx.release();
      }

      await mtx.acquire();
      gpaProvider.refreshGPA(onSuccess: mtx.release, onFailure: onFailure);

      await mtx.acquire();
      courseProvider.refreshCourse(
        onSuccess: () {
          courseUpdated = true;
          mtx.release();
        },
        onFailure: onFailure,
      );

      await mtx.acquire();
      if (lastError is MajorProjectRestoreException) return;
      examProvider.refreshExam(onSuccess: mtx.release, onFailure: onFailure);

      await mtx.acquire();
      // 课表失败时保留原缓存，避免把实验课合并到旧课表。
      if (courseUpdated) {
        await ExperimentService.refreshExperiment(courseProvider);
      }
      if (lastError == null) ToastProvider.success("已刷新！");
    } finally {
      _inProgress = false;
    }
  }

  /// 检查办公网连通
  static Future<bool> check({Duration? timeout}) async {
    try {
      var response = await spiderDio.get('https://classes.tju.edu.cn',
          options: Options(sendTimeout: timeout));
      if (response.data.toString().contains('只允许校内访问')) return false;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 登录总流程：填写图形验证码code -> 获取session和lt -> 在后端加密得到rsa -> 进行sso登录 -> 判断本科/研究生
  /// [code] 为空说明用户没有手动填图形验证码
  static Future<void> login(String name, String pw, {String? code}) async {
    var response = await spiderDio.get(
      "https://sso.tju.edu.cn/cas/login",
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        validateStatus: (status) => status! < 400,
        followRedirects: false,
      ),
    );
    // `status == 302` 代表已经登录过
    if (response.statusCode != 302) {
      // 获取session和lt
      var execution =
          response.data.toString().find(r'name="execution" value="(\w+)"');
      var lt = response.data.toString().find(r'name="lt" value="([\w\-]+)"');
      // 获取rsa
      response = await spiderDio.post("https://learning.twt.edu.cn/enc",
          data: FormData.fromMap({'val': name + pw + lt}));
      var rsa = response.data['data'].toString();
      code ??= await ClassesBackendService.ocr();
      // 登录sso
      await _ssoLogin(name, pw, code, execution, lt, rsa);
    }
    await _getIdentity();
    // 刷新学期数据
    await AuthService.getSemesterInfo();
  }

  /// 退出登录
  static Future<void> logout() async {
    await spiderDio.get("https://sso.tju.edu.cn/cas/logout");
    await spiderDio.get('https://sso.tju.edu.cn/cas/login');
  }

  /// 进行sso登录
  static Future<dynamic> _ssoLogin(String name, String pw, String code,
      String execution, String lt, String rsa) async {
    var res = await spiderDio.post(
      "https://sso.tju.edu.cn/cas/login",
      data: {
        'code': code,
        'ul': name.length,
        'pl': pw.length,
        'lt': lt,
        'rsa': rsa,
        "execution": execution,
        "_eventId": "submit",
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        validateStatus: (status) => status! < 400,
        followRedirects: false,
      ),
    );

    if ((res.statusCode == 302) ||
        res.data.toString().contains("var remind_strong_pwd = 'true'")) return;

    ToastProvider.error('检查办公网账号密码是否正确');
    throw WpyDioException(error: '检查账号密码正确');
  }

  static Future<void> _getIdentity() async {
    // 重新确认学期，不沿用之前登录留下的编号
    semesterId = '';
    late Response<dynamic> ret;
    bool redirect = false;
    String url = 'https://classes.tju.edu.cn/eams/dataQuery.action';
    while (true) {
      if (!redirect) {
        ret = await spiderDio.post(
          url,
          data: {'entityId': ''},
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            validateStatus: (status) => status! < 400,
            followRedirects: false,
          ),
        );
      } else {
        ret = await spiderDio.get(
          url,
          options: Options(
            validateStatus: (status) => status! < 400,
            followRedirects: false,
          ),
        );
      }

      if ((ret.statusCode ?? 0) == 302) {
        url = ret.headers.value('location')!;
        redirect = true;
      } else {
        redirect = false;
        break;
      }
    }
    ret = await spiderDio.post(
      url,
      data: {'entityId': ''},
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );

    isMaster = ret.data.toString().contains(' 研究');
    hasMinor = ret.data.toString().contains('辅修');

    ret = await spiderDio.post(
      'https://classes.tju.edu.cn/eams/dataQuery.action',
      data: {"dataType": "semesterCalendar"},
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    final allSemester = ret.data.toString().findArrays(
        "id:([0-9]+),schoolYear:\"([0-9]+)-([0-9]+)\",name:\"(1|2)\"");


    final currentSemester = _currentSemester;
    for (var arr in allSemester) {
      if ("${arr[1]}-${arr[2]} ${arr[3]}" == currentSemester) {
        semesterId = arr[0];
        break;
      }
    }
    if (semesterId.isEmpty) {
      throw WpyDioException(error: '未找到当前学期（$currentSemester），课表未更新');
    }
  }

  static String get _currentSemester {
    final date = DateTime.now();
    final year = date.year;
    final month = date.month;
    if (month > 7)
      return "${year}-${year + 1} 1";
    else if (month < 2)
      return "${year - 1}-${year} 1";
    else
      return "${year - 1}-${year} 2";
  }
}
