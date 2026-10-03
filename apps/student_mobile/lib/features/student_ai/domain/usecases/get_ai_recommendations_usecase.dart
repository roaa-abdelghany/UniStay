import 'package:unistay_core/unistay_core.dart';

final class GetAiRecommendationsUsecase implements UseCase<void, NoParams> {
  const GetAiRecommendationsUsecase();

  @override
  Future<void> call(NoParams params) => throw UnimplementedError(
      'GetAiRecommendationsUsecase must be connected to a repository.');
}
