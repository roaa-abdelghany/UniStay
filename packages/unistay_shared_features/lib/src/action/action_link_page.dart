import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:url_launcher/url_launcher.dart';

import 'action_link.dart';

enum _Phase { checking, unusable, ready, done }

enum _Problem {
  invalidCode,
  wrongPassword,
  passwordShort,
  passwordMismatch,
  network,
  tooManyAttempts,
  unsupported,
  failed,
}

/// What the page did once the code was applied.
enum _Done { verified, passwordChanged, restored }

/// The page behind an email action link. Nothing is applied on page load. A verification is applied only after the
/// account's password signs in, and a restore only after the visitor presses its button. Email change links are not
/// supported: they are shown as such and nothing is applied.
class ActionLinkPage extends StatefulWidget {
  const ActionLinkPage({super.key, required this.link, required this.gateway});

  final ActionLink link;
  final ActionCodeGateway gateway;

  @override
  State<ActionLinkPage> createState() => _ActionLinkPageState();
}

class _ActionLinkPageState extends State<ActionLinkPage> {
  final _password = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirm = TextEditingController();

  _Phase _phase = _Phase.checking;
  _Done? _done;
  String? _email;
  _Problem? _problem;
  bool _wrongPassword = false;
  bool _resetSent = false;
  bool _busy = false;
  List<String> _otherProviders = const [];
  bool _providersRemoved = false;

