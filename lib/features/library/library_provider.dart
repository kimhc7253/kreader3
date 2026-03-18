import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kreader/models/book.dart';
import 'package:kreader/services/app_database.dart';
import 'package:kreader/services/file_service.dart';
import 'package:kreader/services/file_service_impl.dart';
import 'package:kreader/services/storage_service.dart';
import 'package:kreader/services/storage_service_impl.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) => AppDatabase());

final storageServiceProvider = Provider<StorageService>((ref) {
  return StorageServiceImpl(ref.watch(appDatabaseProvider));
});

final fileServiceProvider = Provider<FileService>((ref) => FileServiceImpl());

final libraryProvider =
    AsyncNotifierProvider<LibraryNotifier, List<Book>>(LibraryNotifier.new);

class LibraryNotifier extends AsyncNotifier<List<Book>> {
  @override
  Future<List<Book>> build() async {
    return ref.watch(storageServiceProvider).getBooks();
  }

  Future<Book?> pickAndAddBook() async {
    final fileService = ref.read(fileServiceProvider);
    final storage = ref.read(storageServiceProvider);

    final path = await fileService.pickFile();
    if (path == null) return null;

    final fileType = fileService.detectFileType(path);
    final title = p.basenameWithoutExtension(path);
    final now = DateTime.now();
    final book = Book(
      id: const Uuid().v4(),
      title: title,
      filePath: path,
      fileType: fileType,
      addedAt: now,
      updatedAt: now,
    );
    await storage.addBook(book);
    ref.invalidateSelf();
    return book;
  }

  Future<Book> addBookFromPath(String path) async {
    final fileService = ref.read(fileServiceProvider);
    final storage = ref.read(storageServiceProvider);
    final existing = await storage.getBookByFilePath(path);
    if (existing != null) {
      // 이미 존재하면 inLibrary 복원
      await storage.addBook(existing);
      ref.invalidateSelf();
      return existing;
    }
    final fileType = fileService.detectFileType(path);
    final title = p.basenameWithoutExtension(path);
    final now = DateTime.now();
    final book = Book(
      id: const Uuid().v4(),
      title: title,
      filePath: path,
      fileType: fileType,
      addedAt: now,
      updatedAt: now,
    );
    await storage.addBook(book);
    ref.invalidateSelf();
    return book;
  }

  Future<Book> getOrCreateBookForReading(String path) async {
    final storage = ref.read(storageServiceProvider);
    final existing = await storage.getBookByFilePath(path);
    if (existing != null) return existing;
    final fileService = ref.read(fileServiceProvider);
    final fileType = fileService.detectFileType(path);
    final title = p.basenameWithoutExtension(path);
    final now = DateTime.now();
    final book = Book(
      id: const Uuid().v4(),
      title: title,
      filePath: path,
      fileType: fileType,
      addedAt: now,
      updatedAt: now,
    );
    await storage.addBookWithoutLibrary(book);
    return book;
  }

  Future<void> deleteBook(String bookId) async {
    await ref.read(storageServiceProvider).deleteBook(bookId);
    ref.invalidateSelf();
  }
}
