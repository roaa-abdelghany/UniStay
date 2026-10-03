import 'package:unistay_core/unistay_core.dart';

final class RequestAdditionalDocumentUsecase
    implements UseCase<void, NoParams> {
  const RequestAdditionalDocumentUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'RequestAdditionalDocumentUsecase must be connected to a repository.');
}
