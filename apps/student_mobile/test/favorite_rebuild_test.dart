// A listing's heart watches only its own answer, not the whole profile.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

class _Users extends FakeUserRepository {
  _Users() : super(profile: studentProfile);

  @override
  Future<void> saveProfile(UserProfile profile) async {}
}

void main() {
  testWidgets('a heart is rebuilt only when its own listing is saved or unsaved', (tester) async {
    final auth = FakeAuthRepository();
    final session = SessionCubit(auth: auth, users: _Users());
    addTearDown(session.close);
    auth.emitUid(studentProfile.id);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    var builds = 0;
    var saved = false;
    await tester.pumpWidget(
      BlocProvider<SessionCubit>.value(
        value: session,
        child: Builder(builder: (context) {
          builds++;
          saved = isFavorite(context, 'l1');
          return const SizedBox();
        }),
      ),
    );
    final profile = session.state.profile!;
    final first = builds;
    expect(saved, isFalse);

    // Opening a listing writes the recently viewed list: this heart has nothing to show for it.
    await session.updateProfile(profile.copyWith(recentlyViewed: ['l9']));
    await tester.pump();
    expect(builds, first, reason: 'an unrelated profile change must not rebuild the heart');

    // Saving another listing is not this heart's business either.
    await session.updateProfile(profile.copyWith(favorites: ['l2']));
    await tester.pump();
    expect(builds, first);
    expect(saved, isFalse);

    // Saving this one is.
    await session.updateProfile(profile.copyWith(favorites: ['l2', 'l1']));
    await tester.pump();
    expect(builds, first + 1);
    expect(saved, isTrue);

    // And so is taking it away again.
    await session.updateProfile(profile.copyWith(favorites: ['l2']));
    await tester.pump();
    expect(builds, first + 2);
    expect(saved, isFalse);
  });
}
