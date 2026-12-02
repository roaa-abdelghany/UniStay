import 'json_utils.dart';

/// What came of asking for an email verification code.
enum EmailCodeSendStatus {
  /// A code was sent, or one sent earlier still works.
  sent,

  /// Asked too often: nothing was sent.
  wait,

  /// Codes cannot be sent: no sender is set up, or the day's emails are used up.
  unavailable,

  /// The email could not be sent.
  failed,

  /// The address is verified already.
  verified,
}

/// The answer to asking for a code (the `sendEmailCode` function).
class EmailCodeSend {
  const EmailCodeSend(
    this.status, {
    this.retryAfter = Duration.zero,
    this.hasCode = false,
    this.existing = false,
    this.testCode,
  });

  final EmailCodeSendStatus status;

  /// How long before another code may be asked for.
  final Duration retryAfter;

  /// With [EmailCodeSendStatus.wait]: a code sent earlier still works.
  final bool hasCode;

  /// With [EmailCodeSendStatus.sent]: nothing new was sent, an earlier code still works.
  final bool existing;

  /// The code itself, which only a local emulator answers with.
  final String? testCode;

  /// The answer in [map], or null when it is not one. [withTestCode] keeps the code a test server
  /// sends; leave it false outside emulator builds.
  static EmailCodeSend? fromMap(Map<String, dynamic> map, {bool withTestCode = false}) {
    final status = EmailCodeSendStatus.values.asNameMap()[map['status']];
    if (status == null) return null;
    final wait = readInt(map['retryAfter']);
    final code = map['testCode'];
    return EmailCodeSend(
      status,
      retryAfter: Duration(seconds: wait < 0 ? 0 : wait),
      hasCode: map['hasCode'] == true,
      existing: map['existing'] == true,
      testCode: withTestCode && code is String && code.isNotEmpty ? code : null,
    );
  }
}

/// What came of a typed code.
enum EmailCodeCheckStatus {
  /// The address is now verified.
  verified,

  /// Not the code.
  wrong,

  /// No code that could be right: it has ended, or was never sent.
  expired,

  /// Too many wrong tries: this code no longer works.
  tooMany,
}

/// The answer to a typed code (the `confirmEmailCode` function).
class EmailCodeCheck {
  const EmailCodeCheck(this.status, {this.triesLeft = 0});

  final EmailCodeCheckStatus status;

  /// With [EmailCodeCheckStatus.wrong]: how many more tries this code allows.
  final int triesLeft;

  static EmailCodeCheck? fromMap(Map<String, dynamic> map) {
    final status = EmailCodeCheckStatus.values.asNameMap()[map['status']];
    return status == null ? null : EmailCodeCheck(status, triesLeft: readInt(map['triesLeft']));
  }
}
