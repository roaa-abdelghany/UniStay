import 'package:unistay_core/unistay_core.dart';

final class ScheduleVisitUsecase implements UseCase<void, NoParams> {
  const ScheduleVisitUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'ScheduleVisitUsecase must be connected to a repository.');
}
