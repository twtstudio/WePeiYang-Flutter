import 'canteen_content_controls.dart';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

import '../network/canteen_service.dart';
import 'canteen_my_wishes_page.dart';
import 'canteen_session_route.dart';
import 'canteen_theme.dart';
import 'canteen_ui_helpers.dart';

class CanteenWishPage extends StatefulWidget {
  const CanteenWishPage({
    super.key,
    required this.service,
    this.showMyWishesButton = true,
  });

  final CanteenService service;
  final bool showMyWishesButton;

  @override
  State<CanteenWishPage> createState() => CanteenWishPageState();
}

class CanteenWishPageState extends State<CanteenWishPage> {
  late Future<List<String>> _publicWishTitles = _loadPublicWishTitles();
  bool _wishDialogOpen = false;

  void refreshPublicWishes() => _refreshPublicWishes();

  Future<List<String>> _loadPublicWishTitles() async {
    final titles = await widget.service.fetchPublicWishTitles();
    final seen = <String>{};
    return titles
        .where((title) => seen.add(title.toLowerCase()))
        .take(_bubblePositions.length)
        .toList();
  }

  void _refreshPublicWishes() {
    final request = _loadPublicWishTitles();
    // 请求可能在 FutureBuilder 监听之前失败。
    request.ignore();
    setState(() {
      _publicWishTitles = request;
    });
  }

  void _openMyWishes() {
    Navigator.of(context).push(
      CanteenPaneRoute<void>(
        builder: (_) => CanteenMyWishesPage(
          service: widget.service,
          onWishWithdrawn: () {
            if (mounted) _refreshPublicWishes();
          },
        ),
      ),
    );
  }

  Future<void> _openWishDialog() async {
    if (_wishDialogOpen) return;
    _wishDialogOpen = true;
    var checked = false;
    try {
      final status = await showCanteenDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _WishDialog(
            service: widget.service,
            onCheck: () {
              checked = true;
              _openMyWishes();
            }),
      );
      if (!mounted) return;
      if (checked || status != null) _refreshPublicWishes();
      if (status == null) return;
      final message = switch (status) {
        'PUBLISHED' => '许愿已发布',
        'ACCEPTED' => '许愿已受理',
        'FULFILLED' => '许愿已实现',
        'REJECTED' => '许愿未通过',
        _ => '许愿已提交',
      };
      showCanteenToast(
        context,
        message,
        isError: status == 'REJECTED',
        isSuccess: status != 'REJECTED',
      );
    } finally {
      _wishDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: theme.getGradient(WpyColorSetKey.backgroundGradient),
      ),
      child: SafeArea(
        top: false,
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            const padding = EdgeInsets.fromLTRB(16, 4, 16, 20);
            return SingleChildScrollView(
              padding: padding,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 400,
                    minHeight: math.max(
                      0.0,
                      constraints.maxHeight - padding.vertical,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      AspectRatio(
                        aspectRatio: .76,
                        child: FutureBuilder<List<String>>(
                          future: _publicWishTitles,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              return const Center(
                                child: CircularProgressIndicator(
                                  semanticsLabel: '正在加载公开许愿',
                                ),
                              );
                            }
                            if (snapshot.hasError) {
                              return Center(
                                child: TextButton(
                                  onPressed: _refreshPublicWishes,
                                  child: const Text('加载公开许愿失败，点击重试'),
                                ),
                              );
                            }
                            final labels = snapshot.data ?? const <String>[];
                            if (labels.isEmpty) {
                              final background = theme
                                  .get(WpyColorKey.primaryBackgroundColor);
                              final accent = canteenForeground(
                                theme.get(WpyColorKey.primaryActionColor),
                                background,
                              );
                              final secondary = canteenForeground(
                                theme.get(WpyColorKey.secondaryTextColor),
                                background,
                              );
                              return Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.ramen_dining_outlined,
                                      size: 44,
                                      color: accent,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      '还没有公开的许愿，快来许下第一份心愿',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: secondary),
                                    ),
                                  ],
                                ),
                              );
                            }
                            return _WishBubbles(labels: labels);
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            FilledButton(
                              onPressed: _openWishDialog,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 46),
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('写下想吃的菜品'),
                            ),
                            if (widget.showMyWishesButton)
                              TextButton(
                                onPressed: _openMyWishes,
                                child: const Text('我的许愿'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

typedef _BubblePosition = ({double x, double y, double diameter});

const _bubblePositions = <_BubblePosition>[
  (x: .53, y: .55, diameter: .61),
  (x: .32, y: .13, diameter: .25),
  (x: .16, y: .30, diameter: .14),
  (x: .75, y: .31, diameter: .34),
  (x: .17, y: .47, diameter: .20),
  (x: .15, y: .72, diameter: .27),
  (x: .83, y: .78, diameter: .21),
  (x: .49, y: .87, diameter: .34),
];

class _WishBubbles extends StatefulWidget {
  const _WishBubbles({required this.labels});

  final List<String> labels;

  @override
  State<_WishBubbles> createState() => _WishBubblesState();
}

class _WishBubblesState extends State<_WishBubbles>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate = TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (animate && !_animation.isAnimating) {
      _animation.repeat();
    } else if (!animate) {
      _animation.stop();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  Widget _bubble(
    int index,
    _BubblePosition position,
    BoxConstraints constraints,
  ) {
    final diameter = constraints.maxWidth * position.diameter;
    final name = widget.labels[index];
    final primary = index == 0;
    final theme = WpyTheme.of(context);
    final bubbleColor = theme.get(primary
        ? WpyColorKey.primaryLightActionColor
        : WpyColorKey.lightPrimaryContainer);
    final textColor = canteenForeground(
        theme.get(WpyColorKey.basicTextColor), bubbleColor);

    return Positioned(
      left: constraints.maxWidth * position.x - diameter / 2,
      top: constraints.maxHeight * position.y - diameter / 2,
      width: diameter,
      height: diameter,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, child) {
          final angle = _animation.value * 2 * math.pi + index * 1.7;
          return Transform.translate(
            offset: Offset(math.sin(angle) * 2.8, math.cos(angle) * 3.5),
            child: child,
          );
        },
        child: Tooltip(
          message: name,
          excludeFromSemantics: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: bubbleColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: theme.get(WpyColorKey.primaryActionColor)
                      .withValues(alpha: .16),
                  blurRadius: 12,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: diameter * .12),
              child: Center(
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontSize: (diameter * .17).clamp(9.0, 36.0).toDouble(),
                    fontWeight: primary ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          for (var i = 0; i < widget.labels.length; i++)
            _bubble(i, _bubblePositions[i], constraints),
        ],
      ),
    );
  }
}

