import 'package:kreader/models/book.dart';
import 'package:kreader/models/reading_position.dart';
import 'package:kreader/models/recent_entry.dart';

abstract class StorageService {
  // 서재
  Future<List<Book>> getBooks();
  Future<Book?> getBookById(String id);
  Future<Book?> getBookByFilePath(String filePath);
  Future<void> addBook(Book book);
  Future<void> addBookWithoutLibrary(Book book);
  Future<void> deleteBook(String bookId);
  Future<void> updateBookFilePath(String bookId, String newFilePath, String newTitle);

  // 읽기 위치
  Future<ReadingPosition?> getPosition(String bookId, {String? entryPath});
  Future<void> savePosition(ReadingPosition position);

  // Recent
  Future<List<RecentEntry>> getRecent({int limit = 20});
  Future<void> recordOpen(String bookId, {String? entryPath});

  // 설정
  Future<String?> getSetting(String key);
  Future<void> setSetting(String key, String value);
}
