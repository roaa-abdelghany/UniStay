import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/app_root.dart';
import '../shell/routes.dart';
import '../widgets/code_header.dart';
import '../widgets/code_input.dart';

enum _View { code, link, done }

enum _Problem { wrong, expired, tooMany, offline, failed, limit, clipboard, pasteNothing, pasteSeveral }

enum _Link { sending, sent, failed }

/// The page of [EmailCodeScreen]: it fades in as it rises and grows a little, and leaves the same
/// way. With reduced motion it is simply there.
Page<void> emailCodePage(GoRouterState state) => CustomTransitionPage<void>(
      key: state.pageKey,
      transitionDuration: const Duration(milliseconds: 350),
      reverseTransitionDuration: const Duration(milliseconds: 280),
      transitionsBuilder: (context, animation, _, child) {
        if (reduceMotionOf(context)) return child;
        final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: curved.drive(Tween(begin: const Offset(0, 0.08), end: Offset.zero)),
            child: ScaleTransition(scale: curved.drive(Tween(begin: 0.96, end: 1)), child: child),
          ),
        );
      },
      child: const EmailCodeScreen(),
    );

/// Verifies the signed-in account's email address with a six-digit code sent to it, or, where there
/// are no codes, with the emailed link.
///
/// Shown after sign up (see [SessionCubit.expectEmailStep]) and opened from the "verify your email"
/// banner. "Do this later" and success go back where the screen was opened from, or, after sign up,
/// on to where sign up leads.
class EmailCodeScreen extends StatefulWidget {
  const EmailCodeScreen({super.key});

  /// How long the check mark stays before moving on.
  static const successPause = Duration(milliseconds: 1500);

  @override
  State<EmailCodeScreen> createState() => _EmailCodeScreenState();
}

