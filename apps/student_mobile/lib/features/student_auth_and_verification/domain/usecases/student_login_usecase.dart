import 'package:unistay_core/unistay_core.dart';

final class StudentLoginUsecase implements UseCase<void, NoParams> {
  const StudentLoginUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'StudentLoginUsecase must be connected to a repository.');
}
