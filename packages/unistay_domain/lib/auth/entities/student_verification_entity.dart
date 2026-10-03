import 'package:equatable/equatable.dart';

final class StudentVerificationEntity extends Equatable {
  const StudentVerificationEntity({required this.id, required this.status});

  final String id;
  final String status;

  @override
  List<Object?> get props => [id, status];
}
