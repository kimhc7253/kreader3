import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kreader/app/router.dart';
import 'package:kreader/app/startup_provider.dart';
import 'package:kreader/features/settings/settings_provider.dart';

void main() {
  runApp(
    const ProviderScope(
      child: KreaderApp(),
    ),
  );
}

class KreaderApp extends ConsumerStatefulWidget {
  const KreaderApp({super.key});

  @override
  ConsumerState<KreaderApp> createState() => _KreaderAppState();
}

class _KreaderAppState extends ConsumerState<KreaderApp> {
  GoRouter? _router;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final startup = ref.watch(startupLocationProvider);

    return startup.when(
      loading: () => const MaterialApp(
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      error: (_, _) => _buildApp('/library', settings),
      data: (location) => _buildApp(location, settings),
    );
  }

  Widget _buildApp(String initialLocation, AsyncValue<AppSettings> settings) {
    if (_router == null) {
      // 리더 경로는 /library 위에 push해야 뒤로 가기가 동작한다.
      final isReader = initialLocation.startsWith('/reader/');
      final tabLocation = isReader ? '/library' : initialLocation;
      _router = buildRouter(tabLocation);
      if (isReader) {
        final readerPath = initialLocation;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _router!.push(readerPath);
        });
      }
    }
    final appTheme = settings.valueOrNull?.theme ?? AppTheme.light;
    return MaterialApp.router(
      title: 'kreader',
      routerConfig: _router!,
      theme: _buildTheme(appTheme),
      darkTheme: _buildTheme(AppTheme.dark),
      themeMode: appTheme == AppTheme.dark ? ThemeMode.dark : ThemeMode.light,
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