class _WishDialog extends StatefulWidget {
  const _WishDialog({required this.service, required this.onCheck});
  final VoidCallback onCheck;

  final CanteenService service;

  @override
  State<_WishDialog> createState() => _WishDialogState();
}

class _WishDialogState extends State<_WishDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  bool _submitting = false;
  bool _uncertain = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  String? _validate(String? value, String label, int limit,
      {bool requiredText = true}) {
    final text = value?.trim() ?? '';
    if (requiredText && text.isEmpty) return '请输入$label';
    if (text.runes.length > limit) return '$label最多 $limit 字符';
    return null;
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      if (_uncertain && !await confirmCanteenResubmission(context)) {
        if (mounted) setState(() => _submitting = false);
        return;
      }
      if (!mounted) return;
      final status = await widget.service.createWish(
        title: _title.text,
        description: _description.text,
      );
      if (mounted) Navigator.of(context).pop(status);
    } catch (error) {
      if (!mounted) return;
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
      if (kDebugMode) {
        final reason = switch (error) {
          DioException failure => failure.type.name,
          CanteenResponseFormatException failure => failure.message,
          _ => error.runtimeType,
        };
        debugPrint(
          '[CanteenWish] POST /api/v1/users/me/wishes '
          'http=${http ?? '-'} code=${code ?? '-'} reason=$reason',
        );
      }
      final status = http != null && http >= 400 ? http : code;
      setState(() {
        _submitting = false;
        _uncertain |= canteenWriteMayHaveSucceeded(error);
        _error = switch (status) {
          401 => '登录已失效，请重新登录后提交',
          403 => '当前账号没有提交许愿的权限',
          400 || 422 => '请检查菜品名称和许愿说明后再试',
          429 => '提交次数已受限，请稍后再试',
          _ when error is CanteenAuthorizationException => '请先登录微北洋',
          _ when error is CanteenCredentialException =>
            '登录凭证获取失败，许愿未提交，请检查网络后重试',
          _ when canteenRequestNotSent(error) => '网络连接失败，许愿未提交，请稍后重试',
          _ => '暂时无法确认提交结果，已保留填写内容。请先查看我的许愿，再次提交可能重复',
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
        scrollable: true,
        title: const Text('写出你想吃的菜品'),
        content: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _title,
                onChanged: (_) => setState(() {}),
                autofocus: true,
                readOnly: _submitting,
                maxLength: canteenWishTitleLimit,
                textInputAction: TextInputAction.next,
                validator: (value) =>
                    _validate(value, '菜品名称', canteenWishTitleLimit),
                decoration: InputDecoration(
                    labelText: '菜品名称',
                    counterText:
                        '${_title.text.runes.length}/$canteenWishTitleLimit'),
              ),
              TextFormField(
                controller: _description,
                onChanged: (_) => setState(() {}),
                readOnly: _submitting,
                minLines: 2,
                maxLines: 4,
                maxLength: canteenWishDescriptionLimit,
                validator: (value) =>
                    _validate(value, '许愿说明', canteenWishDescriptionLimit,
                        requiredText: false),
                decoration: InputDecoration(
                    labelText: '许愿说明（选填）',
                    counterText:
                        '${_description.text.runes.length}/$canteenWishDescriptionLimit'),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style:
                          TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          if (_uncertain)
            TextButton(
                onPressed: _submitting ? null : widget.onCheck,
                child: const Text('查看我的许愿')),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child:
                Text(_submitting ? '正在提交…' : (_uncertain ? '再次提交许愿' : '提交许愿')),
          ),
        ],
      ),
    );
  }
}
