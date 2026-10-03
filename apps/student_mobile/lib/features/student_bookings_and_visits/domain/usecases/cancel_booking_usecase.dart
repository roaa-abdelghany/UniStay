import 'package:unistay_core/unistay_core.dart';

final class CancelBookingUsecase implements UseCase<void, NoParams> {
  const CancelBookingUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'CancelBookingUsecase must be connected to a repository.');
}
