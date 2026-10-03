import 'package:unistay_core/unistay_core.dart';

final class ManageBedInventoryUsecase implements UseCase<void, NoParams> {
  const ManageBedInventoryUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'ManageBedInventoryUsecase must be connected to a repository.');
}
