import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:image_picker/image_picker.dart';
import 'package:we_pei_yang_flutter/commons/network/wpy_dio.dart'
    show DioRequests;
import 'package:we_pei_yang_flutter/feedback/network/feedback_service.dart';

import '../network/canteen_reply_item.dart';
import 'canteen_content_controls.dart';
import 'canteen_ui_helpers.dart';

class CanteenReplyEditor extends StatefulWidget {
  const CanteenReplyEditor({
    super.key,
    this.initial,
    this.replyTo,
    required this.submit,
    this.onCheck,
  });

  final CanteenReplyItem? initial;
  final String? replyTo;
  final VoidCallback? onCheck;
  final Future<void> Function(String content, List<String> images) submit;

  @override
  State<CanteenReplyEditor> createState() => _CanteenReplyEditorState();
}

class _CanteenReplyEditorState extends State<CanteenReplyEditor> {
  late final _content = TextEditingController(text: widget.initial?.content);
  late final _imageKeys = [...?widget.initial?.imageKeys];
  final _newImages = <XFile>[];
  late final int _session;

  @override
  void initState() {
    super.initState();
    _session = CommonPreferences.accountSession.value;
  }

  bool _picking = false;
  bool _sending = false;
  bool _uncertain = false;
  String? _error;

  bool get _busy => _picking || _sending;
  int get _imageCount => _imageKeys.length + _newImages.length;

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    final available = canteenReplyImageLimit - _imageCount;
    if (_busy || available < 1) return;
    setState(() => _picking = true);
    try {
      final picked = await pickCanteenImages(context, maxAssets: available);
      if (!mounted) return;
      setState(() {
        _newImages.addAll(picked.take(available));
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = '无法选择图片，请稍后重试');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<List<String>> _upload() async {
    final form = FormData();
    for (final image in _newImages) {
      form.files.add(MapEntry(
        'images',
        await MultipartFile.fromFile(image.path, filename: image.name),
      ));
    }
    final response = await feedbackPicPostDio.post(
      'upload/image',
      formData: form,
      options: Options(
        extra: {'accountSession': _session},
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

  Future<void> _send() async {
    final content = _content.text.trim();
    if (_busy) return;
    if (content.runes.length > canteenReplyTextLimit) {
      setState(() => _error = '回复正文超过长度限制');
      return;
    }
    if (content.isEmpty && _imageCount == 0) {
      setState(() => _error = '请输入回复或添加图片');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    if (_uncertain && !await confirmCanteenResubmission(context)) {
      if (mounted) setState(() => _sending = false);
      return;
    }
    if (!mounted) return;
    if (_newImages.isNotEmpty) {
      try {
        final keys = await _upload();
        if (keys.length != _newImages.length ||
            keys.any((key) => key.trim().isEmpty)) {
          throw const FormatException('图片上传响应不完整');
        }
        if (!mounted) return;
        setState(() {
          _imageKeys.addAll(keys);
          _newImages.clear();
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _sending = false;
          _error = '图片上传失败，已保留填写内容';
        });
        return;
      }
    }
    try {
      await widget.submit(content, List<String>.of(_imageKeys));
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _uncertain |=
            widget.initial == null && canteenWriteMayHaveSucceeded(error);
        _error = _uncertain
            ? '回复可能已发布，请先核对回复列表'
            : canteenContentError(
                error, widget.initial == null ? '发布回复' : '保存回复');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    final recipient = widget.replyTo;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(
            editing ? '编辑回复' : (recipient == null ? '写回复' : '回复 $recipient')),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _content,
              enabled: !_busy,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  labelText: '回复正文',
                  counterText:
                      '${_content.text.runes.length}/$canteenReplyTextLimit'),
              minLines: 3,
              maxLines: 6,
              maxLength: canteenReplyTextLimit,
            ),
            Wrap(
              spacing: 4,
              children: [
                for (var index = 0; index < _imageKeys.length; index++)
                  InputChip(
                    label: Text('图片 ${index + 1}'),
                    onDeleted: _busy
                        ? null
                        : () => setState(() {
                              _imageKeys.removeAt(index);
                            }),
                  ),
                for (var index = 0; index < _newImages.length; index++)
                  InputChip(
                    label: Text('图片 ${_imageKeys.length + index + 1}'),
                    onDeleted: _busy
                        ? null
                        : () => setState(() {
                              _newImages.removeAt(index);
                            }),
                  ),
              ],
            ),
            if (_imageCount < canteenReplyImageLimit)
              TextButton.icon(
                onPressed: _busy ? null : _pickImages,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text('添加图片（$_imageCount/$canteenReplyImageLimit）'),
              ),
            if (_error case final error?)
              Text(error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          if (_uncertain && widget.onCheck != null)
            TextButton(
                onPressed: _busy ? null : widget.onCheck,
                child: const Text('查看回复列表')),
          FilledButton(
            onPressed: _busy ? null : _send,
            child: Text(_sending
                ? '提交中…'
                : (editing ? '保存修改' : (_uncertain ? '再次发布回复' : '发布回复'))),
          ),
        ],
      ),
    );
  }
}
