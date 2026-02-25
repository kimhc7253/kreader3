import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kreader/app/router.dart';

void main() {
  runApp(
    const ProviderScope(
      child: KreaderApp(),
    ),
  );
}

class KreaderApp extends StatelessWidget {
  const KreaderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'kreader',
      routerConfig: router,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
    );
  }
}
