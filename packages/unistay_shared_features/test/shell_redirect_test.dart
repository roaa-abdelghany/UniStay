import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

const _student = UserProfile(id: 's1', name: 'Sara', email: 'sara@uni.test', role: UserRole.student);
const _landlord = UserProfile(id: 'l1', name: 'Karim', email: 'karim@homes.test', role: UserRole.landlord);

final _studentPaths = [
  RegExp(r'^/(home|search|search/map|saved|messages|profile)$'),
  RegExp(r'^/property/[^/]+(/reviews|/book)?$'),
];

const _unknown = SessionState.unknown();
const _signedOut = SessionState.unauthenticated();
const _signedIn = SessionState.authenticated(_student);

/// Runs the guard for [location] (path plus optional query), the way GoRouter gives it to the redirect.
String? _guard(SessionState s, String location, {UserRole? role = UserRole.student}) {
  final uri = Uri.parse(location);
  return SharedRoutes.redirectFor(s, uri, uri.path, '/home', role: role, returnPaths: _studentPaths);
}

void main() {
  group('signed-out and unknown visitors keep the location they asked for', () {
    test('a shared listing link goes to welcome with the listing carried', () {
      expect(_guard(_signedOut, '/property/abc'), '/welcome?from=%2Fproperty%2Fabc');
    });

    test('a link opened while the session is unknown goes to loading with the listing carried', () {
      expect(_guard(_unknown, '/property/abc'), '/loading?from=%2Fproperty%2Fabc');
    });

    test('the query of the requested location is carried too', () {
      expect(_guard(_signedOut, '/search/map?focus=abc'), '/welcome?from=%2Fsearch%2Fmap%3Ffocus%3Dabc');
    });

    test('the auth screens are reachable without a redirect, and keep the carried location', () {
      expect(_guard(_signedOut, '/login?from=%2Fproperty%2Fabc'), isNull);
      expect(_guard(_signedOut, '/signup'), isNull);
      expect(_guard(_signedOut, '/welcome?from=%2Fproperty%2Fabc'), isNull);
    });

    test('the terms are open to a signed-out visitor, and leave a signed-in user where they are', () {
      expect(_guard(_signedOut, '/legal'), isNull);
      expect(_guard(_signedIn, '/legal'), isNull);
      expect(_guard(_unknown, '/legal'), '/loading?from=%2Flegal');
    });

    test('loading keeps the carried location when the visitor is signed out', () {
      expect(_guard(_signedOut, '/loading?from=%2Fproperty%2Fabc'), '/welcome?from=%2Fproperty%2Fabc');
    });

    test('a plain start without a link goes to welcome with nothing carried', () {
      expect(_guard(_signedOut, '/home'), '/welcome?from=%2Fhome');
      expect(_guard(_signedOut, '/welcome'), isNull);
    });
  });

  group('signing in returns to the carried location', () {
    test('after sign-in from loading, the listing opens', () {
      expect(_guard(_signedIn, '/loading?from=%2Fproperty%2Fabc'), '/property/abc');
    });

    test('after sign-in from the auth screens, the listing opens', () {
      expect(_guard(_signedIn, '/login?from=%2Fproperty%2Fabc'), '/property/abc');
      expect(_guard(_signedIn, '/welcome?from=%2Fproperty%2Fabc'), '/property/abc');
    });

    test('the query of the carried location is kept', () {
      expect(_guard(_signedIn, '/loading?from=%2Fsearch%2Fmap%3Ffocus%3Dabc'), '/search/map?focus=abc');
    });

    test('without a carried location the user goes home', () {
      expect(_guard(_signedIn, '/loading'), '/home');
      expect(_guard(_signedIn, '/login'), '/home');
    });

    test('a signed-in user on an ordinary page is left where they are', () {
      expect(_guard(_signedIn, '/property/abc'), isNull);
      expect(_guard(_signedIn, '/messages'), isNull);
    });
  });

  group('only internal paths that the role serves are accepted', () {
    test('an absolute URL, a protocol-relative URL and a backslash path go home', () {
      for (final from in ['https://evil.test/x', '//evil.test/x', r'/\evil.test', 'javascript:alert(1)']) {
        final loc = '/loading?from=${Uri.encodeQueryComponent(from)}';
        expect(_guard(_signedIn, loc), '/home', reason: from);
      }
    });

    test('a path with a control character or space goes home', () {
      expect(_guard(_signedIn, '/loading?from=${Uri.encodeQueryComponent('/property/a b')}'), '/home');
      expect(_guard(_signedIn, '/loading?from=${Uri.encodeQueryComponent('/property/a\nb')}'), '/home');
    });

    test('a path that the student router does not serve goes home', () {
      expect(_guard(_signedIn, '/loading?from=%2Fdashboard'), '/home');
      expect(_guard(_signedIn, '/loading?from=%2Fproperties%2Fnew'), '/home');
      expect(_guard(_signedIn, '/loading?from=%2Fproperty%2Fabc%2Fedit'), '/home');
    });

    test('a path that the role serves is accepted for that role only', () {
      expect(_guard(_signedIn, '/loading?from=%2Fproperty%2Fabc%2Freviews'), '/property/abc/reviews');
    });

    test('a landlord who opens a student-only link is sent to the landlord home, not the listing', () {
      final uri = Uri.parse('/loading?from=%2Fproperty%2Fabc');
      final target = SharedRoutes.redirectFor(
        const SessionState.authenticated(_landlord),
        uri,
        uri.path,
        '/dashboard',
        role: UserRole.landlord,
        returnPaths: [RegExp(r'^/dashboard$')],
      );
      expect(target, '/dashboard');
    });
  });

  group('role and carry helpers', () {
    test('an account of another role is held on loading', () {
      expect(_guard(const SessionState.authenticated(_landlord), '/home'), '/loading');
      expect(_guard(const SessionState.authenticated(_landlord), '/loading'), isNull);
    });

    test('carryReturn keeps the carried location on an auth path and adds nothing otherwise', () {
      final withFrom = Uri.parse('/welcome?from=%2Fproperty%2Fabc');
      expect(SharedRoutes.carryReturn(SharedRoutes.login, withFrom), '/login?from=%2Fproperty%2Fabc');
      expect(SharedRoutes.carryReturn(SharedRoutes.login, Uri.parse('/welcome')), '/login');
    });
  });
}
