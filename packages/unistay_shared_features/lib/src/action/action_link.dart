import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

import 'action_link_page.dart';

/// The Firebase Auth email action modes that the action page handles.
abstract final class ActionMode {
  static const verifyEmail = 'verifyEmail';
  static const resetPassword = 'resetPassword';
  static const recoverEmail = 'recoverEmail';
  static const verifyAndChangeEmail = 'verifyAndChangeEmail';

  static const all = {verifyEmail, resetPassword, recoverEmail, verifyAndChangeEmail};
}

/// An email action link that Firebase sent: `mode`, `oobCode` and the optional `lang`.
class ActionLink {
  const ActionLink({required this.mode, required this.oobCode, this.lang});

  final String mode;
  final String oobCode;
  final String? lang;
}

/// Reads an action link from [uri]. The query is checked first, then the query inside the fragment (for hash
/// routing). Returns null unless the mode is a known action and the code is not empty.
ActionLink? parseActionLink(Uri uri) {
  for (final params in _queryMaps(uri)) {
    final mode = params['mode'];
    final code = params['oobCode'];
    if (mode != null && ActionMode.all.contains(mode) && code != null && code.isNotEmpty) {
      final lang = params['lang'];
      return ActionLink(mode: mode, oobCode: code, lang: lang == null || lang.isEmpty ? null : lang);
    }
  }
  return null;
}

Iterable<Map<String, String>> _queryMaps(Uri uri) sync* {
  try {
    yield uri.queryParameters;
    final fragment = uri.fragment;
    final at = fragment.indexOf('?');
    if (at >= 0) yield Uri.splitQueryString(fragment.substring(at + 1));
  } catch (_) {
    // A malformed URL is not an action link; the app then starts as usual.
  }
}

/// The locale for a link's `lang` (Arabic or English), or null to follow the device.
Locale? actionLinkLocale(String? lang) {
  final code = lang?.split(RegExp('[-_]')).first.toLowerCase();
  return switch (code) {
    'ar' => const Locale('ar'),
    'en' => const Locale('en'),
    _ => null,
  };
}

/// The page that replaces the app when a web start URL is an email action link, or null otherwise. Call it from
/// `main()` after Firebase is set up. Only the web build receives these links.
Future<Widget?> actionLinkStartApp(Uri startUrl, {ActionCodeGateway? gateway}) async {
  if (!kIsWeb) return null;
  final link = parseActionLink(startUrl);
  if (link == null) return null;
  return ActionLinkApp(link: link, gateway: gateway ?? FirebaseActionCodeGateway());
}

/// A minimal app with the normal themes and localization. It has no router, so no redirect logic runs.
class ActionLinkApp extends StatelessWidget {
  const ActionLinkApp({super.key, required this.link, required this.gateway});

  final ActionLink link;
  final ActionCodeGateway gateway;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'UniStay',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        locale: actionLinkLocale(link.lang),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: ActionLinkPage(link: link, gateway: gateway),
      );
}