class _EmailCodeScreenState extends State<EmailCodeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final UniStayServices _services = context.services;
  late final String _uid = _services.auth.currentUserId ?? '';
  late final String _email = _services.auth.currentEmail ?? '';

  late final AnimationController _entrance =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  final _entry = ValueNotifier(const CodeEntry.empty());
  final _scroll = ScrollController();

  _View _view = _View.code;
  bool _sending = false;
  bool _checking = false;

  /// A code is on its way or was sent earlier.
  bool _sent = false;

  /// No code in the boxes could be right any more: only a new one helps.
  bool _dead = false;
  _Problem? _problem;
  int _triesLeft = 0;

  /// What "Try again" does after a failure to reach the server.
  VoidCallback? _retry;

  /// The code the server refused last, which is not sent again.
  String? _refused;

  /// Said once a new code was asked for.
  bool _resent = false;
  int _shakes = 0;

  /// How many new codes were asked for and sent: each flies the envelope in again.
  int _flights = 0;
  String? _testCode;

  _Link _link = _Link.sending;
  bool _codesUnavailable = false;
  bool _checkingLink = false;
  bool _notYet = false;

  Timer? _leaving;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_services.auth.isEmailVerified) {
        _succeed();
      } else if (_services.emailCodes == null) {
        _codesUnavailable = true;
        _useLink();
      } else {
        _send();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotionOf(context)) {
      _entrance.value = 1;
    } else if (_entrance.status == AnimationStatus.dismissed) {
      _entrance.forward();
    }
  }

  /// Coming back from the mail app after opening the link there.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _view == _View.link) _checkLink(quietly: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _leaving?.cancel();
    _entrance.dispose();
    _entry.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ the code

  Future<void> _send({bool fresh = false}) async {
    final codes = _services.emailCodes;
    if (codes == null || _sending || _checking || _view == _View.done) return;
    final language = context.l10n.localeName;
    setState(() {
      _sending = true;
      _problem = null;
      _resent = false;
    });
    final EmailCodeSend answer;
    try {
      answer = await codes.send(language: language, fresh: fresh);
    } catch (e) {
      if (mounted) _unreached(e, () => _send(fresh: fresh), () => _sending = false);
      return;
    }
    if (!mounted || _view == _View.done) return;
    final wait = _services.emailCodeWait;
    if (answer.retryAfter > Duration.zero) {
      wait.start(_uid, answer.retryAfter);
    } else {
      wait.clear(_uid);
    }
    setState(() {
      _sending = false;
      switch (answer.status) {
        case EmailCodeSendStatus.sent:
          // Whoever has meanwhile turned to the link stays there.
          _sent = true;
          if (answer.existing) {
            _testCode = answer.testCode ?? _testCode;
            _dead = false;
          } else {
            _testCode = answer.testCode;
            _newCode();
            _resent = fresh;
            if (fresh) _flights++;
          }
        case EmailCodeSendStatus.wait:
          if (answer.hasCode) {
            _sent = true;
            _dead = false;
          } else {
            _dead = true;
            _problem = _Problem.limit;
          }
        case EmailCodeSendStatus.verified:
        case EmailCodeSendStatus.unavailable:
        case EmailCodeSendStatus.failed:
          break;
      }
    });
    switch (answer.status) {
      case EmailCodeSendStatus.verified:
        _succeed();
      case EmailCodeSendStatus.unavailable:
      case EmailCodeSendStatus.failed:
        // Sign up never gets stuck: the link is sent instead.
        _codesUnavailable = answer.status == EmailCodeSendStatus.unavailable;
        _useLink(instead: true);
      case EmailCodeSendStatus.sent:
      case EmailCodeSendStatus.wait:
        break;
    }
  }

  /// A new code was sent: the boxes start over.
  void _newCode() {
    _entry.value = const CodeEntry.empty();
    _dead = false;
    _refused = null;
  }

  /// The server was not reached, or answered with nothing usable.
  void _unreached(Object error, VoidCallback retry, VoidCallback done) {
    setState(() {
      done();
      _problem = error is AppFailure && error.code == FailureCodes.networkFailed
          ? _Problem.offline
          : _Problem.failed;
      _retry = retry;
    });
  }

  void _onEdit(CodeEdit edit) {
    final entry = _entry.value;
    final unsent = _problem == _Problem.offline || _problem == _Problem.failed;
    setState(() {
      _resent = false;
      switch (edit.insert) {
        case CodeInsert.severalCodes:
          _problem = _Problem.pasteSeveral;
        case CodeInsert.nothing:
          _problem = _Problem.pasteNothing;
        case CodeInsert.code:
        case CodeInsert.digits:
        case null:
          if (_problem != _Problem.limit) _problem = null;
      }
    });
    // A full code goes by itself, once: when it is new, or when it never reached the server.
    final arrived = edit.insert == CodeInsert.code || edit.insert == CodeInsert.digits;
    if (arrived && entry.isComplete && !entry.rejected && (edit.changed || unsent || _refused == entry.code)) {
      _check();
    }
  }

  Future<void> _check() async {
    final codes = _services.emailCodes;
    final entry = _entry.value;
    if (codes == null || _checking || _dead || _view != _View.code || !entry.isComplete) return;
    final code = entry.code;
    if (code == _refused) {
      _refuse(_Problem.wrong);
      return;
    }
    setState(() {
      _checking = true;
      _problem = null;
    });
    final EmailCodeCheck answer;
    try {
      answer = await codes.confirm(code);
    } catch (e) {
      if (mounted) _unreached(e, _check, () => _checking = false);
      return;
    }
    if (!mounted) return;
    switch (answer.status) {
      case EmailCodeCheckStatus.verified:
        _succeed();
      case EmailCodeCheckStatus.wrong:
        _refused = code;
        _triesLeft = answer.triesLeft;
        _refuse(_Problem.wrong);
      case EmailCodeCheckStatus.tooMany:
        _dead = true;
        _refuse(_Problem.tooMany);
      case EmailCodeCheckStatus.expired:
        // The address may have been verified meanwhile, by the link or on another device.
        if (await _reload()) {
          if (mounted) _succeed();
        } else if (mounted) {
          _dead = true;
          _refuse(_Problem.expired);
        }
    }
  }

  void _refuse(_Problem problem) {
    HapticFeedback.mediumImpact();
    _entry.value = _entry.value.reject();
    setState(() {
      _checking = false;
      _problem = problem;
      _shakes++;
    });
  }

  // ------------------------------------------------------------------ the link

  /// Sends the verification link (at most once a minute) and shows how to use it.
  Future<void> _useLink({bool instead = false}) async {
    if (_view == _View.done) return;
    _toTop();
    setState(() {
      _view = _View.link;
      _link = _Link.sending;
      _problem = null;
      _notYet = false;
    });
    try {
      // False when one went out a moment ago, which is as good.
      await _services.actions.resendVerificationEmail();
      if (mounted) setState(() => _link = _Link.sent);
    } on AppFailure catch (e) {
      // Refused as one too many: an earlier one is on its way.
      if (mounted) setState(() => _link = e.code == FailureCodes.tooManyAttempts ? _Link.sent : _Link.failed);
    } catch (_) {
      if (mounted) setState(() => _link = _Link.failed);
    }
  }

  Future<void> _checkLink({bool quietly = false}) async {
    if (_checkingLink || _view != _View.link) return;
    setState(() {
      _checkingLink = true;
      _notYet = false;
    });
    var failed = false;
    var verified = false;
    try {
      verified = await _services.auth.reloadEmailVerification();
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() => _checkingLink = false);
    if (verified) {
      _succeed();
    } else if (!quietly) {
      if (failed) {
        showToast(context, context.l10n.verifyCheckFailed, ToastType.error);
      } else {
        setState(() => _notYet = true);
      }
    }
  }

  void _useCode() {
    setState(() {
      _view = _View.code;
      _problem = null;
    });
    _send();
  }

  // ------------------------------------------------------------------ leaving

  /// Reloads the account so that the app and the security rules see the verified address.
  Future<bool> _reload() async {
    try {
      return await _services.auth.reloadEmailVerification().timeout(const Duration(seconds: 8));
    } catch (_) {
      // The banner's "I have verified" does it later.
      return false;
    }
  }

  void _succeed() {
    if (_view == _View.done) return;
    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.lightImpact();
    _toTop();
    setState(() {
      _view = _View.done;
      _checking = false;
      _problem = null;
    });
    final session = context.read<SessionCubit>();
    final reloaded = _reload().then((_) => session.emailVerified());
    _leaving = Timer(EmailCodeScreen.successPause, () async {
      await reloaded;
      if (mounted) _leave();
    });
  }

  /// Back to where the screen was opened from; after sign up, on to where sign up leads.
  void _leave() {
    if (_left) return;
    _left = true;
    if (context.canPop()) {
      context.pop();
      return;
    }
    final from = GoRouterState.of(context).uri.queryParameters[SharedRoutes.returnParam];
    context.read<SessionCubit>().finishEmailStep();
    // The auth guard sends a signed-in visitor of the loading screen on, to [from] when it may.
    context.go(Uri(
      path: SharedRoutes.loading,
      queryParameters: from == null ? null : {SharedRoutes.returnParam: from},
    ).toString());
  }

  // ------------------------------------------------------------------ the screen

  /// Back up to the picture, which tells what has just happened.
  void _toTop() {
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    if (reduceMotionOf(context)) {
      _scroll.jumpTo(0);
    } else {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final opened = context.canPop();
    final duration = motionDuration(context, const Duration(milliseconds: 250));
    return PopScope(
      // After sign up there is nothing behind: "back" means "later".
      canPop: opened,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: p.surface,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: ConstrainedBox(
                // As wide as the screen, so that a narrow view is centred.
                constraints: BoxConstraints(
                  minWidth: math.max(0, constraints.maxWidth - 32),
                  minHeight: math.max(0, constraints.maxHeight - 32),
                ),
                child: Column(
                  children: [
                    // Eases down towards the middle on success.
                    AnimatedContainer(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      height: _view == _View.done ? 96 : 48,
                      alignment: AlignmentDirectional.topStart,
                      child: opened && _view != _View.done
                          ? Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: CircleIconBtn(
                                // Mirrors itself in right-to-left layouts.
                                icon: Icons.chevron_left_rounded,
                                background: p.chip,
                                foreground: p.textBody,
                                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                                onPressed: _leave,
                              ),
                            )
                          : null,
                    ),
                    // Smaller where there is little room, with the keyboard open for one.
                    ValueListenableBuilder<CodeEntry>(
                      valueListenable: _entry,
                      builder: (context, entry, _) => CodeHeader(
                        height: _view == _View.done
                            ? 180
                            : (constraints.maxHeight * 0.23).clamp(104.0, 168.0),
                        open: _view != _View.code || _sent,
                        filled: entry.filled,
                        wrong: entry.rejected,
                        shakes: _shakes,
                        flights: _flights,
                        link: _view == _View.link,
                        done: _view == _View.done,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: AnimatedSwitcher(
                        duration: duration * 2,
                        // The old view is gone before the new one shows.
                        switchInCurve: const Interval(0.5, 1, curve: Curves.easeOutCubic),
                        switchOutCurve: const Interval(0.5, 1),
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: animation.drive(Tween(begin: const Offset(0, 0.06), end: Offset.zero)),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.topCenter,
                          children: [...previous, if (current != null) current],
                        ),
                        child: KeyedSubtree(
                          key: ValueKey(_view),
                          child: switch (_view) {
                            _View.code => _codeView(context),
                            _View.link => _linkView(context),
                            _View.done => _doneView(context),
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _rise(int order, Widget child) => _Rise(animation: _entrance, order: order, child: child);

  Widget _title(String text) => Semantics(
        header: true,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: context.palette.textPrimary),
        ),
      );

  /// [text], with the address in it standing out and reading left to right.
  Widget _about(String Function(String email) text) {
    final p = context.palette;
    // Isolated, so that the address keeps its order inside Arabic text.
    final shown = '\u2066$_email\u2069';
    final sentence = text(shown);
    final at = sentence.indexOf(shown);
    final base = TextStyle(fontSize: 15, height: 1.5, color: p.textSecondary);
    return Text.rich(
      TextSpan(
        style: base,
        children: at < 0
            ? [TextSpan(text: sentence)]
            : [
                TextSpan(text: sentence.substring(0, at)),
                TextSpan(text: shown, style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
                TextSpan(text: sentence.substring(at + shown.length)),
              ],
      ),
      textAlign: TextAlign.center,
    );
  }

  Widget _quietButton(String label, VoidCallback? onPressed, {Key? key, Color? color}) => TextButton(
        key: key,
        onPressed: onPressed,
        style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: color),
        child: Text(label,
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      );

  Widget _codeView(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final testCode = _testCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _rise(1, _title(l.emailCodeTitle)),
        const SizedBox(height: 8),
        _rise(
          2,
          _about(_sending && !_sent
              ? l.emailCodeSendingTo
              : _sent
                  ? l.emailCodeSentTo
                  : l.emailCodeEnterFor),
        ),
        const SizedBox(height: 24),
        if (testCode != null) ...[_TestHint(code: testCode), const SizedBox(height: 16)],
        Center(
          child: CodeInput(
            controller: _entry,
            entrance: _entrance,
            enabled: !_checking && !_dead,
            tone: _entry.value.rejected ? CodeTone.wrong : CodeTone.normal,
            shakes: _shakes,
            onEdit: _onEdit,
            onSubmit: _check,
            onClipboardFailed: () => setState(() => _problem = _Problem.clipboard),
            status: _status(context),
          ),
        ),
        const SizedBox(height: 8),
        _rise(
          6,
          Column(
            children: [
              CooldownBuilder(
                cooldown: _services.emailCodeWait,
                uid: _uid,
                builder: (context, seconds) {
                  final label = seconds == 0
                      ? l.emailCodeResend
                      : seconds <= 90
                          ? l.emailCodeResendIn(seconds)
                          : seconds <= 90 * 60
                              ? l.emailCodeResendInMinutes((seconds / 60).ceil())
                              : l.emailCodeResendInHours((seconds / 3600).ceil());
                  final onPressed = seconds > 0 || _sending || _checking ? null : () => _send(fresh: true);
                  // Where only a new code helps, asking for one is the main action.
                  return _dead
                      ? PrimaryButton(
                          key: const Key('code-resend'),
                          label: label,
                          loading: _sending,
                          onPressed: onPressed,
                        )
                      : _quietButton(label, onPressed, key: const Key('code-resend'));
                },
              ),
              const SizedBox(height: 4),
              Text(l.emailCodeSpamHint,
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: p.textMuted)),
              const SizedBox(height: 16),
              Divider(color: p.border),
              const SizedBox(height: 4),
              _quietButton(l.emailCodeLinkInstead, _checking ? null : () => _useLink(),
                  key: const Key('code-link')),
              _quietButton(l.emailCodeLater, _leave, key: const Key('code-later'), color: p.textSecondary),
            ],
          ),
        ),
      ],
    );
  }

  /// What is going on, or what went wrong. Screen readers announce each change.
  Widget _status(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final problem = _problem;
    final String? text = _checking
        ? l.emailCodeChecking
        : switch (problem) {
            _Problem.wrong => l.emailCodeWrong(_triesLeft),
            _Problem.expired => l.emailCodeExpired,
            _Problem.tooMany => l.emailCodeTooMany,
            _Problem.offline => l.emailCodeOffline,
            _Problem.failed => l.emailCodeFailed,
            _Problem.limit => l.emailCodeLimit,
            _Problem.clipboard => l.emailCodeClipboardFailed,
            _Problem.pasteNothing => l.emailCodePasteNothing,
            _Problem.pasteSeveral => l.emailCodePasteSeveral,
            null => _resent ? l.emailCodeResent : null,
          };
    final bad = !_checking && problem != null;
    final color = bad ? p.dangerText : p.textSecondary;
    final canRetry = !_checking && (problem == _Problem.offline || problem == _Problem.failed);
    final duration = motionDuration(context, const Duration(milliseconds: 200));
    final content = Column(
      key: ValueKey(text),
      children: [
        if (text != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_checking && !reduceMotionOf(context))
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4))
                else
                  Icon(
                    _checking
                        ? Icons.hourglass_top_rounded
                        : problem == _Problem.offline
                            ? Icons.wifi_off_rounded
                            : bad
                                ? Icons.error_outline_rounded
                                : Icons.check_circle_outline_rounded,
                    size: 20,
                    color: color,
                  ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(text,
                      key: const Key('code-status'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color)),
                ),
              ],
            ),
          ),
        if (canRetry)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SmallButton(
              key: const Key('code-retry'),
              label: l.commonTryAgain,
              icon: Icons.refresh_rounded,
              onPressed: _retry,
              background: AppColors.primary,
              foreground: Colors.white,
            ),
          ),
      ],
    );
    return Semantics(
      container: true,
      liveRegion: true,
      child: AnimatedSize(
        // A zero duration is not allowed here, so reduced motion makes it as good as instant.
        duration: duration == Duration.zero ? const Duration(microseconds: 1) : duration,
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: double.infinity,
          // The old line is gone before the new one shows.
          child: AnimatedSwitcher(
            duration: duration,
            switchInCurve: const Interval(0.5, 1),
            switchOutCurve: const Interval(0.5, 1),
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _linkView(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final failed = _link == _Link.failed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(l.emailCodeLinkTitle),
        const SizedBox(height: 8),
        if (_codesUnavailable && _services.emailCodes != null) ...[
          Text(l.emailCodeUnavailable,
              textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: p.textBody)),
          const SizedBox(height: 8),
        ],
        Semantics(
          container: true,
          liveRegion: true,
          child: _about(switch (_link) {
            _Link.sending => l.emailCodeLinkSending,
            _Link.sent => l.emailCodeLinkSent,
            _Link.failed => l.emailCodeLinkNotSent,
          }),
        ),
        const SizedBox(height: 24),
        PrimaryButton(
          key: const Key('link-verified'),
          label: l.verifyIHaveVerified,
          loading: _checkingLink,
          onPressed: () => _checkLink(),
        ),
        if (_notYet)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(l.verifyNotYet,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.dangerText)),
            ),
          ),
        const SizedBox(height: 8),
        CooldownBuilder(
          cooldown: _services.verificationEmail,
          uid: _uid,
          builder: (context, seconds) => _quietButton(
            seconds == 0 || failed ? l.verifyResend : l.verifyResendIn(seconds),
            _link == _Link.sending || (seconds > 0 && !failed) ? null : () => _useLink(),
            key: const Key('link-resend'),
          ),
        ),
        const SizedBox(height: 8),
        Divider(color: p.border),
        const SizedBox(height: 4),
        if (_services.emailCodes != null && !_codesUnavailable)
          _quietButton(l.emailCodeUseCode, _useCode, key: const Key('link-use-code')),
        _quietButton(l.emailCodeLater, _leave, key: const Key('code-later'), color: p.textSecondary),
      ],
    );
  }

  Widget _doneView(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Column(
          children: [
            _title(l.emailCodeDone),
            const SizedBox(height: 8),
            Text(l.emailCodeDoneBody,
                textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: p.textSecondary)),
          ],
        ),
      ),
    );
  }
}

