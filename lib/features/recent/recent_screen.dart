import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kreader/features/library/library_provider.dart';
import 'package:kreader/models/book.dart';
import 'package:kreader/models/recent_entry.dart';

final recentProvider = FutureProvider<List<RecentEntry>>((ref) {
  return ref.watch(storageServiceProvider).getRecent();
});

class RecentScreen extends ConsumerWidget {
  const RecentScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('최근')),
      body: recent.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('오류: $e')),
        data: (list) => list.isEmpty
            ? const Center(
                child: Text('최근 읽은 파일이 없습니다',
                    style: TextStyle(color: Colors.grey)))
            : ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, index) =>
                    _RecentItem(entry: list[index]),
              ),
      ),
    );
  }
}

class _RecentItem extends ConsumerWidget {
  const _RecentItem({required this.entry});

  final RecentEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<Book?>(
      future: ref
          .read(storageServiceProvider)
          .getBooks()
          .then((list) => list.where((b) => b.id == entry.bookId).firstOrNull),
      builder: (context, snapshot) {
        final book = snapshot.data;
        final title = entry.entryPath != null
            ? '${book?.title ?? ''} / ${entry.entryPath!.split('/').last}'
            : book?.title ?? '';
        final progress =
            (entry.lastPosition.progressPercent * 100).toStringAsFixed(0);

        return ListTile(
          leading: Icon(
            book?.fileType == FileType.epub ? Icons.menu_book : Icons.article,
            color: Colors.indigo,
          ),
          title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: LinearProgressIndicator(
            value: entry.lastPosition.progressPercent,
            backgroundColor: Colors.grey.shade200,
          ),
          trailing: Text('$progress%',
              style: const TextStyle(fontSize: 12, color: Colors.grey)),
          onTap: () => _resume(context),
        );
      },
    );
  }

  void _resume(BuildContext context) {
    if (entry.entryPath != null) {
      context.push('/reader/${entry.bookId}?entryPath=${entry.entryPath}');
    } else {
      context.push('/reader/${entry.bookId}');
    }
  }
}
