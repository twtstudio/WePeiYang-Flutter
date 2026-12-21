import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

import '../network/canteen_content_actions.dart';
import '../network/canteen_reply_item.dart';
import '../network/canteen_service.dart';
import 'canteen_content_controls.dart';
import 'canteen_reply_editor.dart';
import 'canteen_session_route.dart';
import 'canteen_ui_helpers.dart';

class CanteenReviewReplies extends StatefulWidget {
  const CanteenReviewReplies({
    super.key,
    required this.reviewId,
    required this.service,
    required this.header,
    this.rootReplyId,
    this.account,
    this.onChanged,
    this.readOnly = false,
  });

  final int reviewId;
  final CanteenService service;
  final Widget header;
  final int? rootReplyId;
  final Future<CanteenAccount?>? account;
  final VoidCallback? onChanged;
  final bool readOnly;

  @override
  State<CanteenReviewReplies> createState() => _CanteenReviewRepliesState();
}

class _CanteenReviewRepliesState extends State<CanteenReviewReplies> {
  final _replies = <CanteenReplyItem>[];
  final _replyIds = <int>{};
  final _liked = <int, bool>{};
  late final _account = widget.account ?? _readAccount();
  int _nextPage = 1;
  int _generation = 0;
  bool _hasMore = true;
  bool _loading = false;
  bool _failed = false;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _loadNext();
  }

  bool _canShow(CanteenReplyItem reply, int? rootId) {
    if ((!reply.isEnabled && !reply.isTombstone) ||
        (reply.reviewId != null && reply.reviewId != widget.reviewId)) {
      return false;
    }
    if (rootId == null) {
      return reply.parentReplyId == null && reply.rootReplyId == null;
    }
    return reply.id != rootId &&
        (reply.rootReplyId == null || reply.rootReplyId == rootId);
  }

  Future<void> _loadNext({bool refresh = false}) async {
    if (!refresh && (_loading || !_hasMore)) return;
    if (refresh) ++_generation;
    final generation = _generation;
    final rootId = widget.rootReplyId;
    final pageNumber = refresh ? 1 : _nextPage;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = rootId == null
          ? await widget.service
              .fetchReviewReplies(widget.reviewId, page: pageNumber)
          : await widget.service.fetchReplyChildren(rootId, page: pageNumber);
      if (!mounted || generation != _generation) return;
      final visible = page.items.where((reply) => _canShow(reply, rootId));
      setState(() {
        if (refresh) {
          _replies.clear();
          _replyIds.clear();
          _liked.clear();
        }
        for (final reply in visible) {
          final id = reply.id;
          if (id == null || _replyIds.add(id)) _replies.add(reply);
        }
        _nextPage = page.page + 1;
        _hasMore = page.page < page.totalPages;
        _loading = false;
      });
      await _loadLikes(visible, generation);
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        if (refresh) {
          _nextPage = 1;
          _hasMore = true;
        }
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<CanteenAccount?> _readAccount() async {
    if (!CommonPreferences.isLogin.value) return null;
    try {
      return await widget.service.fetchCurrentUser();
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadLikes(
      Iterable<CanteenReplyItem> replies, int generation) async {
    if (!CommonPreferences.isLogin.value) return;
    final ids = {
      for (final reply in replies)
        if (!reply.isTombstone && reply.id != null) reply.id!,
    };
    if (ids.isEmpty) return;
    try {
      final response =
          await widget.service.fetchContentLikeStates(replyIds: ids);
      if (!mounted || generation != _generation) return;
      setState(() {
        for (final id in ids) {
          _liked[id] = response.replies.contains(id);
        }
      });
    } catch (_) {
      // 仍可阅读回复，点击点赞时会重新查询状态。
    }
  }

  void _notify(String message) {
    final isSuccess = message == '回复已删除' ||
        message == '回复已发布' ||
        message == '回复已更新';
    showCanteenToast(
      context,
      message,
      isSuccess: isSuccess,
      isError: !isSuccess,
    );
  }

  bool _requireLogin() {
    if (CommonPreferences.isLogin.value) return true;
    _notify('请登录微北洋后再试');
    return false;
  }

  Future<void> _editOrReply(
      {CanteenReplyItem? parent, CanteenReplyItem? editing}) async {
    if (!_requireLogin()) return;
    if (editing != null &&
        editing.imageKeys.length < editing.imageUrls.length) {
      _notify('原图片信息不完整，请刷新后再编辑');
      return;
    }
    final editingId = editing?.id;
    var checked = false;
    CanteenReplyItem? updated;
    final saved = await showCanteenDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CanteenReplyEditor(
        initial: editing,
        onCheck: () {
          checked = true;
          final rootId =
              widget.rootReplyId ?? parent?.rootReplyId ?? parent?.id;
          Navigator.of(context).push(CanteenPaneRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('核对回复')),
              body: CanteenReviewReplies(
                reviewId: widget.reviewId,
                rootReplyId: rootId,
                service: widget.service,
                header: const SizedBox.shrink(),
                readOnly: true,
              ),
            ),
          ));
        },
        replyTo: parent?.authorNickname,
        submit: (content, images) async {
          if (editingId == null) {
            await widget.service.createReply(
              widget.reviewId,
              content: content,
              images: images,
              parentReplyId: parent?.id ?? widget.rootReplyId,
            );
          } else {
            updated = await widget.service
                .updateReply(editingId, content: content, images: images);
          }
        },
      ),
    );
    if (!mounted) return;
    if (saved != true) {
      if (checked) {
        widget.onChanged?.call();
        await _loadNext(refresh: true);
      }
      return;
    }
    if (updated case final reply?) {
      final index = _replies.indexWhere((item) => item.id == editingId);
      if (index >= 0) {
        setState(() {
          if (_canShow(reply, widget.rootReplyId)) {
            _replies[index] = reply;
          } else {
            _replies.removeAt(index);
          }
        });
      }
    }
    widget.onChanged?.call();
    _notify(editing == null ? '回复已提交' : '回复已更新');
    await _loadNext(refresh: true);
  }

  Future<void> _deleteReply(CanteenReplyItem reply, int id) async {
    if (_deleting || !_requireLogin()) return;
    final confirmed = await showCanteenDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除回复'),
        content: const Text('确定删除这条回复吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _deleting) return;
    setState(() => _deleting = true);
    try {
      await widget.service.deleteReply(id);
    } catch (error) {
      if (mounted) _notify(canteenContentError(error, '删除回复'));
      return;
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
    if (!mounted) return;
    setState(() {
      final index = _replies.indexWhere((item) => item.id == id);
      if (index < 0) return;
      if (widget.rootReplyId == null &&
          ((reply.childReplyCount ?? 0) > 0 || reply.childPreview.isNotEmpty)) {
        _replies[index] = CanteenReplyItem(
          id: id,
          reviewId: reply.reviewId,
          isTombstone: true,
          childReplyCount: reply.childReplyCount,
          childPreview: reply.childPreview,
        );
      } else {
        _replies.removeAt(index);
      }
    });
    widget.onChanged?.call();
    _notify('回复已删除');
    await _loadNext(refresh: true);
  }

  Future<void> _openThread(CanteenReplyItem root, int rootId) async {
    var changed = false;
    await Navigator.of(context).push(
      CanteenPaneRoute<void>(
        builder: (context) {
          final theme = WpyTheme.of(context);
          final background = theme.get(WpyColorKey.primaryBackgroundColor);
          return Scaffold(
            backgroundColor: background,
            appBar: AppBar(
              title: const Text('楼内回复'),
              backgroundColor: background,
              foregroundColor: theme.get(WpyColorKey.basicTextColor),
            ),
            body: SafeArea(
              child: CanteenReviewReplies(
                reviewId: widget.reviewId,
                service: widget.service,
                rootReplyId: rootId,
                account: _account,
                onChanged: () => changed = true,
                header: _ReplyCard(reply: root),
              ),
            ),
          );
        },
      ),
    );
    if (mounted && changed) {
      widget.onChanged?.call();
      await _loadNext(refresh: true);
    }
  }

  Widget _buildReply(CanteenReplyItem reply, int? ownerUid) {
    final id = reply.id;
    final isRoot = widget.rootReplyId == null;
    final previews = isRoot && id != null
        ? reply.childPreview
            .where((child) => _canShow(child, id))
            .toList(growable: false)
        : const <CanteenReplyItem>[];
    final interactive = !widget.readOnly && id != null && !reply.isTombstone;
    final owned =
        interactive && ownerUid != null && reply.authorUid == ownerUid;
    return _ReplyCard(
      key: id == null ? null : ValueKey(id),
      reply: reply,
      previews: previews,
      onOpenThread: !widget.readOnly &&
              isRoot &&
              id != null &&
              (previews.isNotEmpty || (reply.childReplyCount ?? 0) > 0)
          ? () => _openThread(reply, id)
          : null,
      controls: !interactive
          ? null
          : Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                CanteenContentControls(
                  key: ValueKey((id, _generation)),
                  service: widget.service,
                  target: CanteenContentTarget.reply,
                  targetId: id,
                  count: reply.likeCount,
                  initialLiked: _liked[id],
                ),
                TextButton(
                  onPressed: () => _editOrReply(parent: reply),
                  child: const Text('回复'),
                ),
                if (owned) ...[
                  TextButton(
                    onPressed:
                        _deleting ? null : () => _editOrReply(editing: reply),
                    child: const Text('编辑'),
                  ),
                  TextButton(
                    onPressed: _deleting ? null : () => _deleteReply(reply, id),
                    child: const Text('删除'),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _footer(Color secondary) {
    if (_loading) {
      return const CanteenLoadingIndicator(semanticsLabel: '正在加载回复');
    }
    if (_failed || _hasMore) {
      return Center(
        child: TextButton(
          onPressed: () => _loadNext(refresh: _failed && _nextPage == 1),
          child: Text(_failed ? '回复加载失败，点击重试' : '加载更多回复'),
        ),
      );
    }
    if (_replies.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text('暂无回复', style: TextStyle(color: secondary)),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final text = theme.get(WpyColorKey.basicTextColor);
    final secondary = theme.get(WpyColorKey.secondaryTextColor);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: FutureBuilder<CanteenAccount?>(
          future: _account,
          builder: (context, account) => CanteenInfiniteScroll(
            hasMore: _hasMore,
            loading: _loading,
            hasError: _failed,
            onLoadMore: _loadNext,
            child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _replies.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    widget.header,
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('回复',
                              style: TextStyle(
                                color: text,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              )),
                          if (!widget.readOnly)
                            TextButton.icon(
                              onPressed: _editOrReply,
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: Text(
                                  widget.rootReplyId == null ? '写回复' : '回复此楼'),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              }
              if (index == _replies.length + 1) return _footer(secondary);
              return _buildReply(_replies[index - 1], account.data?.uid);
            },
          ),
          ),
        ),
      ),
    );
  }
}

class _ReplyCard extends StatelessWidget {
  const _ReplyCard({
    super.key,
    required this.reply,
    this.previews = const [],
    this.onOpenThread,
    this.controls,
  });

  final CanteenReplyItem reply;
  final List<CanteenReplyItem> previews;
  final VoidCallback? onOpenThread;
  final Widget? controls;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final count = reply.childReplyCount ?? 0;
    return Card(
      color: theme.get(WpyColorKey.secondaryBackgroundColor),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ReplyContent(reply: reply, showLikeCount: controls == null),
            if (controls case final actions?) actions,
            if (previews.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(
                  color: theme.get(WpyColorKey.primaryBackgroundColor),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final preview in previews)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: _ReplyContent(reply: preview, compact: true),
                      ),
                  ],
                ),
              ),
            if (onOpenThread != null)
              TextButton(
                onPressed: onOpenThread,
                child: Text(count > 0 ? '查看全部 $count 条回复' : '查看楼内回复'),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReplyContent extends StatelessWidget {
  const _ReplyContent({
    required this.reply,
    this.compact = false,
    this.showLikeCount = true,
  });

  final CanteenReplyItem reply;
  final bool compact;
  final bool showLikeCount;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final text = theme.get(WpyColorKey.basicTextColor);
    final secondary = theme.get(WpyColorKey.secondaryTextColor);
    if (reply.isTombstone) {
      return Text('该回复已删除', style: TextStyle(color: secondary));
    }

    final author = reply.authorNickname;
    final recipient = reply.replyToNickname;
    final content = reply.content;
    final date = reply.createdAt;
    final likes = showLikeCount ? reply.likeCount : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          children: [
            if (author != null && author.isNotEmpty)
              Text(author,
                  style: TextStyle(color: text, fontWeight: FontWeight.w600)),
            if (recipient != null && recipient.isNotEmpty)
              Text('回复 $recipient', style: TextStyle(color: secondary)),
          ],
        ),
        if (content != null && content.isNotEmpty)
          Text(
            content,
            maxLines: compact ? 2 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
            style: TextStyle(color: text),
          )
        else if (compact && reply.imageUrls.isNotEmpty)
          Text('图片回复', style: TextStyle(color: secondary)),
        if (!compact && reply.imageUrls.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < reply.imageUrls.length; i++)
                  GestureDetector(
                    onTap: () => openCanteenImageViewer(
                      context,
                      reply.imageUrls,
                      initialIndex: i,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.network(
                        reply.imageUrls[i],
                        width: 80,
                        height: 80,
                        fit: BoxFit.cover,
                        semanticLabel: '回复图片',
                        errorBuilder: (_, error, stackTrace) =>
                            const SizedBox.square(
                          dimension: 80,
                          child: Icon(Icons.broken_image_outlined,
                              semanticLabel: '图片加载失败'),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (!compact && (date != null || likes != null))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 12,
              children: [
                if (date != null)
                  Text(
                    MaterialLocalizations.of(context)
                        .formatCompactDate(date.toLocal()),
                    style: TextStyle(color: secondary, fontSize: 12),
                  ),
                if (likes != null)
                  Text('点赞 $likes',
                      style: TextStyle(color: secondary, fontSize: 12)),
              ],
            ),
          ),
      ],
    );
  }
}
