import 'package:equatable/equatable.dart';

final class VisitRequestEntity extends Equatable {
  const VisitRequestEntity({required this.id, required this.status});

  final String id;
  final String status;

  @override
  List<Object?> get props => [id, status];
}
