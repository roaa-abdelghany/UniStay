import 'package:unistay_core/unistay_core.dart';

final class AddPropertyUsecase implements UseCase<void, NoParams> {
  const AddPropertyUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'AddPropertyUsecase must be connected to a repository.');
}
