import 'package:unistay_core/unistay_core.dart';

final class RequestBookingUsecase implements UseCase<void, NoParams> {
  const RequestBookingUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'RequestBookingUsecase must be connected to a repository.');
}
