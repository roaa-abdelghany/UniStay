import 'package:flutter/material.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'routes/admin_router.dart';

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'UniStay',
        theme: AppTheme.light,
        routerConfig: adminRouter,
      );
}
