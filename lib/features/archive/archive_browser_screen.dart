import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kreader/features/library/library_provider.dart';
import 'package:kreader/services/zip_name_decoder.dart';

typedef _Entry = ({String rawName, String displayName});

final _archiveEntriesProvider =
    FutureProvider.family<List<_Entry>, String>((ref, bookId) async {
  final storage = ref.watch(storageServiceProvider);
  final book = await storage.getBookById(bookId);
  if (book == null) throw Exception('책을 찾을 수 없습니다.');

  final bytes = await File(book.filePath).readAsBytes();
  final archive = ZipDecoder().decodeBytes(bytes);

  final files = archive.files
      .where((f) => !f.name.endsWith('/'))
      .where((f) =>
          f.name.endsWith('.txt') ||
          f.name.endsWith('.epub') ||
          f.name.endsWith('.html') ||
          f.name.endsWith('.htm'))
      .toList();

  if (files.isEmpty) return [];

  final decoded = await Future.wait(
    files.map((f) => decodeZipEntryName(f.name)),
  );

  final entries = List.generate(
    files.length,
    (i) => (rawName: files[i].name, displayName: decoded[i]),
  )..sort((a, b) => a.displayName.compareTo(b.displayName));

  return entries;
});

class ArchiveBrowserScreen extends ConsumerWidget {
  const ArchiveBrowserScreen({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(_archiveEntriesProvider(bookId));

    return Scaffold(
      appBar: AppBar(title: const Text('압축 파일 내용')),
      body: entries.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('오류: $e')),
        data: (list) => list.isEmpty
            ? const Center(
                child: Text('읽을 수 있는 파일이 없습니다',
                    style: TextStyle(color: Colors.grey)))
            : ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final entry = list[index];
                  final displayFileName = entry.displayName.split('/').last;
                  return ListTile(
                    leading: Icon(
                      entry.rawName.endsWith('.epub')
                          ? Icons.menu_book
                          : Icons.article,
                      color: Colors.indigo,
                    ),
                    title: Text(displayFileName,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(entry.displayName,
                        style: const TextStyle(fontSize: 11),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    onTap: () => context.push(
                        '/reader/$bookId?entryPath=${Uri.encodeComponent(entry.rawName)}'),
                  );
                },
              ),
      ),
    );
  }
}
