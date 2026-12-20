import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/app_root.dart';
import '../widgets/university_picker.dart';
import '../shell/routes.dart';

enum AuthMode { login, signup }

/// Sign in / Create account. The router's auth guard moves the user on once
/// the session is authenticated.
///
/// A single-role app passes its [role]. The combined app passes null: sign up
/// then shows Student / Landlord tabs and the new account gets the chosen role,
/// and signing in accepts an account of either role. A Google account that is new
/// to UniStay, signing in on any app, accepts the terms before it is created (and
/// on the combined app chooses its role).
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.mode, this.role});

  final AuthMode mode;
  final UserRole? role;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _confirmFocus = FocusNode();
  final _budget = TextEditingController();

  /// The budget given in the step before a new Google account is created from sign in.
  int? _askedBudget;
  String _university = Catalog.defaultUniversity;
  bool _showPass = false;
  bool _acceptedTerms = false;
  bool _busy = false;

  /// The error shown above the form, worded at build time so that it follows the language.
  String Function(AppLocalizations l)? _error;

  /// The tab chosen on the combined app's sign-up form.
  UserRole _picked = UserRole.student;

  bool get _isSignup => widget.mode == AuthMode.signup;
  bool get _canPickRole => widget.role == null;

  /// A single-role app's own role always wins over the tabs.
  UserRole get _role => widget.role ?? _picked;
  bool get _isStudent => _role == UserRole.student;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _confirmFocus.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _run(Future<UserProfile> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final profile = await action();
      if (mounted) {
        showToast(
          context,
          _isSignup
              ? context.l10n.authWelcomeSignup(profile.name)
              : context.l10n.authWelcomeBack(profile.name),
        );
      }
    } on AppFailure catch (e) {
      _fail((l) => failureText(l, e));
    } catch (_) {
      _fail((l) => l.failureSomethingWrong);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fail(String Function(AppLocalizations l) message) {
    if (mounted) setState(() => _error = message);
  }

  /// Sends a reset link. The repository never reveals whether the account exists,
  /// so the message is the same either way.
  Future<void> _forgotPassword() async {
    if (_busy) return;
    final email = _email.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      _fail((l) => l.failureInvalidEmail);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.services.auth.sendPasswordReset(email);
      if (mounted) {
        showToast(context, context.l10n.authResetSent, ToastType.info);
      }
    } on AppFailure catch (e) {
      _fail((l) => failureText(l, e));
    } catch (_) {
      _fail((l) => l.failureSomethingWrong);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    if (_busy) return;
    final email = _email.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      _fail((l) => l.failureInvalidEmail);
      return;
    }
    if (_password.text.length < 6) {
      _fail((l) => l.failureWeakPassword);
      return;
    }
    if (_isSignup && _name.text.trim().length < 2) {
      _fail((l) => l.authNameShort);
      return;
    }
    if (_isSignup && _confirm.text != _password.text) {
      _fail((l) => l.authPasswordMismatch);
      return;
    }
    if (_isSignup && !_acceptedTerms) {
      _fail((l) => l.authTermsRequired);
      return;
    }
    final budget = _signupBudget;
    if (budget == null) {
      _fail((l) => l.profileBudgetInvalid);
      return;
    }
    final services = context.services;
    final auth = services.auth;
    final language = context.l10n.localeName;
    // With codes, a new account goes on to the code screen, which sends the email.
    final codeStep = _isSignup && services.emailCodes != null ? context.read<SessionCubit>() : null;
    _run(() async {
      if (!_isSignup) return auth.signIn(email: email, password: _password.text, role: widget.role);
      // Said before the account exists: the app moves on as soon as it does.
      codeStep?.expectEmailStep();
      final UserProfile profile;
      try {
        profile = await auth.signUp(
          name: _name.text.trim(),
          email: email,
          password: _password.text,
          role: _role,
          university: _university,
          language: language,
          budget: budget,
        );
      } catch (_) {
        codeStep?.finishEmailStep();
        rethrow;
      }
      // Without codes, signing up has just sent the verification email.
      if (services.emailCodes == null) services.verificationEmail.start(profile.id);
      return profile;
    });
  }

  /// The budget on the sign-up form, which only a student gives: [UserProfile.noBudget] when
  /// skipped, null when it is not valid.
  int? get _signupBudget =>
      _isSignup && _isStudent ? UserProfile.parseBudget(_budget.text) : UserProfile.noBudget;

  void _google() {
    if (_busy) return;
    // Google creates an account too, so on sign up it needs the terms like the form does.
    if (_isSignup && !_acceptedTerms) {
      _fail((l) => l.authTermsRequired);
      return;
    }
    if (_signupBudget == null) {
      _fail((l) => l.profileBudgetInvalid);
      return;
    }
    _askedBudget = null;
    final typed = _signupBudget;
    final auth = context.services.auth;
    final language = context.l10n.localeName;
    // Sign up has taken the terms (and the role) on its form; from sign in a new account is asked first.
    final session = _isSignup ? null : context.read<SessionCubit>();
    _run(() => auth.signInWithGoogle(
          role: _role,
          university: _university,
          enforceRole: !_canPickRole,
          language: language,
          budget: () => session == null ? typed : _askedBudget,
          confirmNewAccount: session == null
              ? null
              : (role) => session.holdProfileTimeout(() => _askNewAccount(role)),
        ));
  }

  /// Asks before a new account is created: the terms, and its role when [role] is null. Returns the
  /// account's role; null on cancel, and when the user has left this screen.
  Future<UserRole?> _askNewAccount(UserRole? role) async {
    if (!mounted) return null;
    return showDialog<UserRole>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      builder: (_) => _NewAccountDialog(role: role, onBudget: (budget) => _askedBudget = budget),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final roleLabel = (_isStudent ? UserRole.student : UserRole.landlord).localized(context.l10n);
    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 40),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    CircleIconBtn(
                      // Mirrors itself in right-to-left layouts.
                      icon: Icons.chevron_left_rounded,
                      background: p.chip,
                      foreground: p.textBody,
                      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                      onPressed: () =>
                          context.canPop() ? context.pop() : context.go(_carry(context, SharedRoutes.welcome)),
                    ),
                    LanguageToggleButton(
                      label: context.l10n.otherLanguageName,
                      onPressed: () => context.read<SettingsCubit>().toggleLanguage(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Center(child: UniStayLogo()),
                const SizedBox(height: 16),
                Text(
                  _isSignup ? context.l10n.authCreateAccount : context.l10n.authWelcomeBackTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: p.textPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  _isSignup
                      ? (_canPickRole ? context.l10n.authSubtitleAny : context.l10n.authSubtitleRole(roleLabel))
                      : context.l10n.authSignInSubtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: p.textSecondary),
                ),
                const SizedBox(height: 20),
                // Role switcher, on sign up only. A single-role app shows only its own role.
                if (_isSignup) ...[
                  SegmentedTabs<UserRole>(
                    value: _role,
                    options: _canPickRole ? const [UserRole.student, UserRole.landlord] : [_role],
                    labelOf: (r) => _canPickRole
                        ? r.localized(context.l10n)
                        : context.l10n.authRoleAccount(roleLabel),
                    onChanged: (r) => setState(() {
                      _picked = r;
                      _error = null;
                    }),
                    fontSize: 14,
                  ),
                  const SizedBox(height: 20),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _ErrorBox(_error!(context.l10n)),
                  ),
                if (_isSignup) ...[
                  UniTextField(
                    controller: _name,
                    label: context.l10n.authFullName,
                    hint: _isStudent ? context.l10n.authNameHintStudent : context.l10n.authNameHintLandlord,
                    textInputAction: TextInputAction.next,
                    maxLength: 80,
                    autofillHints: const [AutofillHints.name],
                  ),
                  const SizedBox(height: 14),
                ],
                UniTextField(
                  controller: _email,
                  label: context.l10n.authEmailAddress,
                  // Only students have a university address; the combined app's sign in cannot know who is typing.
                  hint: (_isSignup ? _isStudent : widget.role == UserRole.student)
                      ? context.l10n.authEmailHint
                      : context.l10n.authEmailHintLandlord,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  maxLength: 120,
                  autofillHints: const [AutofillHints.email],
                ),
                if (_isSignup && _isStudent) ...[
                  const SizedBox(height: 14),
                  UniversityField(
                    label: context.l10n.authUniversity,
                    value: _university,
                    onChanged: (u) => setState(() => _university = u),
                  ),
                ],
                const SizedBox(height: 14),
                UniTextField(
                  controller: _password,
                  label: context.l10n.authPassword,
                  hint: '••••••••',
                  obscureText: !_showPass,
                  textInputAction: _isSignup ? TextInputAction.next : TextInputAction.done,
                  autofillHints: [_isSignup ? AutofillHints.newPassword : AutofillHints.password],
                  // On sign up "next" would stop at the Show button, so the focus is moved on explicitly.
                  onSubmitted: (_) => _isSignup ? _confirmFocus.requestFocus() : _submit(),
                  suffix: TextButton(
                    onPressed: () => setState(() => _showPass = !_showPass),
                    child: Text(
                      _showPass ? context.l10n.authHidePassword : context.l10n.authShowPassword,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textSecondary),
                    ),
                  ),
                ),
                if (!_isSignup)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: _busy ? null : _forgotPassword,
                      child: Text(
                          context.l10n.authForgotPassword,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                    ),
                  ),
                if (_isSignup) ...[
                  const SizedBox(height: 14),
                  UniTextField(
                    controller: _confirm,
                    focusNode: _confirmFocus,
                    label: context.l10n.authConfirmPassword,
                    hint: '••••••••',
                    obscureText: !_showPass,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.newPassword],
                    onSubmitted: (_) => _submit(),
                  ),
                  if (_isStudent) ...[
                    const SizedBox(height: 14),
                    _BudgetField(controller: _budget, onSubmitted: (_) => _submit()),
                  ],
                  const SizedBox(height: 10),
                  _TermsCheckbox(
                    value: _acceptedTerms,
                    onChanged: (v) => setState(() {
                      _acceptedTerms = v;
                      _error = null;
                    }),
                    onOpenTerms: () => context.push(SharedRoutes.legal),
                  ),
                ],
                const SizedBox(height: 22),
                PrimaryButton(
                  label: _isSignup ? context.l10n.authCreateAccount : context.l10n.authSignIn,
                  loading: _busy,
                  onPressed: _submit,
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(child: Divider(color: p.borderStrong)),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.55),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(context.l10n.authOrContinueWith,
                            textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: p.textSecondary)),
                      ),
                    ),
                    Expanded(child: Divider(color: p.borderStrong)),
                  ],
                ),
                const SizedBox(height: 20),
                _GoogleButton(
                  label: _isSignup ? context.l10n.authContinueGoogle(roleLabel) : context.l10n.authContinueGooglePlain,
                  onTap: _busy ? null : _google,
                ),
                const SizedBox(height: 24),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _isSignup ? context.l10n.authHaveAccountQuestion : context.l10n.authNoAccountQuestion,
                      style: TextStyle(fontSize: 14, color: p.textSecondary),
                    ),
                    TextButton(
                      onPressed: () => context.pushReplacement(_carry(context, _isSignup ? SharedRoutes.login : SharedRoutes.signup)),
                      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
                      child: Text(
                        _isSignup ? context.l10n.authSignIn : context.l10n.authSignUp,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: p.borderStrong),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.bottomLeft,
                      end: Alignment.topRight,
                      colors: [Color(0xFF3B82F6), Color(0xFFEF4444), Color(0xFFFACC15)],
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const Text('G',
                      // A logo, not text to read: it keeps to its circle.
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "I agree to the Terms & Privacy Policy", with the link opening the legal screen.
class _TermsCheckbox extends StatelessWidget {
  const _TermsCheckbox({required this.value, required this.onChanged, required this.onOpenTerms});

  final bool value;
  final ValueChanged<bool> onChanged;
  final VoidCallback onOpenTerms;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final prefix = TextStyle(fontSize: 14, color: p.textBody);
    return Row(
      children: [
        Checkbox(
          value: value,
          activeColor: AppColors.primary,
          semanticLabel: '${l.authAgreePrefix} ${l.profileTermsPrivacy}',
          onChanged: (v) => onChanged(v ?? false),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // The words tick the box too; to screen readers the box already says them.
              GestureDetector(
                excludeFromSemantics: true,
                onTap: () => onChanged(!value),
                child: Text(l.authAgreePrefix, style: prefix),
              ),
              TextButton(
                onPressed: onOpenTerms,
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                child: Text(
                  l.profileTermsPrivacy,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline,
                    decorationColor: p.primaryText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.isDark ? AppColors.rose950.withValues(alpha: 0.5) : AppColors.rose50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.isDark ? AppColors.rose700 : AppColors.rose200),
        ),
        child: Text(
          message,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: context.isDark ? AppColors.rose300 : AppColors.rose700,
          ),
        ),
      );
}

/// A student's monthly budget, which may be skipped.
class _BudgetField extends StatelessWidget {
  const _BudgetField({required this.controller, this.onSubmitted});

  final TextEditingController controller;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UniTextField(
            key: const Key('budget'),
            controller: controller,
            label: context.l10n.authBudget,
            hint: context.l10n.authBudgetHint,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            maxLength: 6,
            onSubmitted: onSubmitted,
          ),
          const SizedBox(height: 4),
          Text(context.l10n.authBudgetNote, style: TextStyle(fontSize: 14, color: context.palette.textSecondary)),
        ],
      );
}

/// The step before a Google account that is new to UniStay is created: the terms, its role when
/// [role] is null, and a student's budget, which may be skipped. Pops the account's role once the
/// terms are accepted, or null on cancel.
class _NewAccountDialog extends StatefulWidget {
  const _NewAccountDialog({required this.role, required this.onBudget});

  final UserRole? role;

  /// Told a new student's budget before the role is popped.
  final ValueChanged<int> onBudget;

  @override
  State<_NewAccountDialog> createState() => _NewAccountDialogState();
}

class _NewAccountDialogState extends State<_NewAccountDialog> {
  bool _acceptedTerms = false;

  /// Whether to say that the terms are needed: after an answer without them.
  bool _termsMissing = false;

  final _budget = TextEditingController();
  bool _budgetInvalid = false;

  @override
  void dispose() {
    _budget.dispose();
    super.dispose();
  }

  void _answer(UserRole role) {
    if (!_acceptedTerms) {
      setState(() => _termsMissing = true);
      return;
    }
    // A landlord has no budget.
    final budget = role == UserRole.student ? UserProfile.parseBudget(_budget.text) : UserProfile.noBudget;
    if (budget == null) {
      setState(() => _budgetInvalid = true);
      return;
    }
    widget.onBudget(budget);
    Navigator.of(context).pop(role);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final fixed = widget.role;

    Widget choice(UserRole role, IconData icon, String hint) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: SurfaceCard(
            shadow: false,
            borderColor: p.borderStrong,
            padding: const EdgeInsets.all(14),
            onTap: () => _answer(role),
            child: Row(
              children: [
                Icon(icon, size: 24, color: p.primaryText),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(role.localized(l),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                      const SizedBox(height: 2),
                      Text(hint, style: TextStyle(fontSize: 14, color: p.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

    return Dialog(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(fixed == null ? l.authChooseRoleTitle : l.authNewAccountTitle,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.textPrimary)),
              const SizedBox(height: 8),
              Text(fixed == null ? l.authChooseRoleBody : l.authNewAccountBody(fixed.localized(l)),
                  style: TextStyle(fontSize: 14, height: 1.6, color: p.textBody)),
              const SizedBox(height: 6),
              _TermsCheckbox(
                value: _acceptedTerms,
                onChanged: (v) => setState(() {
                  _acceptedTerms = v;
                  _termsMissing = false;
                }),
                // Opens over this dialog, which is still here on the way back.
                onOpenTerms: () => context.push(SharedRoutes.legal),
              ),
              if (_termsMissing)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Semantics(liveRegion: true, child: _ErrorBox(l.authTermsRequired)),
                ),
              if (fixed != UserRole.landlord) ...[
                const SizedBox(height: 10),
                _BudgetField(controller: _budget),
                if (_budgetInvalid)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Semantics(liveRegion: true, child: _ErrorBox(l.profileBudgetInvalid)),
                  ),
              ],
              if (fixed == null) ...[
                choice(UserRole.student, Icons.school_outlined, l.authChooseRoleStudentHint),
                choice(UserRole.landlord, Icons.apartment_rounded, l.authChooseRoleLandlordHint),
              ] else ...[
                const SizedBox(height: 12),
                PrimaryButton(label: l.authCreateAccount, onPressed: () => _answer(fixed)),
              ],
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l.commonCancel,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textSecondary)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The auth-screen path for [path], keeping the location the visitor asked for (see [SharedRoutes.redirect]).
String _carry(BuildContext context, String path) => SharedRoutes.carryReturn(path, GoRouterState.of(context).uri);
