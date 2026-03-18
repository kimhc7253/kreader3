import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kreader/features/archive/archive_browser_screen.dart';
import 'package:kreader/features/file_browser/files_tab_screen.dart';
import 'package:kreader/features/library/library_provider.dart';
import 'package:kreader/features/library/library_screen.dart';
import 'package:kreader/features/reader/reader_screen.dart';
import 'package:kreader/features/recent/recent_screen.dart';
import 'package:kreader/features/settings/settings_screen.dart';

GoRouter buildRouter(String initialLocation) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    ShellRoute(
      builder: (context, state, child) => MainScaffold(child: child),
      routes: [
        GoRoute(
          path: '/files',
          builder: (context, state) => const FilesTabScreen(),
        ),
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

class MainScaffold extends ConsumerWidget {
  const MainScaffold({super.key, required this.child});

  final Widget child;

  int _locationToIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    if (location.startsWith('/recent')) return 1;
    if (location.startsWith('/library')) return 2;
    if (location.startsWith('/settings')) return 3;
    return 0; // /files
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _locationToIndex(context),
        onDestinationSelected: (index) {
          final paths = ['/files', '/recent', '/library', '/settings'];
          final path = paths[index];
          context.go(path);
          ref.read(storageServiceProvider).setSetting('last_location', path);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.folder_open), label: 'Files'),
          NavigationDestination(icon: Icon(Icons.history), label: '최근'),
          NavigationDestination(icon: Icon(Icons.book), label: '서재'),
          NavigationDestination(icon: Icon(Icons.settings), label: '설정'),
        ],
      ),
    );
  }
}
