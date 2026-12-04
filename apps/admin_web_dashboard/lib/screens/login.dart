import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Admin sign-in. Uses `signInWithoutProfile`, so a failed or non-admin sign-in never creates a profile.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.services});

  final UniStayServices services;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  /// The error shown under the form, worded at build time so that it follows the language.
  String Function(AppLocalizations l)? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim().toLowerCase();
    final password = _password.text;
    if (!_emailPattern.hasMatch(email)) {
      setState(() => _error = (l) => l.adminEnterValidEmail);
      return;
    }
    if (password.isEmpty) {
      setState(() => _error = (l) => l.adminEnterPassword);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.services.auth.signInWithoutProfile(email: email, password: password);
      // On success the auth stream switches the gate to the dashboard and this screen is disposed.
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = (l) => failureText(l, e));
    } catch (_) {
      if (mounted) setState(() => _error = (l) => l.adminSignInFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: LanguageToggleButton(
                  label: l.otherLanguageName,
                  onPressed: () => context.read<SettingsCubit>().toggleLanguage(),
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'UniStay Admin',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: p.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l.adminLoginSubtitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.textSecondary),
                        ),
                        const SizedBox(height: 24),
                        UniTextField(
                          controller: _email,
                          label: l.adminEmailLabel,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 12),
                        UniTextField(
                          controller: _password,
                          label: l.authPassword,
                          obscureText: true,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(_error!(l), style: TextStyle(color: context.palette.dangerText)),
                        ],
                        const SizedBox(height: 20),
                        PrimaryButton(
                          label: l.adminSignIn,
                          loading: _busy,
                          onPressed: _busy ? null : _submit,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
