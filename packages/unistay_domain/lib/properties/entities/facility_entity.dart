import 'package:equatable/equatable.dart';

final class FacilityEntity extends Equatable {
  const FacilityEntity({required this.id, required this.name});

  final String id;
  final String name;

  @override
  List<Object?> get props => [id, name];
}
