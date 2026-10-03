import 'package:equatable/equatable.dart';

final class LandlordVerificationEntity extends Equatable {
  const LandlordVerificationEntity({required this.id, required this.status});

  final String id;
  final String status;

  @override
  List<Object?> get props => [id, status];
}
