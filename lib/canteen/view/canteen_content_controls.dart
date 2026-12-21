import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';

import '../network/canteen_content_actions.dart';
import '../network/canteen_service.dart';
import 'canteen_ui_helpers.dart';
import 'canteen_session_route.dart';

/// 请求确定没有到达服务端：未拿到凭证，或在建立连接、TLS 握手阶段失败。
/// connectionError 也可能发生在请求发出之后，不在此列。
bool canteenRequestNotSent(Object error) =>
    error is CanteenAuthorizationException ||
    error is CanteenCredentialException ||
    (error is DioException &&
        (error.type == DioExceptionType.connectionTimeout ||
            error.type == DioExceptionType.badCertificate));

bool canteenWriteMayHaveSucceeded(Object error) {
  if (canteenRequestNotSent(error)) return false;
  if (error is FormatException || error is TypeError) return true;
  final status = switch (error) {
    DioException e => e.response?.statusCode,
    CanteenApiException e => e.code,
    _ => null,
  };
  return status == null
      ? error is DioException
      : status == 408 || status >= 500;
}

Future<bool> confirmCanteenResubmission(BuildContext context) async =>
    await showCanteenDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('再次提交？'),
        content: const Text('上一次请求可能已经保存。再次提交可能产生重复记录。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('返回核对')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('仍要提交')),
        ],
      ),
    ) ??
    false;

String canteenContentError(Object error, String action) {
  final status = switch (error) {
    DioException failure => failure.response?.statusCode,
    CanteenApiException failure => failure.code,
    _ => null,
  };
  if (error is CanteenAuthorizationException || status == 401) {
    return '请登录微北洋后再试';
  }
  if (error is CanteenCredentialException) {
    return '登录凭证获取失败，请检查网络后重试';
  }
  if (canteenRequestNotSent(error)) return '网络连接失败，请稍后重试';
  return switch (status) {
    403 => '当前账号无法${action}',
    404 || 410 => '这条内容已不可查看',
    409 => '内容状态已变化，请刷新后再试',
    429 => '操作过于频繁，请稍后再试',
    _ => '暂时无法确认${action}结果，请稍后再试',
  };
}

class CanteenContentControls extends StatefulWidget {
  const CanteenContentControls({
    super.key,
    required this.service,
    required this.target,
    required this.targetId,
    this.count,
    this.initialLiked,
    this.loadInitialLike = false,
    this.onLikeChanged,
  });

  final CanteenService service;
  final CanteenContentTarget target;
  final int targetId;
  final int? count;
  final bool? initialLiked;
  final bool loadInitialLike;
  final VoidCallback? onLikeChanged;

  @override
  State<CanteenContentControls> createState() => _CanteenContentControlsState();
}

class _CanteenContentControlsState extends State<CanteenContentControls> {
  CanteenLikeResult? _saved;
  bool? _initialLiked;
  bool _busy = false;
  bool _reported = false;

  @override
  void initState() {
    super.initState();
    if (widget.loadInitialLike && CommonPreferences.isLogin.value) {
      _loadInitialLike();
    }
  }

  Future<bool> _readLiked() async {
    final id = widget.targetId;
    final isReview = widget.target == CanteenContentTarget.review;
    final states = await widget.service.fetchContentLikeStates(
      reviewIds: isReview ? [id] : const [],
      replyIds: isReview ? const [] : [id],
    );
    return (isReview ? states.reviews : states.replies).contains(id);
  }

  Future<void> _loadInitialLike() async {
    try {
      final value = await _readLiked();
      if (mounted) setState(() => _initialLiked = value);
    } catch (_) {
      // 点赞时可以重新读取当前用户的状态。
    }
  }

  bool get _isLoggedIn {
    if (CommonPreferences.isLogin.value) return true;
    _notify('请登录微北洋后再试');
    return false;
  }

  void _notify(String message) =>
      showCanteenToast(context, message, isError: true);

  Future<void> _toggleLike() async {
    if (_busy || !_isLoggedIn) return;
    setState(() => _busy = true);
    try {
      final liked = _saved?.liked ??
          widget.initialLiked ??
          _initialLiked ??
          await _readLiked();
      final result = await widget.service.setContentLike(
        widget.target,
        widget.targetId,
        !liked,
      );
      if (mounted) {
        setState(() => _saved = result);
        widget.onLikeChanged?.call();
      }
    } catch (error) {
      if (mounted) _notify(canteenContentError(error, '点赞'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _report() async {
    if (_reported || !_isLoggedIn) return;
    final done = await showCanteenDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReportDialog(
        submit: (reason, detail) => widget.service.reportContent(
            widget.target, widget.targetId, reason,
            detail: detail),
      ),
    );
    if (mounted && done == true) {
      setState(() => _reported = true);
      _notify('举报已提交');
    }
  }

  @override
  Widget build(BuildContext context) {
    final liked = _saved?.liked ?? widget.initialLiked ?? _initialLiked;
    final count = _saved?.count ?? widget.count;
    final label = liked == true ? '取消点赞' : '点赞';
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton.icon(
          onPressed: _busy ? null : _toggleLike,
          icon: Icon(liked == true ? Icons.thumb_up : Icons.thumb_up_outlined,
              size: 18),
          label: Text(count == null ? label : '$label $count'),
        ),
        if (!_reported)
          IconButton(
            tooltip: '举报',
            onPressed: _report,
            icon: const Icon(Icons.flag_outlined, size: 20),
          ),
      ],
    );
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.submit});

  final Future<void> Function(CanteenReportReason, String) submit;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _detail = TextEditingController();
  CanteenReportReason? _reason;
  String? _error;
  bool _sending = false;
  bool _uncertain = false;

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    if (_detail.text.trim().runes.length > 500) {
      setState(() => _error = '举报说明最多 500 字符');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      if (_uncertain && !await confirmCanteenResubmission(context)) {
        if (mounted) setState(() => _sending = false);
        return;
      }
      if (!mounted) return;
      await widget.submit(reason, _detail.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _uncertain |= canteenWriteMayHaveSucceeded(error);
        _error =
            _uncertain ? '举报可能已收到，再次提交可能重复' : canteenContentError(error, '举报');
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_sending,
        child: AlertDialog(
          title: const Text('举报内容'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<CanteenReportReason>(
                decoration: const InputDecoration(labelText: '举报原因'),
                isExpanded: true,
                items: [
                  for (final reason in CanteenReportReason.values)
                    DropdownMenuItem(value: reason, child: Text(reason.label)),
                ],
                onChanged: _sending
                    ? null
                    : (value) => setState(() => _reason = value),
              ),
              TextField(
                controller: _detail,
                enabled: !_sending,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    labelText: '补充说明（选填）',
                    counterText: '${_detail.text.runes.length}/500'),
                minLines: 2,
                maxLines: 3,
                maxLength: 500,
              ),
              if (_error case final error?)
                Text(error,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
          actions: [
            TextButton(
              onPressed:
                  _sending ? null : () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: _sending || _reason == null ? null : _send,
              child: Text(_sending ? '提交中…' : (_uncertain ? '再次提交举报' : '提交举报')),
            ),
          ],
        ),
      );
}
