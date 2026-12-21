import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:we_pei_yang_flutter/commons/network/wpy_dio.dart'
    show DioRequests;
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/feedback/network/feedback_service.dart';

import '../network/canteen_image_submission_item.dart';
import '../network/canteen_service.dart';
import 'canteen_content_controls.dart';
import 'canteen_ui_helpers.dart';

class CanteenImageSubmissionDialog extends StatefulWidget {
  const CanteenImageSubmissionDialog({
    super.key,
    required this.dishName,
    required this.submit,
    this.onCheckMySubmissions,
    this.initialUploadedKeys = const [],
    this.uploadImages,
  });

  final String dishName;
  final Future<List<CanteenImageSubmissionItem>> Function(List<String> keys)
      submit;
  final VoidCallback? onCheckMySubmissions;
  final List<String> initialUploadedKeys;
  final Future<List<String>> Function(List<XFile> files, int session)?
      uploadImages;

  @override
  State<CanteenImageSubmissionDialog> createState() =>
      _CanteenImageSubmissionDialogState();
}

class _CanteenImageSubmissionDialogState
    extends State<CanteenImageSubmissionDialog> {
  late final _uploadedKeys = [...widget.initialUploadedKeys];
  final _pendingFiles = <XFile>[];
  late final int _session;

  bool _picking = false;
  bool _sending = false;
  bool _uncertain = false;
  String? _error;

  bool get _busy => _picking || _sending;
  int get _imageCount => _uploadedKeys.length + _pendingFiles.length;

  @override
  void initState() {
    super.initState();
    _session = CommonPreferences.accountSession.value;
  }

  Future<void> _pickImages() async {
    final available = canteenDishImageSubmissionLimit - _imageCount;
    if (_busy || available < 1) return;
    setState(() => _picking = true);
    try {
      final picked = await pickCanteenImages(context, maxAssets: available);
      if (!mounted) return;
      setState(() {
        _pendingFiles.addAll(picked.take(available));
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = '无法选择图片，请稍后重试');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<List<String>> _defaultUpload(List<XFile> files, int session) async {
    final form = FormData();
    for (final image in files) {
      form.files.add(MapEntry(
        'images',
        await MultipartFile.fromFile(image.path, filename: image.name),
      ));
    }
    final response = await feedbackPicPostDio.post(
      'upload/image',
      formData: form,
      options: Options(
        extra: {'accountSession': session},
        sendTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
      ),
    );
    if (response.data case {'data': {'urls': List<Object?> urls}}
        when urls.every((item) => item is String)) {
      return urls.cast<String>();
    }
    throw const FormatException('图床响应缺少图片标识');
  }

  String _formatSubmitError(Object error) {
    final http = switch (error) {
      DioException failure => failure.response?.statusCode,
      CanteenApiException failure => failure.httpStatus,
      CanteenResponseFormatException failure => failure.httpStatus,
      _ => null,
    };
    final code = switch (error) {
      CanteenApiException failure => failure.code,
      DioException(response: Response(data: {'code': int code})) => code,
      _ => null,
    };
    final status = http != null && http >= 400 ? http : code;
    if (error is CanteenAuthorizationException || status == 401) {
      return '请登录微北洋后再投稿图片';
    }
    if (error is CanteenCredentialException) {
      return '登录凭证获取失败，图片未投稿，请检查网络后重试';
    }
    if (canteenRequestNotSent(error)) {
      return '网络连接失败，图片未投稿，请稍后重试';
    }
    return switch (status) {
      403 => '当前账号没有投稿图片的权限',
      404 => '该菜品当前暂不可投稿',
      409 => '该菜品待审核图片已满（最多 3 张），请稍后再试',
      429 => '今日对该菜品的投稿次数已达上限（每日最多 3 张）',
      400 || 422 => '投稿图片不符合要求，请重新选择后再试',
      _ => '投稿可能已收到，请先在「我的图片投稿」核对后再决定是否重交',
    };
  }

  Future<void> _send() async {
    if (_busy || _imageCount == 0) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    if (_uncertain && !await confirmCanteenResubmission(context)) {
      if (mounted) setState(() => _sending = false);
      return;
    }
    if (!mounted) return;

    if (_pendingFiles.isNotEmpty) {
      try {
        final upload = widget.uploadImages ?? _defaultUpload;
        final keys = await upload(List<XFile>.of(_pendingFiles), _session);
        if (keys.length != _pendingFiles.length ||
            keys.any((key) => key.trim().isEmpty)) {
          throw const FormatException('图片上传响应不完整');
        }
        if (!mounted) return;
        setState(() {
          _uploadedKeys.addAll(keys);
          _pendingFiles.clear();
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _sending = false;
          _error = '图片上传失败，请重试';
        });
        return;
      }
    }

    try {
      final created = await widget.submit(List<String>.of(_uploadedKeys));
      if (mounted) Navigator.of(context).pop(created.length);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _uncertain |= canteenWriteMayHaveSucceeded(error);
        _error = _formatSubmitError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: const Text('投稿菜品图片'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('为「${widget.dishName}」补充实拍图片，管理员审核通过后可展示在菜品页。'),
            const SizedBox(height: 6),
            Text(
              '每次最多 $canteenDishImageSubmissionLimit 张，同一菜品每日最多投稿 $canteenDishImageSubmissionLimit 张。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            if (_imageCount > 0)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (var index = 0; index < _uploadedKeys.length; index++)
                    InputChip(
                      label: Text('已上传 ${index + 1}'),
                      onDeleted: _busy
                          ? null
                          : () => setState(() {
                                _uploadedKeys.removeAt(index);
                              }),
                    ),
                  for (var index = 0; index < _pendingFiles.length; index++)
                    InputChip(
                      label: Text('图片 ${_uploadedKeys.length + index + 1}'),
                      onDeleted: _busy
                          ? null
                          : () => setState(() {
                                _pendingFiles.removeAt(index);
                              }),
                    ),
                ],
              ),
            if (_imageCount < canteenDishImageSubmissionLimit)
              TextButton.icon(
                onPressed: _busy ? null : _pickImages,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text('选择图片（$_imageCount/$canteenDishImageSubmissionLimit）'),
              ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          if (_uncertain && widget.onCheckMySubmissions != null)
            TextButton(
              onPressed: _busy ? null : widget.onCheckMySubmissions,
              child: const Text('查看我的投稿'),
            ),
          FilledButton(
            onPressed: _busy || _imageCount == 0 ? null : _send,
            child: Text(
              _sending ? '提交中…' : (_uncertain ? '再次投稿' : '提交投稿'),
            ),
          ),
        ],
      ),
    );
  }
}
