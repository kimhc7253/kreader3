import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kreader/features/library/library_provider.dart';
import 'package:kreader/models/book.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final books = ref.watch(libraryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('서재')),
      body: books.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('오류: $e')),
        data: (list) => list.isEmpty
            ? const Center(
                child: Text(
                  '책을 추가해보세요\n아래 + 버튼을 눌러 파일을 선택하세요',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              )
            : GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 0.7,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: list.length,
                itemBuilder: (context, index) =>
                    _BookCard(book: list[index]),
              ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addBook(context, ref),
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _addBook(BuildContext context, WidgetRef ref) async {
    final book = await ref.read(libraryProvider.notifier).pickAndAddBook();
    if (book == null || !context.mounted) return;
    if (book.fileType == FileType.zip) {
      context.push('/archive/${book.id}');
    } else {
      context.push('/reader/${book.id}');
    }
  }
}

class _BookCard extends ConsumerWidget {
  const _BookCard({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      onTap: () => _openBook(context, ref),
      onLongPress: () => _showDeleteDialog(context, ref),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                color: Colors.indigo.shade100,
                child: Center(
                  child: Icon(
                    _iconForType(book.fileType),
                    size: 48,
                    color: Colors.indigo,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    book.fileType.name.toUpperCase(),
                    style: TextStyle(
                        fontSize: 11, color: Colors.grey.shade600),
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
      // dialogContext를 사용해야 함 — 외부 context를 쓰면 GoRouter의
      // 중첩 Navigator가 dialog 대신 library 화면을 pop해버림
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

  IconData _iconForType(FileType type) {
    switch (type) {
      case FileType.epub:
        return Icons.menu_book;
      case FileType.zip:
        return Icons.folder_zip;
      case FileType.txt:
        return Icons.article;
    }
  }
}
