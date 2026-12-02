import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));

const _student = UserProfile(id: 'u1', name: 'Seun Daniel', email: 'user@example.test', role: UserRole.student);
const _zw = CodeInput.rest;

class _Auth extends FakeAuthRepository {
  _Auth() : super(uid: _student.id) {
    emailVerified = false;
  }

  /// What a reload finds out.
  bool verifiedOnReload = false;
  bool reloadFails = false;
  int reloads = 0;
  AppFailure? linkFailure;

  @override
  Future<bool> reloadEmailVerification() async {
    reloads++;
    if (reloadFails) throw const AppFailure('offline', code: FailureCodes.networkFailed);
    if (verifiedOnReload) emailVerified = true;
    return emailVerified;
  }

  @override
  Future<void> sendEmailVerification() async {
    if (linkFailure != null) throw linkFailure!;
    await super.sendEmailVerification();
  }
}

/// Answers as the test says. A confirmed code verifies the account, as the server would.
class _Codes implements EmailCodeRepository {
  _Codes(this.auth);

  final _Auth auth;
  final sends = <({String language, bool fresh})>[];
  final confirms = <String>[];

  /// Answers to the next sends and confirms, in order; an [AppFailure] is thrown.
  final sendAnswers = <Object>[];
  final confirmAnswers = <Object>[];

  /// Holds the next answers back until completed.
  Completer<void>? sendGate;
  Completer<void>? confirmGate;

  static const sent = EmailCodeSend(EmailCodeSendStatus.sent, retryAfter: Duration(seconds: 60));
  static const verified = EmailCodeCheck(EmailCodeCheckStatus.verified);
  static EmailCodeCheck wrong(int left) => EmailCodeCheck(EmailCodeCheckStatus.wrong, triesLeft: left);

  @override
  Future<EmailCodeSend> send({required String language, bool fresh = false}) async {
    sends.add((language: language, fresh: fresh));
    final answer = sendAnswers.isEmpty ? sent : sendAnswers.removeAt(0);
    await sendGate?.future;
    if (answer is AppFailure) throw answer;
    return answer as EmailCodeSend;
  }

  @override
  Future<EmailCodeCheck> confirm(String code) async {
    confirms.add(code);
    final answer = confirmAnswers.isEmpty ? verified : confirmAnswers.removeAt(0);
    await confirmGate?.future;
    if (answer is AppFailure) throw answer;
    final check = answer as EmailCodeCheck;
    if (check.status == EmailCodeCheckStatus.verified) auth.verifiedOnReload = true;
    return check;
  }
}

const _offline = AppFailure('No internet connection.', code: FailureCodes.networkFailed);

class _Harness {
  _Harness({bool withCodes = true}) {
    codes = _Codes(auth);
    services = UniStayServices(
      auth: auth,
      users: users,
      properties: FakePropertyRepository(),
      reviews: UnusedReviewRepository(),
      bookings: UnusedBookingRepository(),
      chat: UnusedChatRepository(),
      notifications: UnusedNotificationRepository(),
      reports: UnusedReportRepository(),
      admin: UnusedAdminRepository(),
      devices: FakeDeviceRepository(),
      push: push,
      emailCodes: withCodes ? codes : null,
      verificationEmail: ResendCooldown(clock: () => now),
      emailCodeWait: ResendCooldown(clock: () => now),
    );
  }

  DateTime now = DateTime(2026, 12, 1, 12);
  final auth = _Auth();
  final users = FakeUserRepository(profile: _student);
  final push = FakePushGateway();
  late final _Codes codes;
  late final UniStayServices services;
  late SessionCubit session;
  late GoRouter router;

