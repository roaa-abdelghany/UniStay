import 'package:flutter/material.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'routes/landlord_router.dart';

class LandlordApp extends StatelessWidget {
  const LandlordApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'UniStay',
        theme: AppTheme.light,
        routerConfig: landlordRouter,
      );
}
