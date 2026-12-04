import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Paths used by both apps. App-specific paths live in each app's router.
abstract final class SharedRoutes {
  static const loading = '/loading';
  static const welcome = '/welcome';
  static const login = '/login';
  static const signup = '/signup';
  static const messages = '/messages';
  static const chat = '/chat';
  static const profile = '/profile';
  static const editProfile = '/edit-profile';
  static const blockedPeople = '/blocked-people';
  static const verification = '/verification';

  /// The six-digit email verification code (see [EmailCodeScreen]): shown after sign up, and opened
  /// from the "verify your email" banner.
  static const verifyEmail = '/verify-email';
  static const notifications = '/notifications';
  static const help = '/help';
  static const legal = '/legal';

  /// Screens for signed-out visitors only: a signed-in user is sent on from them.
  static const _authScreens = {welcome, login, signup};

  /// Screens a signed-out visitor may open. The sign-up form links to the terms.
  static const _public = {..._authScreens, legal};

  /// The query parameter that carries the location a signed-out visitor asked for through the auth screens.
  static const returnParam = 'from';

  /// Whether an app started at [route] (a web address after the `#`, or the platform's start route) was
  /// asked for a particular page: a shared listing, or a tapped notification. Such a start goes straight
  /// there, without the launch animation.
  static bool isLinkStart(String route) {
    final path = Uri.tryParse(route)?.path ?? '';
    return path.startsWith('/property/') || path == PushTarget.path;
  }

  /// Auth guard: send signed-out users to the welcome screen and signed-in
  /// users away from the auth screens to [homePath].
  ///
  /// [role] is the role this router's screens are for. In the combined app,
  /// an account of another role is held on the loading screen while the app
  /// switches to that role's router.
  ///
  /// [returnPaths] are the paths this router serves for the role. A link the
  /// visitor opened (for example a shared listing) is carried through loading
  /// and sign-in, and the user returns to it once signed in when it is one of them.
  static String? redirect(
    SessionState s,
    GoRouterState state,
    String homePath, {
    UserRole? role,
    Iterable<RegExp> returnPaths = const [],
  }) =>
      redirectFor(s, state.uri, state.matchedLocation, homePath, role: role, returnPaths: returnPaths);

  /// The redirect decision for a location: [loc] is the matched path, [uri] the full location.
  static String? redirectFor(
    SessionState s,
    Uri uri,
    String loc,
    String homePath, {
    UserRole? role,
    Iterable<RegExp> returnPaths = const [],
  }) {
    final pending = _pending(uri, loc);
    switch (s.status) {
      case SessionStatus.unknown:
        return loc == loading ? null : _at(loading, pending);
      case SessionStatus.unauthenticated:
        return _public.contains(loc) ? null : _at(welcome, pending);
      case SessionStatus.authenticated:
        if (role != null && s.profile?.role != role) return loc == loading ? null : loading;
        if (!(_authScreens.contains(loc) || loc == loading)) return null;
        // A new account goes through the email step first, keeping where it was going.
        if (s.emailStep) return _at(verifyEmail, pending);
        return _returnTarget(pending, returnPaths) ?? homePath;
    }
  }

  /// The location a router at [uri] is on its way to: the one the loading and auth screens carry, and
  /// otherwise [uri] itself, which may be a link that has not been redirected yet.
  static String? pendingLocation(Uri uri) => _pending(uri, uri.path);

  static String? _pending(Uri uri, String loc) =>
      (loc == loading || _authScreens.contains(loc)) ? uri.queryParameters[returnParam] : _pathAndQuery(uri);

  /// The auth-screen location for [path] that keeps the visitor's [from] location, when there is one.
  static String carryReturn(String path, Uri current) {
    final from = current.queryParameters[returnParam];
    return from == null ? path : Uri(path: path, queryParameters: {returnParam: from}).toString();
  }

  static String? _pathAndQuery(Uri uri) => uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;

  static String _at(String path, String? from) =>
      from == null ? path : Uri(path: path, queryParameters: {returnParam: from}).toString();

  /// [from] when it is an internal path (one leading "/") that [servedPaths] allows, otherwise null.
  static String? _returnTarget(String? from, Iterable<RegExp> servedPaths) {
    if (from == null || !from.startsWith('/') || from.startsWith('//') || from.contains(r'\')) return null;
    if (RegExp(r'[\x00-\x20]').hasMatch(from)) return null;
    final uri = Uri.tryParse(from);
    if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
    return servedPaths.any((p) => p.hasMatch(uri.path)) ? from : null;
  }
}

/// Arguments for opening a chat thread that may not have messages yet.
class ChatArgs {
  const ChatArgs({
    required this.threadId,
    required this.propertyId,
    required this.propertyTitle,
    required this.peerId,
    required this.peerName,
    this.listingRemoved = false,
  });

  final String threadId;
  final String propertyId;
  final String propertyTitle;
  final String peerId;
  final String peerName;

  /// The listing is known to be gone: nothing more can be sent about it.
  final bool listingRemoved;
}

/// Makes GoRouter re-run redirects when the session changes.
class StreamListenable extends ChangeNotifier {
  StreamListenable(Stream<dynamic> stream) {
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }
  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
