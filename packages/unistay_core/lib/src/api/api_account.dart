import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';

/// Who the app says is signed in.
typedef ApiProfile = ({String uid, String name, String role, String phone, String? avatarUrl});

/// Keeps the API's record of the signed-in person: someone who signed up with Firebase has none until the app says who
/// they are, and every area would refuse them. Sent once per account and app start, and again after [changed].
class ApiAccount {
  ApiAccount(this._api, this._profile) {
    _api.beforeRequest = ensure;
  }

  final ApiClient _api;

  /// The signed-in person's profile, or null when nobody is signed in or it cannot be read yet.
  final Future<ApiProfile?> Function() _profile;

  String? _sent;
  Future<void>? _running;

  /// Call when the profile was edited.
  void changed() => _sent = null;

  Future<void> ensure() => _running ??= _send().whenComplete(() => _running = null);

  /// Creates or updates the API account as part of Firebase sign-up without reading a Firestore profile.
  Future<void> syncProfile(UserProfile profile) async {
    try {
      await _api.put('/v1/me', {
        'name': profile.name,
        'role': profile.role.value,
        'phone': profile.phone,
        if (profile.avatarUrl != null) 'avatarUrl': profile.avatarUrl,
      });
      _sent = '${profile.id}|${profile.name}|${profile.phone}|${profile.avatarUrl}';
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  Future<void> _send() async {
    try {
      final p = await _profile();
      if (p == null) return;
      final key = '${p.uid}|${p.name}|${p.phone}|${p.avatarUrl}';
      if (key == _sent) return;
      await _api.put('/v1/me', {'name': p.name, 'role': p.role, 'phone': p.phone, if (p.avatarUrl != null) 'avatarUrl': p.avatarUrl});
      _sent = key;
    } on Object {
      // The request that follows reports what is wrong; the next one tries again.
    }
  }

  /// To be called BEFORE the Firebase account is deleted (while there is still a sign-in token). The returned function
  /// removes the data from the API and is run AFTER the deletion succeeded.
  Future<Future<void> Function()> prepareErase() async {
    final token = await _api.token();
    final last = ApiClient(baseUrl: _api.baseUrl, token: () async => token, client: _api.client, timeout: _api.timeout);
    return () async {
      for (var attempt = 1; attempt <= 3; attempt++) {
        try {
          await last.delete('/v1/me');
          _sent = null;
          return;
        } on ApiException catch (e) {
          if (!e.isNetwork && e.status < 500) return;
          if (attempt < 3) await Future<void>.delayed(Duration(seconds: attempt));
        }
      }
    };
  }
}
