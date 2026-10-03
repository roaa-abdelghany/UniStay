import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

final GoRouter studentRouter = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const Scaffold(
        body: Center(child: Text('UniStay')),
      ),
    ),
  ],
);
