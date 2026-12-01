import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';

import '../network/canteen_content_actions.dart';
import '../network/canteen_service.dart';

String canteenContentError(Object error, String action) {
  final status = switch (error) {
    DioException failure => failure.response?.statusCode,
    CanteenApiException failure => failure.code,
    _ => null,
  };
  if (error is CanteenAuthorizationException || status == 401) {
    return '请登录微北洋后再试';
  }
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
  });

  final CanteenService service;
  final CanteenContentTarget target;
  final int targetId;
  final int? count;
  final bool? initialLiked;
  final bool loadInitialLike;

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

  void _notify(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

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
      if (mounted) setState(() => _saved = result);
    } catch (error) {
      if (mounted) _notify(canteenContentError(error, '点赞'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _report() async {
    if (_reported || !_isLoggedIn) return;
    final done = await showDialog<bool>(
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

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.submit(reason, _detail.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = canteenContentError(error, '举报');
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
                decoration: const InputDecoration(labelText: '补充说明（选填）'),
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
              child: Text(_sending ? '提交中…' : '提交举报'),
            ),
          ],
        ),
      );
}
