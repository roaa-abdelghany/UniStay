import 'package:equatable/equatable.dart';

final class ConversationEntity extends Equatable {
  const ConversationEntity({required this.id, required this.participantId});

  final String id;
  final String participantId;

  @override
  List<Object?> get props => [id, participantId];
}
