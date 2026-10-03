import 'package:equatable/equatable.dart';

final class AiPriceAnalysisEntity extends Equatable {
  const AiPriceAnalysisEntity(
      {required this.propertyId, required this.summary});

  final String propertyId;
  final String summary;

  @override
  List<Object?> get props => [propertyId, summary];
}
