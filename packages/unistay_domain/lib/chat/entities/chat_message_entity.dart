import 'package:equatable/equatable.dart';

final class ChatMessageEntity extends Equatable {
  const ChatMessageEntity({required this.id, required this.text});

  final String id;
  final String text;

  @override
  List<Object?> get props => [id, text];
}