/// Fades a part of the screen in as it rises, each [order] a little after the one before.
class _Rise extends StatelessWidget {
  const _Rise({required this.animation, required this.order, required this.child});

  final Animation<double> animation;
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final start = math.min(0.55, order * 0.09);
    final curve = Interval(start, start + 0.45, curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: animation,
      builder: (_, child) {
        final t = curve.transform(animation.value);
        return Opacity(
          opacity: t,
          // Read out from the start, whatever it looks like.
          alwaysIncludeSemantics: true,
          child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: child),
        );
      },
      child: child,
    );
  }
}

/// The code a local emulator answered with, since no email is sent there. It only ever has one in
/// an emulator build (see [FunctionsEmailCodeRepository]).
class _TestHint extends StatelessWidget {
  const _TestHint({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final dark = context.isDark;
    return Container(
      key: const Key('code-test-hint'),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 4, 10),
      decoration: BoxDecoration(
        color: dark ? AppColors.amber900.withValues(alpha: 0.35) : AppColors.amber50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppColors.amber500 : AppColors.amber600, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(Icons.science_outlined, size: 22, color: dark ? AppColors.amber300 : AppColors.amber700),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.emailCodeTestTitle,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: dark ? AppColors.amber300 : AppColors.amber700)),
                Text(l.emailCodeTestBody, style: TextStyle(fontSize: 14, color: p.textPrimary)),
                Text(code,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                        fontSize: 20, letterSpacing: 4, fontWeight: FontWeight.w800, color: p.textPrimary)),
              ],
            ),
          ),
          IconButton(
            tooltip: l.emailCodeTestCopy,
            icon: Icon(Icons.copy_rounded, color: p.textBody),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (context.mounted) showToast(context, l.emailCodeTestCopied, ToastType.info);
            },
          ),
        ],
      ),
    );
  }
}
