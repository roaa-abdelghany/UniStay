import 'package:equatable/equatable.dart';

final class PropertyEntity extends Equatable {
  const PropertyEntity(
      {required this.id, required this.title, required this.address});

  final String id;
  final String title;
  final String address;

  @override
  List<Object?> get props => [id, title, address];
}
