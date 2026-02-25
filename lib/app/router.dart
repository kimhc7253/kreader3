import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:kreader/features/archive/archive_browser_screen.dart';
import 'package:kreader/features/library/library_screen.dart';
import 'package:kreader/features/reader/reader_screen.dart';
import 'package:kreader/features/recent/recent_screen.dart';
import 'package:kreader/features/settings/settings_screen.dart';

final router = GoRouter(
  initialLocation: '/library',
  routes: [
    ShellRoute(
      builder: (context, state, child) => MainScaffold(child: child),
      routes: [
        GoRoute(
          path: '/library',
          builder: (context, state) => const LibraryScreen(),
        ),
        GoRoute(
          path: '/recent',
          builder: (context, state) => const RecentScreen(),
        ),
        GoRoute(
          path: '/settings',
          builder: (context, state) => const SettingsScreen(),
        ),
      ],
    ),
    GoRoute(
      path: '/reader/:bookId',
      builder: (context, state) => ReaderScreen(
        bookId: state.pathParameters['bookId']!,
        entryPath: state.uri.queryParameters['entryPath'],
      ),
    ),
    GoRoute(
      path: '/archive/:bookId',
      builder: (context, state) => ArchiveBrowserScreen(
        bookId: state.pathParameters['bookId']!,
      ),
    ),
  ],
);

class MainScaffold extends StatelessWidget {
  const MainScaffold({super.key, required this.child});

  final Widget child;

  int _locationToIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    if (location.startsWith('/recent')) return 1;
    if (location.startsWith('/settings')) return 2;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _locationToIndex(context),
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              context.go('/library');
            case 1:
              context.go('/recent');
            case 2:
              context.go('/settings');
          }
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.book), label: '서재'),
          NavigationDestination(icon: Icon(Icons.history), label: '최근'),
          NavigationDestination(icon: Icon(Icons.settings), label: '설정'),
        ],
      ),
    );
  }
}
