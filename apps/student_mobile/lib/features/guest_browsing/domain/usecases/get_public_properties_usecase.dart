import 'package:unistay_core/unistay_core.dart';

final class GetPublicPropertiesUsecase implements UseCase<void, NoParams> {
  const GetPublicPropertiesUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'GetPublicPropertiesUsecase must be connected to a repository.');
}
