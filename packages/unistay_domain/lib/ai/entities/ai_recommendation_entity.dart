import 'package:equatable/equatable.dart';

final class AiRecommendationEntity extends Equatable {
  const AiRecommendationEntity(
      {required this.propertyId, required this.reason});

  final String propertyId;
  final String reason;

  @override
  List<Object?> get props => [propertyId, reason];
}
