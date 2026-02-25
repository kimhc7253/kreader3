import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kreader/app/router.dart';
import 'package:kreader/features/settings/settings_provider.dart';

void main() {
  runApp(
    const ProviderScope(
      child: KreaderApp(),
    ),
  );
}

class KreaderApp extends ConsumerWidget {
  const KreaderApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final appTheme = settings.valueOrNull?.theme ?? AppTheme.light;

    return MaterialApp.router(
      title: 'kreader',
      routerConfig: router,
      theme: _buildTheme(appTheme),
      darkTheme: _buildTheme(AppTheme.dark),
      themeMode:
          appTheme == AppTheme.dark ? ThemeMode.dark : ThemeMode.light,
    );
  }
}

ThemeData _buildTheme(AppTheme appTheme) {
  switch (appTheme) {
    case AppTheme.dark:
      return ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.indigo,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      );
    case AppTheme.sepia:
      return ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8B5E3C),
          brightness: Brightness.light,
        ).copyWith(
          surface: const Color(0xFFF5E6D3),
          onSurface: const Color(0xFF3D2B1F),
          surfaceContainerHighest: const Color(0xFFEDD9C0),
          primaryContainer: const Color(0xFFDEB99A),
        ),
        scaffoldBackgroundColor: const Color(0xFFF5E6D3),
        useMaterial3: true,
      );
    case AppTheme.light:
      return ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      );
  }
}
