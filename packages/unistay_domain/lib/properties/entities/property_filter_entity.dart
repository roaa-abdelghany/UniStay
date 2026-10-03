import 'package:equatable/equatable.dart';

final class PropertyFilterEntity extends Equatable {
  const PropertyFilterEntity({this.query});

  final String? query;

  @override
  List<Object?> get props => [query];
}
