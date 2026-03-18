import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kreader/features/file_browser/file_browser_screen.dart';
import 'package:kreader/features/library/library_provider.dart';
import 'package:kreader/models/book.dart';

class FilesTabScreen extends ConsumerWidget {
  const FilesTabScreen({super.key});

  Future<void> _openFile(
      BuildContext context, WidgetRef ref, String path) async {
    final book =
        await ref.read(libraryProvider.notifier).getOrCreateBookForReading(path);
    if (!context.mounted) return;
    if (book.fileType == FileType.zip) {
      context.push('/archive/${book.id}');
    } else {
      context.push('/reader/${book.id}');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FileBrowserScreen(
      onFilePicked: (path) => _openFile(context, ref, path),
    );
  }
}
