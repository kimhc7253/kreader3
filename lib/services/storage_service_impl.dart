import 'package:drift/drift.dart';
import 'package:kreader/models/book.dart' as model;
import 'package:kreader/models/reading_position.dart' as model;
import 'package:kreader/models/recent_entry.dart' as model;
import 'package:kreader/services/app_database.dart';
import 'package:kreader/services/storage_service.dart';
import 'package:uuid/uuid.dart';

class StorageServiceImpl implements StorageService {
  StorageServiceImpl(this._db);

  final AppDatabase _db;
  final _uuid = const Uuid();

  // ── 서재 ──────────────────────────────────────────────

  @override
  Future<List<model.Book>> getBooks() async {
    final rows = await (_db.select(_db.books)
          ..where((t) => t.inLibrary.equals(true)))
        .get();
    return rows.map(_rowToBook).toList();
  }

  @override
  Future<model.Book?> getBookById(String id) async {
    final row = await (_db.select(_db.books)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return null;
    return _rowToBook(row);
  }

  @override
  Future<model.Book?> getBookByFilePath(String filePath) async {
    final row = await (_db.select(_db.books)
          ..where((t) => t.filePath.equals(filePath)))
        .getSingleOrNull();
    if (row == null) return null;
    return _rowToBook(row);
  }

  @override
  Future<void> updateBookFilePath(
      String bookId, String newFilePath, String newTitle) async {
    await (_db.update(_db.books)..where((t) => t.id.equals(bookId))).write(
        BooksCompanion(
            filePath: Value(newFilePath),
            title: Value(newTitle),
            updatedAt: Value(DateTime.now())));
  }

  @override
  Future<void> addBook(model.Book book) async {
    await _db.into(_db.books).insertOnConflictUpdate(BooksCompanion(
          id: Value(book.id),
          title: Value(book.title),
          filePath: Value(book.filePath),
          fileType: Value(book.fileType.name),
          coverPath: Value(book.coverPath),
          addedAt: Value(book.addedAt),
          updatedAt: Value(book.updatedAt),
        ));
  }

  @override
  Future<void> addBookWithoutLibrary(model.Book book) async {
    await _db.into(_db.books).insertOnConflictUpdate(BooksCompanion(
          id: Value(book.id),
          title: Value(book.title),
          filePath: Value(book.filePath),
          fileType: Value(book.fileType.name),
          coverPath: Value(book.coverPath),
          inLibrary: const Value(false),
          addedAt: Value(book.addedAt),
          updatedAt: Value(book.updatedAt),
        ));
  }

  @override
  Future<void> deleteBook(String bookId) async {
    await (_db.update(_db.books)..where((t) => t.id.equals(bookId)))
        .write(const BooksCompanion(inLibrary: Value(false)));
  }

  // ── 읽기 위치 ────────────────────────────────────────

  @override
  Future<model.ReadingPosition?> getPosition(String bookId,
      {String? entryPath}) async {
    final ep = entryPath ?? '';
    final row = await (_db.select(_db.readingPositions)
          ..where((t) => t.bookId.equals(bookId) & t.entryPath.equals(ep)))
        .getSingleOrNull();
    if (row == null) return null;
    return model.ReadingPosition(
      bookId: row.bookId,
      entryPath: row.entryPath.isEmpty ? null : row.entryPath,
      byteOffset: row.byteOffset,
      cfi: row.cfi,
      progressPercent: row.progressPercent,
      savedAt: row.savedAt,
    );
  }

  @override
  Future<void> savePosition(model.ReadingPosition position) async {
    await _db.into(_db.readingPositions).insertOnConflictUpdate(
          ReadingPositionsCompanion(
            bookId: Value(position.bookId),
            entryPath: Value(position.entryPath ?? ''),
            byteOffset: Value(position.byteOffset),
            cfi: Value(position.cfi),
            progressPercent: Value(position.progressPercent),
            savedAt: Value(position.savedAt),
          ),
        );
  }

  // ── Recent ───────────────────────────────────────────

  @override
  Future<List<model.RecentEntry>> getRecent({int limit = 20}) async {
    final query = _db.select(_db.recentEntries)
      ..orderBy([(t) => OrderingTerm.desc(t.openedAt)])
      ..limit(limit);
    final rows = await query.get();

    // inLibrary 여부와 무관하게 모든 book 조회 (삭제된 책도 포함)
    final allBooks = await _db.select(_db.books).get();
    final bookMap = {for (final b in allBooks) b.id: b};

    final result = <model.RecentEntry>[];
    for (final row in rows) {
      final book = bookMap[row.bookId];
      if (book == null) continue; // book 레코드 자체가 없으면 skip
      final pos = await getPosition(row.bookId, entryPath: row.entryPath) ??
          model.ReadingPosition(
            bookId: row.bookId,
            entryPath: row.entryPath,
            progressPercent: 0,
            savedAt: row.openedAt,
          );
      result.add(model.RecentEntry(
        id: row.id,
        bookId: row.bookId,
        entryPath: row.entryPath,
        openedAt: row.openedAt,
        lastPosition: pos,
      ));
    }
    return result;
  }

  @override
  Future<void> recordOpen(String bookId, {String? entryPath}) async {
    // 동일 bookId 항목 전체 제거 후 새로 삽입 (ZIP 내부 파일별로 항목이 쌓이지 않도록)
    await (_db.delete(_db.recentEntries)
          ..where((t) => t.bookId.equals(bookId)))
        .go();
    await _db.into(_db.recentEntries).insert(RecentEntriesCompanion(
          id: Value(_uuid.v4()),
          bookId: Value(bookId),
          entryPath: Value(entryPath),
          openedAt: Value(DateTime.now()),
        ));
  }

  // ── 설정 ─────────────────────────────────────────────

  @override
  Future<String?> getSetting(String key) async {
    final row = await (_db.select(_db.readingSettings)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  @override
  Future<void> setSetting(String key, String value) async {
    await _db.into(_db.readingSettings).insertOnConflictUpdate(
          ReadingSettingsCompanion(
            key: Value(key),
            value: Value(value),
          ),
        );
  }

  // ── 헬퍼 ─────────────────────────────────────────────

  model.Book _rowToBook(BookRow row) {
    return model.Book(
      id: row.id,
      title: row.title,
      filePath: row.filePath,
      fileType: model.FileType.values.byName(row.fileType),
      coverPath: row.coverPath,
      addedAt: row.addedAt,
      updatedAt: row.updatedAt,
    );
  }
}
