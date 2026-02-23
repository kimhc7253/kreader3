import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';

// TODO: import screens as they are implemented

final router = GoRouter(
  initialLocation: '/library',
  routes: [
    // TODO: Add routes
    GoRoute(
      path: '/library',
      builder: (context, state) => const Scaffold(
        body: Center(child: Text('Library - WIP')),
      ),
    ),
    GoRoute(
      path: '/recent',
      builder: (context, state) => const Scaffold(
        body: Center(child: Text('Recent - WIP')),
      ),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const Scaffold(
        body: Center(child: Text('Settings - WIP')),
      ),
    ),
  ],
);
