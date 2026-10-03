import '../entities/property_entity.dart';

abstract interface class PropertyRepository {
  Future<List<PropertyEntity>> getPublicProperties();
  Future<PropertyEntity?> getProperty(String id);
}
