import 'package:unistay_core/unistay_core.dart';

final class LandlordRegisterUsecase implements UseCase<void, NoParams> {
  const LandlordRegisterUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'LandlordRegisterUsecase must be connected to a repository.');
}