  /// The app at the code screen: opened from the home screen (as from the banner), or alone.
  Future<void> pump(
    WidgetTester tester, {
    bool opened = true,
    Locale locale = const Locale('en'),
    ThemeData? theme,
    bool still = false,
    double textScale = 1,
    bool settle = true,
  }) async {
    session = SessionCubit(auth: auth, users: users, push: push);
    addTearDown(session.close);
    router = GoRouter(
      initialLocation: opened ? '/home' : SharedRoutes.verifyEmail,
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, __) =>
              const Scaffold(body: SingleChildScrollView(child: Column(children: [VerificationBanner(), Text('HOME')]))),
        ),
        GoRoute(path: SharedRoutes.loading, builder: (_, s) => Text('LOADING ${s.uri.query}')),
        GoRoute(path: SharedRoutes.verifyEmail, pageBuilder: (_, s) => emailCodePage(s)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      RepositoryProvider<UniStayServices>.value(
        value: services,
        child: BlocProvider<SessionCubit>.value(
          value: session,
          child: MaterialApp.router(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: theme ?? AppTheme.light,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(disableAnimations: still, textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    if (opened) {
      unawaited(router.push(SharedRoutes.verifyEmail));
      await tester.pump();
    }
    if (settle) await _frames(tester);
  }
}

/// Lets answers arrive and short animations end. (The caret blinks for ever, so the tree never
/// settles by itself.)
Future<void> _frames(WidgetTester tester, [int count = 8]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Ends what is left running: the check mark's pause, a toast.
Future<void> _finish(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pump(const Duration(seconds: 1));
}

CheckMarkPainter _check(WidgetTester tester) =>
    tester.widget<CustomPaint>(find.byKey(const Key('code-check'))).painter! as CheckMarkPainter;

EnvelopePainter _envelope(WidgetTester tester) =>
    tester.widget<CustomPaint>(find.byKey(const Key('code-header'))).painter! as EnvelopePainter;

/// How far the current box has lifted off the row.
double _lift(WidgetTester tester, int box) => tester.getCenter(find.byKey(Key('code-cell-$box'))).dy;

/// How far the digit of [box] has appeared, from 0 to 1.
double _popped(WidgetTester tester, int box) =>
    tester.widget<Opacity>(find.byKey(Key('code-pop-$box'))).opacity;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

/// The six boxes as text, an empty one as '_'.
String _boxes(WidgetTester tester) => [
      for (var i = 0; i < 6; i++)
        find.byKey(Key('code-digit-$i')).evaluate().isEmpty
            ? '_'
            : tester.widget<Text>(find.byKey(Key('code-digit-$i'))).data!,
    ].join();

/// What a platform sends: the field's whole new text, with the cursor at its end.
Future<void> _platform(WidgetTester tester, String text, {TextRange composing = TextRange.empty}) async {
  tester.testTextInput.updateEditingValue(TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
    composing: composing,
  ));
  await tester.pump();
}

/// A key of the on-screen keyboard: one character beside the resting one.
Future<void> _type(WidgetTester tester, String digits) async {
  for (final digit in digits.split('')) {
    await _platform(tester, '$_zw$digit');
  }
}

/// A paste by the keyboard, the field's own menu or a browser: it goes in at the cursor, behind the
/// resting character, and arrives as the field's whole new text.
Future<void> _paste(WidgetTester tester, String text) => _platform(tester, '$_zw$text');

/// The on-screen keyboard's backspace removes the resting character.
Future<void> _backspace(WidgetTester tester) => _platform(tester, '');

String? _clipboard;
bool _clipboardFails = false;

void main() {
  setUp(() {
    _clipboard = null;
    _clipboardFails = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        if (_clipboardFails) throw PlatformException(code: 'denied');
        return _clipboard == null ? null : <String, dynamic>{'text': _clipboard};
      }
      if (call.method == 'Clipboard.setData') _clipboard = (call.arguments as Map)['text'] as String?;
      if (call.method == 'Clipboard.hasStrings') return <String, dynamic>{'value': _clipboard != null};
      return null;
    });
  });

  group('opening', () {
    testWidgets('asks for a code once, in the app\'s language, and shows six empty boxes', (tester) async {
      final h = _Harness();
      await h.pump(tester, locale: const Locale('ar'));
      expect(h.codes.sends, [(language: 'ar', fresh: false)]);
      expect(_boxes(tester), '______');
      expect(find.textContaining('user@example.test', findRichText: true), findsOneWidget);
      expect(find.text(_ar.emailCodeTitle), findsOneWidget);
    });

    testWidgets('the field takes digits from a numeric keyboard and offers one-time-code autofill', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.keyboardType, TextInputType.number);
      expect(field.autofillHints, [AutofillHints.oneTimeCode]);
      expect(field.focusNode.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(tester.testTextInput.setClientArgs!['autofill']['hints'], [anything]);
      expect(find.byKey(const Key('code-caret')), findsOneWidget);
    });

    testWidgets('says it is sending until the answer comes', (tester) async {
      final h = _Harness();
      h.codes.sendGate = Completer();
      await h.pump(tester);
      expect(find.textContaining(_en.emailCodeSendingTo('').split(' to ').first, findRichText: true), findsOneWidget);
      h.codes.sendGate!.complete();
      await _frames(tester);
      expect(find.textContaining('we sent to', findRichText: true), findsOneWidget);
    });

    testWidgets('an answer that comes after turning to the link does not pull back', (tester) async {
      final h = _Harness();
      h.codes.sendGate = Completer();
      await h.pump(tester);
      await _tap(tester, find.byKey(const Key('code-link')));
      await _frames(tester);
      h.codes.sendGate!.complete();
      await _frames(tester);
      expect(find.text(_en.emailCodeLinkTitle), findsOneWidget);
      expect(find.byType(CodeInput), findsNothing);
    });

    testWidgets('an open paste menu goes when the code arrives or the screen closes', (tester) async {
      final h = _Harness();
      h.codes.confirmGate = Completer();
      await h.pump(tester);
      await tester.longPress(find.byKey(const Key('code-box-0')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Paste'), findsOneWidget);
      await _platform(tester, '654321');
      await _frames(tester, 3);
      expect(find.text('Paste'), findsNothing);
      h.codes.confirmGate!.complete();
      await _finish(tester);
      unawaited(h.router.push(SharedRoutes.verifyEmail));
      h.auth.emailVerified = false;
      h.auth.verifiedOnReload = false;
      await _frames(tester);
      await tester.longPress(find.byKey(const Key('code-box-0')));
      await tester.pump(const Duration(milliseconds: 300));
      h.router.pop();
      await _frames(tester);
      expect(find.text('Paste'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an account verified already is told so and moved on', (tester) async {
      final h = _Harness()..auth.emailVerified = true;
      await h.pump(tester);
      expect(h.codes.sends, isEmpty);
      expect(find.text(_en.emailCodeDone), findsOneWidget);
      await _finish(tester);
      expect(find.text('HOME'), findsOneWidget);
    });
  });

  group('typing', () {
    testWidgets('moves on box by box, and the full code goes by itself', (tester) async {
      final h = _Harness();
      h.codes.confirmGate = Completer();
      await h.pump(tester);
      await _type(tester, '12345');
      expect(_boxes(tester), '12345_');
      expect(h.codes.confirms, isEmpty);
      await _type(tester, '6');
      expect(_boxes(tester), '123456');
      expect(h.codes.confirms, ['123456']);
      expect(find.text(_en.emailCodeChecking), findsOneWidget);
      h.codes.confirmGate!.complete();
      await _finish(tester);
    });

    testWidgets('takes Arabic digits and ignores anything else', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _type(tester, '١٢');
      await _type(tester, 'a');
      await _type(tester, '-');
      await _type(tester, ' ');
      await _type(tester, '.');
      expect(_boxes(tester), '12____');
      expect(find.byKey(const Key('code-status')), findsNothing);
      await _type(tester, '۳');
      expect(_boxes(tester), '123___');
    });

    testWidgets('the field returns to rest after each key', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _type(tester, '1');
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.controller.text, _zw);
      expect(field.controller.selection, const TextSelection.collapsed(offset: 1));
      // The platform was told, so its next change starts from there.
      expect(tester.testTextInput.editingState!['text'], _zw);
    });

    testWidgets('works with the text a keyboard appends to what the field holds', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await tester.enterText(find.byType(EditableText), '${_zw}7');
      await tester.pump();
      expect(_boxes(tester), '7_____');
    });

    testWidgets('a keyboard that composes the digits does not double them', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      for (var n = 1; n <= 4; n++) {
        await _platform(tester, '$_zw${'1234'.substring(0, n)}', composing: TextRange(start: 1, end: 1 + n));
      }
      expect(_boxes(tester), '1234__');
      // It rewrites the last digit, then commits the word.
      await _platform(tester, '${_zw}1235', composing: const TextRange(start: 1, end: 5));
      expect(_boxes(tester), '1235__');
      await _platform(tester, '${_zw}1235');
      expect(_boxes(tester), '1235__');
      expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, _zw);
      expect(h.codes.confirms, isEmpty);
    });

