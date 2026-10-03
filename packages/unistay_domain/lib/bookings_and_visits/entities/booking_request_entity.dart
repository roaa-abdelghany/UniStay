import 'package:equatable/equatable.dart';

final class BookingRequestEntity extends Equatable {
  const BookingRequestEntity({required this.id, required this.status});

  final String id;
  final String status;

  @override
  List<Object?> get props => [id, status];
}
