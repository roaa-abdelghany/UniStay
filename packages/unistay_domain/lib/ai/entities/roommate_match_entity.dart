import 'package:equatable/equatable.dart';

final class RoommateMatchEntity extends Equatable {
  const RoommateMatchEntity({required this.userId, required this.score});

  final String userId;
  final double score;

  @override
  List<Object?> get props => [userId, score];
}
