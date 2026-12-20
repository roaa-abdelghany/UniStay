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
    'Elevator': Icons.elevator_outlined,
    'Balcony': Icons.balcony_outlined,
    'Kitchen': Icons.kitchen_outlined,
    'Fridge': Icons.kitchen_outlined,
    'Water Heater': Icons.water_drop_outlined,
    'Heating': Icons.local_fire_department_outlined,
    'TV': Icons.tv_rounded,
    'Cleaning': Icons.cleaning_services_outlined,
    'Study Room': Icons.menu_book_outlined,
    'CCTV': Icons.videocam_outlined,
  };

  static IconData of(String amenityId) => _icons[amenityId] ?? Icons.check_circle_outline;

  static IconData service(NearbyServiceType t) => switch (t) {
        NearbyServiceType.transport => Icons.directions_bus_outlined,
        NearbyServiceType.supermarket => Icons.shopping_bag_outlined,
        NearbyServiceType.pharmacy => Icons.medication_outlined,
        NearbyServiceType.hospital => Icons.local_hospital_outlined,
        NearbyServiceType.restaurant => Icons.restaurant_outlined,
        NearbyServiceType.cafe => Icons.local_cafe_outlined,
        NearbyServiceType.bank => Icons.account_balance_outlined,
        NearbyServiceType.mosque => Icons.mosque_outlined,
        NearbyServiceType.gym => Icons.fitness_center_outlined,
        NearbyServiceType.laundry => Icons.local_laundry_service_outlined,
        NearbyServiceType.other => Icons.place_outlined,
      };

  static Color serviceColor(NearbyServiceType t) => switch (t) {
        NearbyServiceType.transport => AppColors.amber500,
        NearbyServiceType.supermarket => AppColors.emerald600,
        NearbyServiceType.pharmacy => AppColors.rose500,
        NearbyServiceType.hospital => AppColors.rose500,
        NearbyServiceType.restaurant => AppColors.amber500,
        NearbyServiceType.cafe => AppColors.amber500,
        NearbyServiceType.bank => AppColors.emerald600,
        NearbyServiceType.mosque => AppColors.emerald600,
        NearbyServiceType.gym => AppColors.primary,
        NearbyServiceType.laundry => AppColors.primary,
        NearbyServiceType.other => AppColors.primary,
      };
}
