import '../entities/ai_recommendation_entity.dart';

abstract interface class AiRepository {
  Future<List<AiRecommendationEntity>> getRecommendations(String userId);
}
