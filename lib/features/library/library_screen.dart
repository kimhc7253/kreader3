import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kreader/features/file_browser/file_browser_screen.dart';
import 'package:kreader/features/library/library_provider.dart';
import 'package:kreader/features/settings/settings_provider.dart';
import 'package:kreader/models/book.dart';

// ── 화면 테마 색상 ─────────────────────────────────────

class _LibColors {
  const _LibColors({
    required this.scaffoldBg,
    required this.appBarBg,
    required this.appBarBorder,
    required this.titleColor,
    required this.cardBg,
    required this.cardBorder,
    required this.typeTextColor,
  });
  final Color scaffoldBg;
  final Color appBarBg;
  final Color appBarBorder;
  final Color titleColor;
  final Color cardBg;
  final Color cardBorder;
  final Color typeTextColor;
}

_LibColors _libColors(AppTheme theme) {
  switch (theme) {
    case AppTheme.light:
      return const _LibColors(
        scaffoldBg: Color(0xFFF8F6F1),
        appBarBg: Color(0xFFFFFFFF),
        appBarBorder: Color(0xFFE5E2DC),
        titleColor: Color(0xFF111118),
        cardBg: Color(0xFFFFFFFF),
        cardBorder: Color(0xFFE5E2DC),
        typeTextColor: Color(0xFF6B6B80),
      );
    case AppTheme.dark:
      return const _LibColors(
        scaffoldBg: Color(0xFF111113),
        appBarBg: Color(0xFF2C2C2E),
        appBarBorder: Color(0xFF3A3A3C),
        titleColor: Color(0xFFF2F2F7),
        cardBg: Color(0xFF2C2C2E),
        cardBorder: Color(0xFF2C2C2E),
        typeTextColor: Color(0xFF8E8E93),
      );
    case AppTheme.sepia:
      return const _LibColors(
        scaffoldBg: Color(0xFFF5EDD6),
        appBarBg: Color(0xFFFBF5E6),
        appBarBorder: Color(0xFFD4C8A8),
        titleColor: Color(0xFF3D2B1A),
        cardBg: Color(0xFFFBF5E6),
        cardBorder: Color(0xFFD4C8A8),
        typeTextColor: Color(0xFF7A5C3E),
      );
  }
}

// 테마별 파일 타입 아이콘/배경색
({Color icon, Color bg}) _libTypeColors(FileType type, AppTheme theme) {
  switch (theme) {
    case AppTheme.light:
      switch (type) {
        case FileType.epub:
          return (icon: const Color(0xFF3730A3), bg: const Color(0xFFEEF0FF));
        case FileType.txt:
          return (icon: const Color(0xFF9A3412), bg: const Color(0xFFFFF0EC));
        case FileType.zip:
          return (icon: const Color(0xFF15803D), bg: const Color(0xFFF0FDF4));
      }
    case AppTheme.dark:
      switch (type) {
        case FileType.epub:
          return (icon: const Color(0xFFC7D2FE), bg: const Color(0xFF312E81));
        case FileType.txt:
          return (icon: const Color(0xFFFED7AA), bg: const Color(0xFF7C2D12));
        case FileType.zip:
          return (icon: const Color(0xFFBBF7D0), bg: const Color(0xFF14532D));
      }
    case AppTheme.sepia:
      switch (type) {
        case FileType.epub:
          return (icon: const Color(0xFF3730A3), bg: const Color(0xFFE8DCC8));
        case FileType.txt:
          return (icon: const Color(0xFF9A3412), bg: const Color(0xFFF0E0CC));
        case FileType.zip:
          return (icon: const Color(0xFF15803D), bg: const Color(0xFFDDE8D0));
      }
  }
}

IconData _iconForType(FileType type) {
  switch (type) {
    case FileType.epub:
      return Symbols.menu_book;
    case FileType.zip:
      return Symbols.folder_zip;
    case FileType.txt:
      return Symbols.article;
  }
}

// ── 화면 ─────────────────────────────────────────────

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final books = ref.watch(libraryProvider);
    final theme =
        ref.watch(settingsProvider).valueOrNull?.theme ?? AppTheme.light;
    final sc = _libColors(theme);

    return Scaffold(
      backgroundColor: sc.scaffoldBg,
      appBar: AppBar(
        backgroundColor: sc.appBarBg,
        foregroundColor: sc.titleColor,
        elevation: 0,
        title: Text(
          '서재',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: sc.titleColor,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: sc.appBarBorder),
        ),
      ),
      body: books.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('오류: $e')),
        data: (list) => list.isEmpty
            ? Center(
                child: Text(
                  '책을 추가해보세요\n아래 + 버튼을 눌러 파일을 선택하세요',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: sc.typeTextColor),
                ),
              )
            : GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 0.72,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: list.length,
                itemBuilder: (context, index) =>
                    _BookCard(book: list[index], sc: sc, appTheme: theme),
              ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addBook(context, ref),
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _addBook(BuildContext context, WidgetRef ref) async {
    final filePath = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const FileBrowserScreen()),
    );
    if (filePath == null || !context.mounted) return;
    final book =
        await ref.read(libraryProvider.notifier).addBookFromPath(filePath);
    if (!context.mounted) return;
    if (book.fileType == FileType.zip) {
      context.push('/archive/${book.id}');
    } else {
      context.push('/reader/${book.id}');
    }
  }
}

class _BookCard extends ConsumerWidget {
  const _BookCard({
    required this.book,
    required this.sc,
    required this.appTheme,
  });

  final Book book;
  final _LibColors sc;
  final AppTheme appTheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tc = _libTypeColors(book.fileType, appTheme);

    return GestureDetector(
      onTap: () => _openBook(context, ref),
      onLongPress: () => _showDeleteDialog(context, ref),
      child: Container(
        decoration: BoxDecoration(
          color: sc.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: sc.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                color: tc.bg,
                child: Center(
                  child: Icon(
                    _iconForType(book.fileType),
                    size: 40,
                    color: tc.icon,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: sc.titleColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    book.fileType.name.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      color: sc.typeTextColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openBook(BuildContext context, WidgetRef ref) {
    if (book.fileType == FileType.zip) {
      context.push('/archive/${book.id}');
    } else {
      context.push('/reader/${book.id}');
    }
  }

  Future<void> _showDeleteDialog(
      BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('서재에서 삭제'),
        content: Text('"${book.title}"을 서재에서 삭제할까요?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('취소')),
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('삭제')),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref.read(libraryProvider.notifier).deleteBook(book.id);
    }
  }
}