  String get _code => widget.link.oobCode;
  ActionCodeGateway get _gateway => widget.gateway;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _password.dispose();
    _newPassword.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// Reads the code only. Nothing is applied here.
  Future<void> _load() async {
    if (widget.link.mode == ActionMode.verifyAndChangeEmail) {
      // Not supported: no gateway call, so nothing is read or applied.
      setState(() {
        _problem = _Problem.unsupported;
        _phase = _Phase.unusable;
      });
      return;
    }
    try {
      final String? email;
      if (widget.link.mode == ActionMode.resetPassword) {
        email = await _gateway.verifyResetCode(_code);
      } else {
        email = (await _gateway.checkCode(_code)).email;
      }
      if (!mounted) return;
      if (email == null || email.isEmpty) {
        setState(() => _phase = _Phase.unusable);
        return;
      }
      setState(() {
        _email = email;
        _phase = _Phase.ready;
      });
    } on ActionCodeFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _problem = _problemFor(e.code);
        _phase = _Phase.unusable;
      });
    }
  }

  static _Problem _problemFor(String code) => switch (code) {
        ActionCodeFailure.invalidCode => _Problem.invalidCode,
        ActionCodeFailure.wrongPassword => _Problem.wrongPassword,
        ActionCodeFailure.weakPassword => _Problem.passwordShort,
        ActionCodeFailure.tooManyAttempts => _Problem.tooManyAttempts,
        ActionCodeFailure.network => _Problem.network,
        _ => _Problem.failed,
      };

  /// Shows [e]. An expired or used code ends the page's form.
  void _showFailure(ActionCodeFailure e) {
    if (!mounted) return;
    setState(() {
      final problem = _problemFor(e.code);
      _problem = problem;
      if (problem == _Problem.wrongPassword) _wrongPassword = true;
      if (problem == _Problem.invalidCode) _phase = _Phase.unusable;
    });
  }

  void _finish(_Done kind) {
    if (!mounted) return;
    setState(() {
      _done = kind;
      _phase = _Phase.done;
      _busy = false;
    });
  }

  /// Verification: sign in with the account's password first. Only then is the code applied and the user
  /// reloaded. The person stays signed in, as after any sign-in.
  Future<void> _verify() async {
    if (_busy || _email == null) return;
    setState(() {
      _busy = true;
      _problem = null;
      _wrongPassword = false;
    });
    try {
      await _gateway.signInWithPassword(_email!, _password.text);
      await _gateway.applyCode(_code);
      await _reloadBestEffort();
      _finish(_Done.verified);
    } on ActionCodeFailure catch (e) {
      _showFailure(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The code is already applied when this runs, so a failed reload is not an error for the visitor. The app
  /// refreshes the account the next time it starts.
  Future<void> _reloadBestEffort() async {
    try {
      await _gateway.reloadCurrentUser();
    } on ActionCodeFailure {
      // Best effort only.
    }
  }

  Future<void> _sendReset() async {
    if (_busy || _email == null) return;
    setState(() => _busy = true);
    try {
      await _gateway.sendPasswordReset(_email!);
      if (mounted) setState(() => _resetSent = true);
    } on ActionCodeFailure catch (e) {
      _showFailure(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    if (_busy) return;
    final password = _newPassword.text;
    if (password.length < 6) {
      setState(() => _problem = _Problem.passwordShort);
      return;
    }
    if (password != _confirm.text) {
      setState(() => _problem = _Problem.passwordMismatch);
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await _gateway.confirmPasswordReset(_code, password);
    } on ActionCodeFailure catch (e) {
      _showFailure(e);
      if (mounted) setState(() => _busy = false);
      return;
    }
    // From here on the reset counts as done, even if the sign-in below fails.
    final others = await _signInAfterReset(password);
    _finish(_Done.passwordChanged);
    if (mounted) setState(() => _otherProviders = others);
  }

  /// Signs in with the new password to list the other sign-in methods. Returns none when the sign-in fails.
  Future<List<String>> _signInAfterReset(String password) async {
    final email = _email;
    if (email == null) return const [];
    try {
      await _gateway.signInWithPassword(email, password);
      return await _gateway.otherSignInProviders();
    } on ActionCodeFailure {
      return const [];
    }
  }

  /// Removes the other sign-in methods. Runs only on the button press.
  Future<void> _removeOtherMethods() async {
    if (_busy || _otherProviders.isEmpty) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await _gateway.unlinkProviders(_otherProviders);
      if (mounted) {
        setState(() {
          _otherProviders = const [];
          _providersRemoved = true;
        });
      }
    } on ActionCodeFailure catch (e) {
      _showFailure(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Restore: the only step that applies the code, and it runs on the button press.
  Future<void> _applyOnPress() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await _gateway.applyCode(_code);
      _finish(_Done.restored);
    } on ActionCodeFailure catch (e) {
      _showFailure(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Back to the app's start page, outside this page. The action's query and fragment are left out; any base path
  /// of the app is kept.
  void _backToApp() {
    final url = Uri.base.toString().split(RegExp('[?#]')).first;
    launchUrl(Uri.parse(url), webOnlyWindowName: '_self');
  }

  String _problemText(AppLocalizations l, _Problem p) => switch (p) {
        _Problem.invalidCode => l.actionInvalidCode,
        _Problem.wrongPassword => l.actionWrongPassword,
        _Problem.passwordShort => l.failureWeakPassword,
        _Problem.passwordMismatch => l.actionPasswordMismatch,
        _Problem.network => l.failureNetworkFailed,
        _Problem.tooManyAttempts => l.failureTooManyAttempts,
        _Problem.unsupported => l.actionUnsupported,
        _Problem.failed => l.actionFailed,
      };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.actionTitle)),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _body(l),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(AppLocalizations l) {
    switch (_phase) {
      case _Phase.checking:
        return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
      case _Phase.unusable:
        return _column([
          Text(_problem == null ? l.actionInvalidCode : _problemText(l, _problem!)),
          const SizedBox(height: 16),
          _backButton(l),
        ]);
      case _Phase.done:
        return _doneBody(l);
      case _Phase.ready:
        return _form(l);
    }
  }

  Widget _doneBody(AppLocalizations l) {
    final email = _email ?? '';
    switch (_done!) {
      case _Done.verified:
        return _column([
          Text(l.actionVerifiedBody),
          const SizedBox(height: 8),
          Text(l.actionSignedInAs(email)),
          const SizedBox(height: 16),
          _backButton(l),
        ]);
      case _Done.passwordChanged:
        return _column([
          Text(l.actionResetDone),
          if (_otherProviders.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(l.actionOtherMethodsTitle),
            const SizedBox(height: 8),
            for (final id in _otherProviders) Text('- $id'),
            const SizedBox(height: 8),
            Text(l.actionOtherMethodsHint),
            if (_problem != null) _errorText(_problemText(l, _problem!)),
            const SizedBox(height: 12),
            PrimaryButton(label: l.actionRemoveOtherMethods, loading: _busy, onPressed: _busy ? null : _removeOtherMethods),
          ] else if (_providersRemoved) ...[
            const SizedBox(height: 16),
            Text(l.actionOtherMethodsRemoved),
          ],
          const SizedBox(height: 16),
          _backButton(l),
        ]);
      case _Done.restored:
        return _column([
          Text(l.actionRestoredBody),
          const SizedBox(height: 8),
          Text(l.actionRestoredHint(email)),
          const SizedBox(height: 12),
          if (_resetSent)
            Text(l.actionResetSentTo(email))
          else
            OutlineBrandButton(label: l.actionSendReset, onPressed: _busy ? null : _sendReset),
          if (_problem != null) _errorText(_problemText(l, _problem!)),
          const SizedBox(height: 16),
          _backButton(l),
        ]);
    }
  }

  Widget _form(AppLocalizations l) {
    final email = _email!;
    switch (widget.link.mode) {
      case ActionMode.verifyEmail:
        return _column([
          Text(l.actionVerifyTitle, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(l.actionAccountFor(email)),
          const SizedBox(height: 8),
          Text(l.actionVerifyExplain),
          const SizedBox(height: 16),
          UniTextField(
            controller: _password,
            label: l.actionPasswordLabel,
            obscureText: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _verify(),
          ),
          if (_problem != null) _errorText(_problemText(l, _problem!)),
          if (_wrongPassword) ...[
            const SizedBox(height: 16),
            Text(l.actionNotYourAccount),
            const SizedBox(height: 8),
            if (_resetSent)
              Text(l.actionResetSentTo(email))
            else
              OutlineBrandButton(label: l.actionSendReset, onPressed: _busy ? null : _sendReset),
          ],
          const SizedBox(height: 16),
          PrimaryButton(label: l.actionVerifyButton, loading: _busy, onPressed: _busy ? null : _verify),
        ]);
      case ActionMode.resetPassword:
        return _column([
          Text(l.actionResetTitle, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(l.actionAccountFor(email)),
          const SizedBox(height: 16),
          UniTextField(controller: _newPassword, label: l.actionNewPassword, obscureText: true),
          const SizedBox(height: 12),
          UniTextField(
            controller: _confirm,
            label: l.actionConfirmPassword,
            obscureText: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _resetPassword(),
          ),
          if (_problem != null) _errorText(_problemText(l, _problem!)),
          const SizedBox(height: 16),
          PrimaryButton(label: l.actionSetPassword, loading: _busy, onPressed: _busy ? null : _resetPassword),
        ]);
      case ActionMode.recoverEmail:
        return _column([
          Text(l.actionRecoverTitle, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(l.actionRecoverBody(email)),
          if (_problem != null) _errorText(_problemText(l, _problem!)),
          const SizedBox(height: 16),
          PrimaryButton(
            label: l.actionRestoreButton,
            loading: _busy,
            onPressed: _busy ? null : _applyOnPress,
          ),
        ]);
      default:
        return _column([_backButton(l)]);
    }
  }

  Widget _errorText(String text) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      );

  Widget _backButton(AppLocalizations l) => OutlineBrandButton(label: l.actionBackToApp, onPressed: _backToApp);

  Widget _column(List<Widget> children) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      );
}
