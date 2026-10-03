import 'package:unistay_core/unistay_core.dart';

final class ReviewStudentVerificationUsecase
    implements UseCase<void, NoParams> {
  const ReviewStudentVerificationUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'ReviewStudentVerificationUsecase must be connected to a repository.');
}
