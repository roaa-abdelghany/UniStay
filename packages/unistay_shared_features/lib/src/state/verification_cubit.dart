import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

class VerificationState {
  const VerificationState({this.enforced = false, this.loading = true, this.failed = false, this.record});

  /// An administrator requires approval to publish, book, message and review.
  final bool enforced;

  /// The account's record has not been read yet.
  final bool loading;

  /// The record could not be read.
  final bool failed;

  /// Null while the account has none.
  final Verification? record;

  /// As stored, which decides whether documents may be sent (the rules).
  VerificationStatus get status => record?.status ?? VerificationStatus.none;

  /// What holds now: an approval past its end counts as expired before the daily job marks it.
  VerificationStatus get currentStatus =>
      record?.statusAt(DateTime.now().millisecondsSinceEpoch) ?? VerificationStatus.none;

  /// Approval is required and this account is known not to have it.
  bool get blocked => enforced && !loading && !failed && currentStatus != VerificationStatus.approved;
}

/// The signed-in account's verification record and the enforcement switch, followed live.
class VerificationCubit extends Cubit<VerificationState> {
  VerificationCubit({required SessionCubit session, required VerificationRepository? verifications})
      : _repository = verifications,
        super(const VerificationState()) {
    _sessionSub = session.stream.listen(_onSession);
    _onSession(session.state);
  }

  final VerificationRepository? _repository;
  StreamSubscription<SessionState>? _sessionSub;
  StreamSubscription<bool>? _enforcedSub;
  StreamSubscription<Verification?>? _recordSub;
  String? _uid;

  void _onSession(SessionState s) {
    final uid = s.profile?.id;
    if (uid == _uid) return;
    _uid = uid;
    _enforcedSub?.cancel();
    _recordSub?.cancel();
    final repository = _repository;
    if (uid == null || repository == null) {
      emit(const VerificationState(loading: false));
      return;
    }
    emit(const VerificationState());
    _follow(repository, uid);
  }

  /// Reads the record and the switch again, after a read failed.
  void retry() {
    final uid = _uid;
    final repository = _repository;
    if (uid == null || repository == null) return;
    _enforcedSub?.cancel();
    _recordSub?.cancel();
    emit(VerificationState(enforced: state.enforced, record: state.record));
    _follow(repository, uid);
  }

  void _follow(VerificationRepository repository, String uid) {
    _enforcedSub = repository.watchEnforced().listen(
          (enforced) => emit(
              VerificationState(enforced: enforced, loading: state.loading, failed: state.failed, record: state.record)),
          // Unknown: nothing is announced, and the rules still decide each write.
          onError: (Object _) => emit(
              VerificationState(loading: state.loading, failed: state.failed, record: state.record)),
        );
    _recordSub = repository.watch(uid).listen(
          (record) => emit(VerificationState(enforced: state.enforced, loading: false, record: record)),
          onError: (Object _) =>
              emit(VerificationState(enforced: state.enforced, loading: false, failed: true, record: state.record)),
        );
  }

  @override
  Future<void> close() {
    _sessionSub?.cancel();
    _enforcedSub?.cancel();
    _recordSub?.cancel();
    return super.close();
  }
}
