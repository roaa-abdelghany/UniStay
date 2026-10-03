import 'package:flutter/material.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'routes/student_router.dart';

class StudentApp extends StatelessWidget {
  const StudentApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'UniStay',
        theme: AppTheme.light,
        routerConfig: studentRouter,
      );
}
