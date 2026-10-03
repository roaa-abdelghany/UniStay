import 'package:unistay_core/unistay_core.dart';

final class SubmitStudentVerificationUsecase
    implements UseCase<void, NoParams> {
  const SubmitStudentVerificationUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'SubmitStudentVerificationUsecase must be connected to a repository.');
}
