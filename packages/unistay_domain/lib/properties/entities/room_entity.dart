import 'package:equatable/equatable.dart';

final class RoomEntity extends Equatable {
  const RoomEntity({required this.id, required this.name});

  final String id;
  final String name;

  @override
  List<Object?> get props => [id, name];
}