    testWidgets('a composing keyboard\'s own backspace takes one digit', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _platform(tester, '${_zw}12', composing: const TextRange(start: 1, end: 3));
      await _platform(tester, '${_zw}1', composing: const TextRange(start: 1, end: 2));
      expect(_boxes(tester), '1_____');
    });
  });

  group('backspace', () {
    testWidgets('on the on-screen keyboard goes back, again and again', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _type(tester, '123');
      await _backspace(tester);
      expect(_boxes(tester), '12____');
      await _backspace(tester);
      await _backspace(tester);
      await _backspace(tester);
      expect(_boxes(tester), '______');
      await _type(tester, '9');
      expect(_boxes(tester), '9_____');
    });

    testWidgets('on a hardware keyboard goes back', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _type(tester, '12');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(_boxes(tester), '1_____');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(_boxes(tester), '______');
    });
  });

  group('tapping a box', () {
    testWidgets('moves there to correct it, and the corrected code goes', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.add(_Codes.wrong(4));
      await h.pump(tester);
      await _paste(tester, '193456');
      await _frames(tester);
      await tester.tap(find.byKey(const Key('code-box-1')));
      await tester.pump();
      await _type(tester, '2');
      expect(_boxes(tester), '123456');
      expect(h.codes.confirms, ['193456', '123456']);
      await _finish(tester);
    });

    testWidgets('before the code is full, types there', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _type(tester, '12');
      await tester.tap(find.byKey(const Key('code-box-4')));
      await tester.pump();
      await _type(tester, '5');
      expect(_boxes(tester), '12__5_');
    });

    testWidgets('brings the keyboard back', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      tester.testTextInput.hide();
      await tester.tap(find.byKey(const Key('code-box-0')));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
    });

    testWidgets('arrow keys move between the boxes, in Arabic too', (tester) async {
      final h = _Harness();
      await h.pump(tester, locale: const Locale('ar'));
      await _type(tester, '123');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await _type(tester, '9');
      expect(_boxes(tester), '193___');
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await _type(tester, '8');
      expect(_boxes(tester), '893___');
    });
  });

  // Every way a paste can arrive.
  final ways = <String, Future<void> Function(WidgetTester, String)>{
    'the keyboard or a browser': (tester, text) => _paste(tester, text),
    'Ctrl+V': (tester, text) async {
      _clipboard = text;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    },
    'the Paste button': (tester, text) async {
      _clipboard = text;
      await tester.tap(find.byKey(const Key('code-paste')));
      await tester.pump();
    },
    'the long-press menu': (tester, text) async {
      _clipboard = text;
      // Pressing a box also moves there, so the box already current is pressed.
      final cursor = [
        for (var i = 0; i < 6; i++)
          if (find.descendant(of: find.byKey(Key('code-cell-$i')), matching: find.byKey(const Key('code-caret')))
              .evaluate()
              .isNotEmpty)
            i,
      ];
      await tester.longPress(find.byKey(Key('code-box-${cursor.isEmpty ? 5 : cursor.single}')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Paste'), findsOneWidget);
      await tester.tap(find.text('Paste'));
      await tester.pump();
      expect(find.text('Paste'), findsNothing);
    },
    'autofill, which replaces everything': (tester, text) => _platform(tester, text),
  };

  for (final MapEntry(key: way, value: paste) in ways.entries) {
    group('pasting by $way', () {
      Future<_Harness> start(WidgetTester tester, String before) async {
        final h = _Harness();
        // Held, so that the boxes can be read as the paste left them.
        h.codes.confirmGate = Completer();
        await h.pump(tester);
        await _type(tester, before);
        return h;
      }

      Future<void> end(WidgetTester tester, _Harness h) async {
        h.codes.confirmGate!.complete();
        await _finish(tester);
      }

      for (final text in const ['654321', '654 321', '654-321', 'Your code is 654321.']) {
        testWidgets('"$text" fills all six boxes from the first, after three typed digits', (tester) async {
          final h = await start(tester, '123');
          await paste(tester, text);
          expect(_boxes(tester), '654321');
          expect(h.codes.confirms, ['654321']);
          await end(tester, h);
        });
      }

      testWidgets('a full code into empty boxes never lands in one box', (tester) async {
        final h = await start(tester, '');
        await paste(tester, '654321');
        expect(_boxes(tester), '654321');
        expect(h.codes.confirms, ['654321']);
        await end(tester, h);
      });

      testWidgets('the remaining three after three typed digits carry on', (tester) async {
        final h = await start(tester, '123');
        await paste(tester, '456');
        expect(_boxes(tester), '123456');
        expect(h.codes.confirms, ['123456']);
        await end(tester, h);
      });

      testWidgets('fewer digits fill from the current box', (tester) async {
        final h = await start(tester, '1');
        await paste(tester, '23');
        expect(_boxes(tester), '123___');
        expect(h.codes.confirms, isEmpty);
        await end(tester, h);
      });

      testWidgets('digits past the sixth box are dropped', (tester) async {
        final h = await start(tester, '123');
        await paste(tester, '4567890');
        expect(_boxes(tester), '123456');
        expect(h.codes.confirms, ['123456']);
        await end(tester, h);
      });

      testWidgets('Arabic digits among words count', (tester) async {
        final h = await start(tester, '12');
        await paste(tester, 'رمزك: ٦٥٤ ٣٢١');
        expect(_boxes(tester), '654321');
        await end(tester, h);
      });

      testWidgets('lines of an email do not run its numbers together', (tester) async {
        final h = await start(tester, '123');
        await paste(tester, 'Your code:\n654321\n10 minutes');
        expect(_boxes(tester), '654321');
        await end(tester, h);
      });

      testWidgets('two different codes change nothing, and say so', (tester) async {
        final h = await start(tester, '12');
        await paste(tester, '111111 or 222222');
        expect(_boxes(tester), '12____');
        expect(h.codes.confirms, isEmpty);
        expect(find.text(_en.emailCodePasteSeveral), findsOneWidget);
        await end(tester, h);
      });

      testWidgets('a text without digits changes nothing, and says so', (tester) async {
        final h = await start(tester, '12');
        await paste(tester, 'hello there');
        expect(_boxes(tester), '12____');
        expect(find.text(_en.emailCodePasteNothing), findsOneWidget);
        await end(tester, h);
      });
    });
  }

  group('pasting', () {
    testWidgets('over a keyboard\'s composing digits fills the code', (tester) async {
      final h = _Harness();
      h.codes.confirmGate = Completer();
      await h.pump(tester);
      await _platform(tester, '${_zw}12', composing: const TextRange(start: 1, end: 3));
      await _platform(tester, '${_zw}12654321');
      expect(_boxes(tester), '654321');
      expect(h.codes.confirms, ['654321']);
      h.codes.confirmGate!.complete();
      await _finish(tester);
    });

    testWidgets('before the resting character, or over all of it, is the same', (tester) async {
      for (final text in ['654321$_zw', '654321']) {
        final h = _Harness();
        h.codes.confirmGate = Completer();
        await h.pump(tester);
        await _platform(tester, text);
        expect(_boxes(tester), '654321', reason: text);
        h.codes.confirmGate!.complete();
        await _finish(tester);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('into a tapped box fills from there', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await tester.tap(find.byKey(const Key('code-box-3')));
      await tester.pump();
      await _paste(tester, '45');
      expect(_boxes(tester), '___45_');
    });

    testWidgets('a clipboard that cannot be read says to use the keyboard', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      _clipboardFails = true;
      await tester.tap(find.byKey(const Key('code-paste')));
      await _frames(tester);
      expect(find.text(_en.emailCodeClipboardFailed), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an empty clipboard says there are no digits', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await tester.tap(find.byKey(const Key('code-paste')));
      await _frames(tester);
      expect(find.text(_en.emailCodePasteNothing), findsOneWidget);
    });

    testWidgets('keeps the keyboard open', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      _clipboard = '12';
      await tester.tap(find.byKey(const Key('code-paste')));
      await tester.pump();
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
    });

    testWidgets('a pasted code appears box after box', (tester) async {
      final h = _Harness();
      h.codes.confirmGate = Completer();
      await h.pump(tester);
      await _paste(tester, '654321');
      double opacity(int box) => _popped(tester, box);
      await tester.pump(const Duration(milliseconds: 100));
      expect(opacity(0), greaterThan(0));
      expect(opacity(5), 0);
      expect(opacity(0), greaterThan(opacity(2)));
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 6; i++) {
        expect(opacity(i), 1);
      }
      h.codes.confirmGate!.complete();
      await _finish(tester);
    });
  });

  group('one submission', () {
    testWidgets('whatever arrives while a code is checked is ignored', (tester) async {
      final h = _Harness();
      h.codes.confirmGate = Completer();
      await h.pump(tester);
      await _paste(tester, '654321');
      await _paste(tester, '654321');
      await _paste(tester, '111111');
      await _backspace(tester);
      await _type(tester, '9');
      await tester.tap(find.byKey(const Key('code-box-0')));
      await tester.tap(find.byKey(const Key('code-paste')), warnIfMissed: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(h.codes.confirms, ['654321']);
      expect(_boxes(tester), '654321');
      // The keyboard stays.
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      h.codes.confirmGate!.complete();
      await _frames(tester, 2);
      expect(h.codes.confirms, ['654321']);
      await _finish(tester);
    });

    testWidgets('a refused code is not sent again, however it is entered again', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.add(_Codes.wrong(4));
      await h.pump(tester);
      await _paste(tester, '111111');
      await _frames(tester);
      await _paste(tester, '111111');
      await _frames(tester);
      await tester.tap(find.byKey(const Key('code-box-5')));
      await _type(tester, '1');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _frames(tester);
      expect(h.codes.confirms, ['111111']);
      expect(find.text(_en.emailCodeWrong(4)), findsOneWidget);
    });
  });

  group('a wrong code', () {
    testWidgets('shakes the boxes and says how many tries are left', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.addAll([_Codes.wrong(4), _Codes.wrong(1)]);
      await h.pump(tester);
      final still = tester.getCenter(find.byKey(const Key('code-box-0'))).dx;
      await _paste(tester, '111111');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.getCenter(find.byKey(const Key('code-box-0'))).dx, isNot(closeTo(still, 0.5)));
      await _frames(tester);
      expect(tester.getCenter(find.byKey(const Key('code-box-0'))).dx, closeTo(still, 0.01));
      expect(find.text('That code is not right. 4 tries left.'), findsOneWidget);
      expect(_boxes(tester), '111111');

      // A digit typed now starts a new code.
      await _type(tester, '2');
      expect(_boxes(tester), '2_____');
      await _frames(tester, 3);
      expect(find.byKey(const Key('code-status')), findsNothing);
      await _type(tester, '22222');
      await _frames(tester);
      expect(find.text('That code is not right. 1 try left.'), findsOneWidget);
      expect(h.codes.confirms, ['111111', '222222']);
    });

    testWidgets('after too many tries, only a new code helps', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.add(const EmailCodeCheck(EmailCodeCheckStatus.tooMany));
      await h.pump(tester);
      await _paste(tester, '111111');
      await _frames(tester);
      expect(find.text(_en.emailCodeTooMany), findsOneWidget);
      await _paste(tester, '222222');
      await _type(tester, '3');
      expect(_boxes(tester), '111111');
      expect(h.codes.confirms, ['111111']);
      // Asking for a new one is now the main action, once its wait is over.
      expect(find.widgetWithText(PrimaryButton, 'Resend code in 60 s'), findsOneWidget);
      h.now = h.now.add(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 1));
      await _frames(tester);
      await _tap(tester, find.widgetWithText(PrimaryButton, _en.emailCodeResend));
      await _frames(tester);
      expect(h.codes.sends.last.fresh, isTrue);
      expect(_boxes(tester), '______');
      await _paste(tester, '333333');
      expect(h.codes.confirms.last, '333333');
      await _finish(tester);
    });

    testWidgets('an expired code says so and takes nothing more', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.add(const EmailCodeCheck(EmailCodeCheckStatus.expired));
      await h.pump(tester);
      await _paste(tester, '111111');
      await _frames(tester);
      expect(find.text(_en.emailCodeExpired), findsOneWidget);
      await _paste(tester, '222222');
      expect(h.codes.confirms, ['111111']);
    });

    testWidgets('"expired" for an account verified meanwhile is success', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.add(const EmailCodeCheck(EmailCodeCheckStatus.expired));
      await h.pump(tester);
      h.auth.verifiedOnReload = true;
      await _paste(tester, '111111');
      await _frames(tester, 3);
      expect(find.text(_en.emailCodeDone), findsOneWidget);
      await _finish(tester);
    });
  });

  group('no connection', () {
    testWidgets('keeps the code and tries it again', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.add(_offline);
      await h.pump(tester);
      await _paste(tester, '654321');
      await _frames(tester);
      expect(find.text(_en.emailCodeOffline), findsOneWidget);
      expect(_boxes(tester), '654321');
      await _tap(tester, find.byKey(const Key('code-retry')));
      await tester.pump();
      expect(h.codes.confirms, ['654321', '654321']);
      expect(find.text(_en.emailCodeDone), findsOneWidget);
      await _finish(tester);
    });

    testWidgets('pasting the code again sends it again', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.add(_offline);
      await h.pump(tester);
      await _paste(tester, '654321');
      await _frames(tester);
      await _paste(tester, '654321');
      expect(h.codes.confirms, ['654321', '654321']);
      await _finish(tester);
    });

    testWidgets('another failure says something went wrong', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.add(const AppFailure('x', code: FailureCodes.somethingWrong));
      await h.pump(tester);
      await _paste(tester, '654321');
      await _frames(tester);
      expect(find.text(_en.emailCodeFailed), findsOneWidget);
      expect(find.byKey(const Key('code-retry')), findsOneWidget);
    });

    testWidgets('when the code was asked for, offers to try again and the link', (tester) async {
      final h = _Harness();
      h.codes.sendAnswers.add(_offline);
      await h.pump(tester);
      expect(find.text(_en.emailCodeOffline), findsOneWidget);
      expect(find.byKey(const Key('code-link')), findsOneWidget);
      expect(find.byKey(const Key('code-later')), findsOneWidget);
      await _tap(tester, find.byKey(const Key('code-retry')));
      await _frames(tester);
      expect(h.codes.sends, hasLength(2));
      expect(find.byKey(const Key('code-status')), findsNothing);
    });
  });

  group('resend', () {
    testWidgets('counts down, then sends a new code and starts over', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      expect(find.text('Resend code in 60 s'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('code-resend')));
      await tester.pump();
      expect(h.codes.sends, hasLength(1));
      h.now = h.now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Resend code in 59 s'), findsOneWidget);
      await _type(tester, '12');
      h.now = h.now.add(const Duration(seconds: 59));
      await tester.pump(const Duration(seconds: 1));
      await _tap(tester, find.text(_en.emailCodeResend));
      await _frames(tester);
      expect(h.codes.sends.last.fresh, isTrue);
      expect(_boxes(tester), '______');
      expect(find.text(_en.emailCodeResent), findsOneWidget);
      expect(find.text('Resend code in 60 s'), findsOneWidget);
    });

    testWidgets('a code refused before may be sent again once there is a new one', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.add(_Codes.wrong(4));
      await h.pump(tester);
      await _paste(tester, '111111');
      await _frames(tester);
      h.now = h.now.add(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 1));
      await _tap(tester, find.byKey(const Key('code-resend')));
      await _frames(tester);
      await _paste(tester, '111111');
      expect(h.codes.confirms, ['111111', '111111']);
      await _finish(tester);
    });

    testWidgets('leaving and coming back keeps the wait', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _tap(tester, find.byKey(const Key('code-later')));
      await _frames(tester);
      unawaited(h.router.push(SharedRoutes.verifyEmail));
      h.codes.sendAnswers.add(const EmailCodeSend(EmailCodeSendStatus.sent,
          existing: true, retryAfter: Duration(seconds: 42)));
      await _frames(tester);
      expect(h.codes.sends.last.fresh, isFalse);
      expect(find.text('Resend code in 42 s'), findsOneWidget);
      expect(find.text(_en.emailCodeResent), findsNothing);
    });

    testWidgets('asked too often, shows the long wait and takes the earlier code', (tester) async {
      final h = _Harness();
      h.codes.sendAnswers.add(const EmailCodeSend(EmailCodeSendStatus.wait,
          retryAfter: Duration(minutes: 45), hasCode: true));
      await h.pump(tester);
      expect(find.text('Resend code in 45 min'), findsOneWidget);
      await _paste(tester, '654321');
      expect(h.codes.confirms, ['654321']);
      await _finish(tester);
    });

    testWidgets('asked too often with no code left, says so', (tester) async {
      final h = _Harness();
      h.codes.sendAnswers.add(const EmailCodeSend(EmailCodeSendStatus.wait, retryAfter: Duration(hours: 19)));
      await h.pump(tester);
      expect(find.text(_en.emailCodeLimit), findsOneWidget);
      expect(find.text('Resend code in 19 h'), findsOneWidget);
      await _paste(tester, '654321');
      expect(h.codes.confirms, isEmpty);
      expect(find.byKey(const Key('code-link')), findsOneWidget);
    });
  });

  group('the link', () {
    for (final status in [EmailCodeSendStatus.unavailable, EmailCodeSendStatus.failed]) {
      testWidgets('is sent by itself when the code is ${status.name}', (tester) async {
        final h = _Harness();
        h.codes.sendAnswers.add(EmailCodeSend(status));
        await h.pump(tester);
        expect(h.auth.verificationEmailsSent, hasLength(1));
        expect(find.text(_en.emailCodeLinkTitle), findsOneWidget);
        expect(find.textContaining('We sent a link to', findRichText: true), findsOneWidget);
        // Codes that are not set up are not offered.
        expect(find.byKey(const Key('link-use-code')),
            status == EmailCodeSendStatus.unavailable ? findsNothing : findsOneWidget);
      });
    }

    testWidgets('"Send me a link instead" sends it once, and the code is a tap away', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _tap(tester, find.byKey(const Key('code-link')));
      await _frames(tester);
      expect(h.auth.verificationEmailsSent, hasLength(1));
      expect(find.byType(CodeInput), findsNothing);
      expect(find.text('Resend in 60 s'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('link-use-code')));
      await _frames(tester);
      expect(find.byType(CodeInput), findsOneWidget);
      expect(h.codes.sends.last.fresh, isFalse);
      // Back to the link within the minute: no second email.
      await _tap(tester, find.byKey(const Key('code-link')));
      await _frames(tester);
      expect(h.auth.verificationEmailsSent, hasLength(1));
    });

    testWidgets('"I have verified" says not yet, then succeeds', (tester) async {
      final h = _Harness(withCodes: false);
      await h.pump(tester);
      expect(h.auth.verificationEmailsSent, hasLength(1));
      await _tap(tester, find.byKey(const Key('link-verified')));
      await _frames(tester);
      expect(find.text(_en.verifyNotYet), findsOneWidget);
      h.auth.verifiedOnReload = true;
      await _tap(tester, find.byKey(const Key('link-verified')));
      await _frames(tester, 3);
      expect(find.text(_en.emailCodeDone), findsOneWidget);
      await _finish(tester);
      expect(find.text('HOME'), findsOneWidget);
    });

    testWidgets('coming back to the app after opening it succeeds', (tester) async {
      final h = _Harness(withCodes: false);
      await h.pump(tester);
      h.auth.verifiedOnReload = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _frames(tester, 3);
      expect(find.text(_en.emailCodeDone), findsOneWidget);
      await _finish(tester);
    });

    testWidgets('that cannot be sent says so and can be asked for again', (tester) async {
      final h = _Harness(withCodes: false)..auth.linkFailure = _offline;
      await h.pump(tester);
      expect(find.textContaining('could not be sent', findRichText: true), findsOneWidget);
      h.auth.linkFailure = null;
      await _tap(tester, find.byKey(const Key('link-resend')));
      await _frames(tester);
      expect(h.auth.verificationEmailsSent, hasLength(1));
      expect(find.textContaining('We sent a link to', findRichText: true), findsOneWidget);
    });
  });

  group('success', () {
    testWidgets('draws the check mark, refreshes the account, then moves on', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _paste(tester, '654321');
      await tester.pump();
      await tester.pump(CodeHeader.successDuration);
      await tester.pump(const Duration(milliseconds: 50));
      expect(_check(tester).progress, 1);
      expect(find.text(_en.emailCodeDone), findsOneWidget);
      expect(h.auth.reloads, 1);
      // This device is registered for push now that the address is verified.
      expect(h.push.enabled, ['u1']);
      expect(find.byType(EmailCodeScreen), findsOneWidget);
      await tester.pump(EmailCodeScreen.successPause);
      await _frames(tester);
      expect(find.byType(EmailCodeScreen), findsNothing);
      // The banner is gone with it.
      expect(find.text(_en.emailCodeEnter), findsNothing);
      expect(find.text('HOME'), findsOneWidget);
    });

    testWidgets('the check mark is drawn over time', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      expect(find.byKey(const Key('code-check')), findsNothing);
      await _paste(tester, '654321');
      await tester.pump();
      // The envelope gives way first, then the mark is drawn.
      await tester.pump(const Duration(milliseconds: 100));
      expect(_check(tester).progress, 0);
      await tester.pump(const Duration(milliseconds: 350));
      expect(_check(tester).progress, inExclusiveRange(0, 1));
      await _finish(tester);
    });

    testWidgets('on a small screen scrolls back up to show the check mark', (tester) async {
      tester.view.physicalSize = const Size(360, 560);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final h = _Harness();
      h.codes.confirmGate = Completer();
      await h.pump(tester, textScale: 2);
      await _paste(tester, '654321');
      await _frames(tester);
      final scroll = tester.widget<SingleChildScrollView>(find.byType(SingleChildScrollView)).controller!;
      // The boxes and "Paste" are in sight while typing, further down.
      expect(scroll.offset, greaterThan(0));
      expect(tester.getRect(find.byKey(const Key('code-box-0'))).bottom, lessThanOrEqualTo(560));
      h.codes.confirmGate!.complete();
      await tester.pump();
      await _frames(tester, 6);
      expect(scroll.offset, 0);
      expect(tester.getRect(find.byKey(const Key('code-check'))).top, greaterThanOrEqualTo(0));
      await _finish(tester);
    });

    testWidgets('moves on even when the account cannot be refreshed', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      h.auth.reloadFails = true;
      await _paste(tester, '654321');
      await _finish(tester);
      expect(find.text('HOME'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('after sign up there is nothing to go back to: on through the loading route', (tester) async {
      final h = _Harness();
      await h.pump(tester, opened: false);
      expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);
      await _paste(tester, '654321');
      await _finish(tester);
      expect(find.text('LOADING '), findsOneWidget);
    });
  });

  group('leaving', () {
    testWidgets('"Do this later" goes back', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _tap(tester, find.byKey(const Key('code-later')));
      await _frames(tester);
      expect(find.text('HOME'), findsOneWidget);
      expect(find.byType(EmailCodeScreen), findsNothing);
    });

    testWidgets('the system back button after sign up means later', (tester) async {
      final h = _Harness();
      await h.pump(tester, opened: false);
      await tester.binding.handlePopRoute();
      await _frames(tester);
      expect(find.text('LOADING '), findsOneWidget);
    });

    testWidgets('while a code is checked, its answer is dropped quietly', (tester) async {
      final h = _Harness();
      h.codes.confirmGate = Completer();
      await h.pump(tester);
      await _paste(tester, '654321');
      await _tap(tester, find.byKey(const Key('code-later')));
      await _frames(tester);
      h.codes.confirmGate!.complete();
      await _frames(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the banner opens the screen', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _tap(tester, find.byKey(const Key('code-later')));
      await _frames(tester);
      await tester.tap(find.text(_en.emailCodeEnter));
      await _frames(tester);
      expect(find.byType(EmailCodeScreen), findsOneWidget);
    });
  });

  group('the test hint', () {
    testWidgets('shows the code an emulator answered with, and copies it', (tester) async {
      final h = _Harness();
      h.codes.sendAnswers.add(const EmailCodeSend(EmailCodeSendStatus.sent, testCode: '246802'));
      await h.pump(tester);
      expect(find.byKey(const Key('code-test-hint')), findsOneWidget);
      expect(find.text(_en.emailCodeTestTitle), findsOneWidget);
      await tester.tap(find.byTooltip(_en.emailCodeTestCopy));
      await tester.pump();
      expect(_clipboard, '246802');
      await tester.tap(find.byKey(const Key('code-paste')));
      await tester.pump();
      expect(h.codes.confirms, ['246802']);
      await _finish(tester);
    });

    testWidgets('is not there without one', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      expect(find.byKey(const Key('code-test-hint')), findsNothing);
    });

    testWidgets('a server\'s test code is dropped outside an emulator build', (tester) async {
      Future<Object?> answer(String name, Map<String, Object?> data) async =>
          {'status': 'sent', 'testCode': '246802'};
      final live = await FunctionsEmailCodeRepository(call: answer).send(language: 'en');
      expect(live.testCode, isNull);
      final emulator = await FunctionsEmailCodeRepository(call: answer, emulators: true).send(language: 'en');
      expect(emulator.testCode, '246802');
    });
  });

  group('motion', () {
    testWidgets('the screen arrives in steps, the boxes one after another', (tester) async {
      final h = _Harness();
      await h.pump(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 220));
      double box(int i) => tester
          .widgetList<Opacity>(find.ancestor(of: find.byKey(Key('code-cell-$i')), matching: find.byType(Opacity)))
          .map((o) => o.opacity)
          .reduce((a, b) => a * b);
      expect(box(0), greaterThan(box(5)));
      await _frames(tester);
      expect(box(0), 1);
      expect(box(5), 1);
    });

    testWidgets('the caret blinks', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      final seen = <double>{};
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 110));
        seen.add(tester
            .widget<Opacity>(
                find.ancestor(of: find.byKey(const Key('code-caret')), matching: find.byType(Opacity)).first)
            .opacity);
      }
      expect(seen, containsAll([0.0, 1.0]));
    });

    testWidgets('the envelope waits shut while sending, then opens and the letter rises', (tester) async {
      final h = _Harness();
      h.codes.sendGate = Completer();
      await h.pump(tester);
      expect(_envelope(tester).openness, 0);
      h.codes.sendGate!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(_envelope(tester).openness, inExclusiveRange(0, 1));
      await _frames(tester);
      expect(_envelope(tester).openness, 1);
    });

    testWidgets('the envelope floats while it waits', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      final seen = <double>[];
      for (var i = 0; i < 26; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        seen.add(_envelope(tester).lift);
      }
      expect(seen.reduce((a, b) => a > b ? a : b), greaterThan(4));
      expect(seen.reduce((a, b) => a < b ? a : b), lessThan(-4));
    });

    testWidgets('the dots on the letter and the bar fill as the code is typed', (tester) async {
      final h = _Harness();
      h.codes.confirmGate = Completer();
      await h.pump(tester);
      double bar() => tester.getSize(find.byKey(const Key('code-progress'))).width;
      expect(bar(), 0);
      await _type(tester, '12');
      await tester.pump(const Duration(milliseconds: 120));
      expect(_envelope(tester).filled, inExclusiveRange(0, 2));
      await _frames(tester);
      expect(_envelope(tester).filled, 2);
      final third = bar();
      await _type(tester, '3456');
      await _frames(tester, 4);
      expect(bar(), closeTo(third * 3, 0.5));
      h.codes.confirmGate!.complete();
      await _finish(tester);
    });

    testWidgets('a wrong code wobbles the envelope, which settles again', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.add(_Codes.wrong(4));
      await h.pump(tester);
      expect(_envelope(tester).tilt, 0);
      await _paste(tester, '111111');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(_envelope(tester).tilt.abs(), greaterThan(0.05));
      expect(_envelope(tester).wrong, isTrue);
      await _frames(tester);
      expect(_envelope(tester).tilt, 0);
    });

    testWidgets('a new code flies in: out to one side, back from the other', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      expect(_envelope(tester).pose.offset, Offset.zero);
      h.now = h.now.add(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 1));
      await _tap(tester, find.byKey(const Key('code-resend')));
      await tester.pump(const Duration(milliseconds: 230));
      expect(_envelope(tester).pose.offset.dx, greaterThan(40));
      await tester.pump(const Duration(milliseconds: 150));
      expect(_envelope(tester).pose.offset.dx, lessThan(-40));
      await _frames(tester);
      expect(_envelope(tester).pose.offset, Offset.zero);
      expect(_envelope(tester).openness, 1);
    });

    testWidgets('the current box lifts off the row and glows', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      List<BoxShadow> glow(int box) =>
          (tester.widget<DecoratedBox>(find.byKey(Key('code-glow-$box'))).decoration as BoxDecoration).boxShadow!;
      expect(_lift(tester, 0), lessThan(_lift(tester, 1) - 3));
      expect(glow(1), isEmpty);
      final first = glow(0).single.blurRadius;
      await tester.pump(const Duration(milliseconds: 450));
      expect(glow(0).single.blurRadius, isNot(first));
      await _type(tester, '1');
      await _frames(tester, 4);
      expect(_lift(tester, 1), lessThan(_lift(tester, 0) - 3));
    });

    testWidgets('the screen fades and rises in, and out again', (tester) async {
      final h = _Harness();
      await h.pump(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      double shown() => tester
          .widgetList<FadeTransition>(
              find.ancestor(of: find.byType(EmailCodeScreen), matching: find.byType(FadeTransition)))
          .map((f) => f.opacity.value)
          .reduce((a, b) => a * b);
      expect(shown(), inExclusiveRange(0, 1));
      await _frames(tester);
      expect(shown(), 1);
      await _tap(tester, find.byKey(const Key('code-later')));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('with reduced motion nothing moves', (tester) async {
      final h = _Harness();
      h.codes.confirmAnswers.add(_Codes.wrong(4));
      await h.pump(tester, still: true, settle: false);
      await tester.pump();
      await tester.pump();
      // Everything is in place at once, and nothing keeps ticking: not even the caret.
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byKey(const Key('code-caret')), findsOneWidget);
      // The envelope is drawn still, already open, with no float.
      expect(_envelope(tester).openness, 1);
      expect(_envelope(tester).lift, 0);
      final x = tester.getCenter(find.byKey(const Key('code-box-0'))).dx;
      await _paste(tester, '111111');
      await tester.pump();
      // No cascade and no shake.
      for (var i = 0; i < 6; i++) {
        expect(_popped(tester, i), 1);
      }
      expect(tester.getCenter(find.byKey(const Key('code-box-0'))).dx, x);
      expect(_envelope(tester).tilt, 0);
      expect(_envelope(tester).filled, 6);
      await tester.pumpAndSettle();
      h.now = h.now.add(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 1));
      await _tap(tester, find.byKey(const Key('code-resend')));
      // A new code: no flight.
      expect(_envelope(tester).pose.offset, Offset.zero);
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await _type(tester, '222222');
      await tester.pump();
      await tester.pump();
      expect(_check(tester).progress, 1);
      await _finish(tester);
    });
  });

  group('layout and access', () {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final dark in [false, true]) {
        for (final scale in [1.0, 2.0]) {
          final name = '${locale.languageCode}, ${dark ? 'dark' : 'light'}, text at ${(scale * 100).round()}%';
          testWidgets('fits a 360 px phone in every state: $name', (tester) async {
            tester.view.physicalSize = const Size(360, 640);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            final semantics = tester.ensureSemantics();
            final h = _Harness();
            h.codes.sendAnswers.add(const EmailCodeSend(EmailCodeSendStatus.sent,
                retryAfter: Duration(seconds: 60), testCode: '246802'));
            h.codes.confirmAnswers.addAll([_offline, _Codes.wrong(4), const EmailCodeCheck(EmailCodeCheckStatus.tooMany)]);
            await h.pump(tester, locale: locale, theme: dark ? AppTheme.dark : AppTheme.light, textScale: scale);

            Future<void> check() async {
              await _frames(tester);
              expect(tester.takeException(), isNull);
              await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
              await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
              await expectLater(tester, meetsGuideline(textContrastGuideline));
            }

            await check();
            // The boxes read left to right in either language, and are easy to touch.
            final xs = [for (var i = 0; i < 6; i++) tester.getCenter(find.byKey(Key('code-box-$i'))).dx];
            expect(xs, [...xs]..sort());
            for (var i = 0; i < 6; i++) {
              final size = tester.getSize(find.byKey(Key('code-box-$i')));
              expect(size.width, greaterThanOrEqualTo(48));
              expect(size.height, greaterThanOrEqualTo(48));
            }
            await _paste(tester, '111111');
            await check(); // no connection
            await _paste(tester, '222222');
            await check(); // wrong
            await _paste(tester, '333333');
            await check(); // too many
            await tester.ensureVisible(find.byKey(const Key('code-link')));
            await _frames(tester, 2);
            await _tap(tester, find.byKey(const Key('code-link')));
            await check();
            h.auth.verifiedOnReload = true;
            await tester.ensureVisible(find.byKey(const Key('link-verified')));
            await _frames(tester, 2);
            await _tap(tester, find.byKey(const Key('link-verified')));
            await _frames(tester, 4);
            expect(tester.takeException(), isNull);
            semantics.dispose();
            await _finish(tester);
          });
        }
      }
    }

    testWidgets('a screen reader hears one field, with what is in it, and the changes', (tester) async {
      final semantics = tester.ensureSemantics();
      final h = _Harness();
      h.codes.confirmAnswers.add(_Codes.wrong(4));
      await h.pump(tester);
      await _type(tester, '12');
      final field = find.semantics.byPredicate((n) => n.label.contains(_en.emailCodeBoxesLabel(2)));
      expect(field, findsOne);
      final data = field.evaluate().single.getSemanticsData();
      expect(data.label, '${_en.emailCodeBoxesLabel(2)}, 1 2');
      expect(data.flagsCollection.isTextField, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(data.hasAction(SemanticsAction.paste), isTrue);
      expect(data.hint, contains(_en.emailCodeBoxesHint));
      // The digits are not read a second time from the drawn boxes.
      expect(find.semantics.byLabel('1'), findsNothing);
      await _paste(tester, '111111');
      await _frames(tester);
      expect(
        find.semantics.byPredicate((n) =>
            n.flagsCollection.isLiveRegion && n.label.contains(_en.emailCodeWrong(4))),
        findsOne,
      );
      semantics.dispose();
    });
  });
}
