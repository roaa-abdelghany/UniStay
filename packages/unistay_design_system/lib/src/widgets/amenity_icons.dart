import 'package:flutter/material.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../tokens/colors.dart';

abstract final class AmenityIcons {
  static const Map<String, IconData> _icons = {
    'Wi-Fi': Icons.wifi_rounded,
    'Air Conditioning': Icons.air_rounded,
    'Washing Machine': Icons.local_laundry_service_outlined,
    'Private Bathroom': Icons.bathtub_outlined,
    'Constant Electricity': Icons.bolt_rounded,
    'Security': Icons.verified_user_outlined,
    'Parking': Icons.directions_car_outlined,
    'Furnished': Icons.chair_outlined,
  };

  static IconData of(String amenityId) => _icons[amenityId] ?? Icons.check_circle_outline;

  static IconData service(NearbyServiceType t) => switch (t) {
        NearbyServiceType.transport => Icons.directions_bus_outlined,
        NearbyServiceType.supermarket => Icons.shopping_bag_outlined,
        NearbyServiceType.pharmacy => Icons.medication_outlined,
      };

  static Color serviceColor(NearbyServiceType t) => switch (t) {
        NearbyServiceType.transport => AppColors.amber500,
        NearbyServiceType.supermarket => AppColors.emerald600,
        NearbyServiceType.pharmacy => AppColors.rose500,
      };
}
