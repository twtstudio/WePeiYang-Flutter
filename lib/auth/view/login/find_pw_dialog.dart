import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/auth/network/auth_service.dart';
import 'package:we_pei_yang_flutter/auth/view/login/widgets/auth_widgets.dart';
import 'package:we_pei_yang_flutter/commons/network/wpy_dio.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

class FindPwDialog extends StatefulWidget {
  const FindPwDialog({super.key});

  @override
  State<FindPwDialog> createState() => _FindPwDialogState();
}

class _FindPwDialogState extends State<FindPwDialog> {
  String _userNumber = '';
  String _idNumber = '';
  String _password = '';
  String? _error;
  bool _submitting = false;

  String? _validate() {
    if (_userNumber.trim().isEmpty) return '请输入学工号';
    if (_idNumber.trim().isEmpty) return '请输入身份证号';
    if (_password.length < 6) return '新密码至少需要 6 位';
    return null;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    final error = _validate();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await AuthService.resetPwByBasicInfo(
        userNumber: _userNumber,
        idNumber: _idNumber,
        newPassword: _password,
      );
      if (mounted) Navigator.pop(context, true);
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e is WpyDioException ? e.error : '重置失败，请检查网络后重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    return PopScope(
      canPop: !_submitting,
      child: Dialog(
        backgroundColor: theme.get(WpyColorKey.primaryBackgroundColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            child: AbsorbPointer(
              absorbing: _submitting,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('重置密码',
                      style: authText(context, 20, weight: FontWeight.w700)),
                  const SizedBox(height: 20),
                  AuthTextField(
                    label: '学工号',
                    hint: '请输入学工号',
                    icon: Icons.school_outlined,
                    textInputAction: TextInputAction.next,
                    onChanged: (v) => _userNumber = v,
                  ),
                  const SizedBox(height: 16),
                  AuthTextField(
                    label: '身份证号',
                    hint: '请输入身份证号',
                    icon: Icons.badge_outlined,
                    obscure: true,
                    textInputAction: TextInputAction.next,
                    onChanged: (v) => _idNumber = v,
                  ),
                  const SizedBox(height: 16),
                  AuthTextField(
                    label: '新密码',
                    hint: '至少 6 位',
                    icon: Icons.lock_outline_rounded,
                    obscure: true,
                    keyboardType: TextInputType.visiblePassword,
                    onChanged: (v) => _password = v,
                    onSubmitted: (_) => _submit(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!,
                        style: authText(context, 14,
                            color: theme.get(WpyColorKey.dangerousRed))),
                  ],
                  const SizedBox(height: 24),
                  AuthPrimaryButton(
                      text: '重置密码', loading: _submitting, onPressed: _submit),
                  const SizedBox(height: 4),
                  AuthTextButton(
                      text: '取消',
                      onPressed:
                          _submitting ? null : () => Navigator.pop(context)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
