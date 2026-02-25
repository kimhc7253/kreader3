import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_charset_detector/flutter_charset_detector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kreader/features/library/library_provider.dart';

typedef _Entry = ({String rawName, String displayName});

final _archiveEntriesProvider =
    FutureProvider.family<List<_Entry>, String>((ref, bookId) async {
  final storage = ref.watch(storageServiceProvider);
  final books = await storage.getBooks();
  final book = books.firstWhere((b) => b.id == bookId);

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

  // archive pkg decodes non-UTF-8 names via String.fromCharCodes(bytes) → Latin-1.
  // Korean CP949 names: all codeUnits ≤ 0xFF but some > 0x7F.
  // UTF-8 decoded Korean names: codeUnits > 0xFF → not affected.
  final wronglyDecoded = files
      .where((f) =>
          f.name.codeUnits.every((c) => c <= 0xFF) &&
          f.name.codeUnits.any((c) => c > 0x7F))
      .toList();

  final decodedNames = <String, String>{};
  if (wronglyDecoded.isNotEmpty) {
    // Recover original bytes (Latin-1 codeUnits == original bytes).
    // Concatenate with '\n' separator, detect encoding once.
    final allBytes = <int>[];
    for (var i = 0; i < wronglyDecoded.length; i++) {
      if (i > 0) allBytes.add(0x0A); // '\n' is not valid in filenames
      allBytes.addAll(wronglyDecoded[i].name.codeUnits);
    }
    final result =
        await CharsetDetector.autoDecode(Uint8List.fromList(allBytes));
    final parts = result.string.split('\n');
    for (var i = 0; i < wronglyDecoded.length && i < parts.length; i++) {
      decodedNames[wronglyDecoded[i].name] = parts[i];
    }
  }

  final entries = files
      .map((f) => (
            rawName: f.name,
            displayName: decodedNames[f.name] ?? f.name,
          ))
      .toList()
    ..sort((a, b) => a.displayName.compareTo(b.displayName));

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
