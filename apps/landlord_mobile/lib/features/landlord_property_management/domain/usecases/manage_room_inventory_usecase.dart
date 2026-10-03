import 'package:unistay_core/unistay_core.dart';

final class ManageRoomInventoryUsecase implements UseCase<void, NoParams> {
  const ManageRoomInventoryUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'ManageRoomInventoryUsecase must be connected to a repository.');
}
