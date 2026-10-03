import 'package:equatable/equatable.dart';

final class BedEntity extends Equatable {
  const BedEntity({required this.id, required this.label});

  final String id;
  final String label;

  @override
  List<Object?> get props => [id, label];
}
