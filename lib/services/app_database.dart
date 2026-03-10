import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

@DataClassName('BookRow')
class Books extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get filePath => text()();
  TextColumn get fileType => text()(); // 'txt' | 'epub' | 'zip'
  TextColumn get coverPath => text().nullable()();
  BoolColumn get inLibrary =>
      boolean().withDefault(const Constant(true))();
  DateTimeColumn get addedAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ReadingPositions extends Table {
  TextColumn get bookId => text().references(Books, #id)();
  // '' = 단일 파일, non-empty = ZIP 내부 경로. PK에 포함되므로 non-nullable.
  TextColumn get entryPath => text().withDefault(const Constant(''))();
  IntColumn get byteOffset => integer().withDefault(const Constant(0))();
  TextColumn get cfi => text().nullable()();
  RealColumn get progressPercent => real().withDefault(const Constant(0.0))();
  DateTimeColumn get savedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {bookId, entryPath};
}

class RecentEntries extends Table {
  TextColumn get id => text()();
  TextColumn get bookId => text().references(Books, #id)();
  TextColumn get entryPath => text().nullable()();
  DateTimeColumn get openedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ReadingSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(
  tables: [Books, ReadingPositions, RecentEntries, ReadingSettings],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(books, books.inLibrary);
          }
          if (from < 3) {
            // PK가 {bookId} → {bookId, entryPath}로 변경되어 테이블 재생성
            await m.drop(readingPositions);
            await m.createTable(readingPositions);
          }
        },
      );

  static QueryExecutor _openConnection() {
    return LazyDatabase(() async {
      final dir = await getApplicationDocumentsDirectory();
      final file = File(p.join(dir.path, 'kreader.db'));
      return NativeDatabase.createInBackground(file);
    });
  }
}
