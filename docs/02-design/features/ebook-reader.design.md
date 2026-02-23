# eBook Reader Design Document

> **Summary**: Flutter 기반 Android(+iOS) eBook/텍스트 파일 리더 앱 상세 설계
>
> **Project**: kreader
> **Version**: 0.1.0
> **Author**: kimhc
> **Date**: 2026-02-23
> **Status**: Draft
> **Planning Doc**: [ebook-reader.plan.md](../../01-plan/features/ebook-reader.plan.md)

---

## 1. Overview

### 1.1 Design Goals

- .txt / .epub / .zip(내부 txt·epub) 파일을 Flutter 네이티브로 렌더링
- 수백 MB 대용량 파일을 Dart Isolate + 청크 로딩으로 처리
- 읽기 위치를 단일 파일·압축 파일 구분하여 drift DB에 저장
- Recent 목록에서 마지막 읽기 위치 즉시 복원
- 눈동자 추적 등 네이티브 확장을 위한 Platform Channel 인터페이스 준비

### 1.2 Design Principles

- **레이어 분리**: Presentation → Application → Domain ← Infrastructure 방향
- **Isolate 활용**: 파일 파싱·압축 해제는 반드시 별도 Isolate에서 실행 (UI 블로킹 방지)
- **추상화된 읽기 위치**: 단일 파일과 압축 파일을 동일한 `ReadingPosition` 모델로 표현
- **점진적 로딩**: 전체 파일을 메모리에 올리지 않고 청크 단위로 스트리밍

---

## 2. Architecture

### 2.1 Component Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│  Presentation Layer                                             │
│  ┌──────────────┐ ┌──────────────┐ ┌──────────────┐           │
│  │ LibraryScreen│ │RecentScreen  │ │SettingsScreen│           │
│  └──────┬───────┘ └──────┬───────┘ └──────┬───────┘           │
│         │                │                │                    │
│  ┌──────▼────────────────▼────────────────▼───────┐           │
│  │              ReaderScreen                       │           │
│  │   ┌─────────────┐     ┌─────────────┐          │           │
│  │   │  TxtReader  │     │  EpubReader │          │           │
│  │   └─────────────┘     └─────────────┘          │           │
│  └────────────────────────────────────────────────┘           │
├─────────────────────────────────────────────────────────────────┤
│  Application Layer (Riverpod Providers)                         │
│  ┌──────────────┐ ┌──────────────┐ ┌──────────────┐           │
│  │LibraryProvider│ │ReaderProvider│ │SettingsProvider          │
│  └──────┬───────┘ └──────┬───────┘ └──────┬───────┘           │
├─────────│────────────────│────────────────│────────────────────┤
│  Domain Layer                                                   │
│  ┌──────┴───────────────────────────────────────┐             │
│  │  Book · ReadingPosition · RecentEntry · Chunk │             │
│  └──────────────────────────────────────────────┘             │
├─────────────────────────────────────────────────────────────────┤
│  Infrastructure Layer                                           │
│  ┌──────────────┐ ┌──────────────┐ ┌──────────────┐           │
│  │ FileService  │ │StorageService│ │ArchiveService│           │
│  │(dart:io,     │ │(drift DB)    │ │(archive pkg) │           │
│  │ path_provider│ │              │ │              │           │
│  └──────────────┘ └──────────────┘ └──────────────┘           │
└─────────────────────────────────────────────────────────────────┘
```

### 2.2 Data Flow

#### 단일 파일 열기
```
사용자 → FilePicker → FileService.open(path)
       → BookParser(Isolate) → [TxtReader | EpubReader]
       → 읽기 완료마다 StorageService.savePosition(bookId, offset)
```

#### 압축 파일 열기
```
사용자 → FilePicker → ArchiveService.listEntries(zipPath)
       → ArchiveBrowserScreen (내부 파일 목록)
       → 파일 선택 → ArchiveService.extractEntry(zipPath, entryPath, Isolate)
       → [TxtReader | EpubReader]
       → StorageService.savePosition(bookId, entryPath, offset)
         (bookId = 압축 파일, entryPath = 내부 경로)
```

#### Recent 이어읽기
```
RecentScreen → StorageService.getRecent()
             → 항목 선택 → ReadingPosition 조회
             → (단일 파일) FileService.open + seek(offset)
             → (압축 파일) ArchiveService.extractEntry + seek(offset)
             → ReaderScreen (해당 위치부터 표시)
```

### 2.3 Dependencies

| Component | Depends On | Purpose |
|-----------|-----------|---------|
| LibraryProvider | StorageService | 서재 목록 CRUD |
| ReaderProvider | FileService, ArchiveService, StorageService | 파일 열기·위치 저장 |
| SettingsProvider | StorageService | 읽기 설정 저장 |
| TxtReader | ReaderProvider | 청크 단위 텍스트 렌더링 |
| EpubReader | ReaderProvider | WebView EPUB 렌더링 |
| ArchiveService | dart:io, archive | 압축 파일 스트리밍 파싱 |

---

## 3. Data Model

### 3.1 Domain Entities (Dart)

```dart
// 서재의 책 한 권 (단일 파일 또는 압축 파일)
class Book {
  final String id;          // UUID
  final String title;       // 표시 이름 (파일명 기반)
  final String filePath;    // 기기 내 절대 경로
  final FileType fileType;  // txt | epub | zip
  final String? coverPath;  // 커버 이미지 경로 (없을 수 있음)
  final DateTime addedAt;
  final DateTime updatedAt;
}

enum FileType { txt, epub, zip }

// 읽기 위치 - 단일 파일과 압축 파일 통합 표현
class ReadingPosition {
  final String bookId;          // Book.id
  final String? entryPath;      // 압축 파일 내 경로 (단일 파일이면 null)
  final int byteOffset;         // 파일 내 바이트 오프셋 (TXT)
  final String? cfi;            // EPUB CFI 위치 문자열
  final double progressPercent; // 0.0 ~ 1.0
  final DateTime savedAt;
}

// 최근 읽은 항목
class RecentEntry {
  final String id;
  final String bookId;
  final String? entryPath;   // 압축 파일 내 경로
  final DateTime openedAt;
  final ReadingPosition lastPosition;
}

// TXT 청크 로딩 단위
class TextChunk {
  final int index;
  final int startOffset;
  final int endOffset;
  final String content;
}
```

### 3.2 Entity Relationships

```
[Book] 1 ──── 1 [ReadingPosition]
   │
   └── 1 ──── N [RecentEntry]
                    │
                    └── 1 ──── 1 [ReadingPosition]
```

압축 파일의 경우:
```
Book(fileType=zip)
  └── entryPath: "folder/chapter01.txt"  ← RecentEntry / ReadingPosition에 저장
```

### 3.3 drift DB Schema

```dart
// books 테이블
class Books extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get filePath => text()();
  TextColumn get fileType => text()();   // 'txt' | 'epub' | 'zip'
  TextColumn get coverPath => text().nullable()();
  DateTimeColumn get addedAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// reading_positions 테이블
class ReadingPositions extends Table {
  TextColumn get bookId => text().references(Books, #id)();
  TextColumn get entryPath => text().nullable()();  // null = 단일 파일
  IntColumn get byteOffset => integer().withDefault(const Constant(0))();
  TextColumn get cfi => text().nullable()();        // EPUB 전용
  RealColumn get progressPercent => real().withDefault(const Constant(0.0))();
  DateTimeColumn get savedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {bookId};  // 책당 1개 (마지막 위치)
}

// recent_entries 테이블
class RecentEntries extends Table {
  TextColumn get id => text()();
  TextColumn get bookId => text().references(Books, #id)();
  TextColumn get entryPath => text().nullable()();
  DateTimeColumn get openedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// reading_settings 테이블 (앱 전역 설정)
class ReadingSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
```

**reading_settings 키 목록**:

| key | value 예시 | 설명 |
|-----|-----------|------|
| `fontSize` | `"16"` | 폰트 크기 (pt) |
| `theme` | `"light"` / `"dark"` / `"sepia"` | 읽기 테마 |
| `brightness` | `"0.8"` | 화면 밝기 |
| `recentLimit` | `"20"` | Recent 최대 항목 수 |

---

## 4. Service Specification

> 이 앱은 로컬 전용이므로 REST API 없음. 서비스 레이어 인터페이스를 정의한다.

### 4.1 FileService

```dart
abstract class FileService {
  // 파일 피커로 파일 선택 (txt, epub, zip)
  Future<String?> pickFile();

  // 파일 스트리밍 읽기 (Isolate에서 호출)
  Stream<TextChunk> readTxtChunks(String path, {int chunkSize = 65536});

  // 바이트 오프셋에서 특정 청크 로드 (이어읽기용)
  Future<TextChunk> readChunkAt(String path, int byteOffset);
}
```

### 4.2 ArchiveService

```dart
abstract class ArchiveService {
  // 압축 파일 내 지원 파일 목록 (txt, epub만)
  Future<List<ArchiveEntry>> listEntries(String zipPath);

  // 특정 항목을 임시 경로에 추출 (Isolate에서 실행)
  Future<String> extractEntry(String zipPath, String entryPath);

  // 추출 없이 스트리밍으로 직접 읽기 (대용량 txt용)
  Stream<TextChunk> streamEntryAsText(String zipPath, String entryPath,
      {int chunkSize = 65536});
}

class ArchiveEntry {
  final String entryPath;   // 압축 내 상대 경로
  final FileType fileType;
  final int compressedSize;
  final int uncompressedSize;
}
```

### 4.3 StorageService

```dart
abstract class StorageService {
  // 서재
  Future<List<Book>> getBooks();
  Future<void> addBook(Book book);
  Future<void> deleteBook(String bookId);

  // 읽기 위치 (단일 파일: entryPath=null, 압축: entryPath=내부경로)
  Future<ReadingPosition?> getPosition(String bookId);
  Future<void> savePosition(ReadingPosition position);

  // Recent
  Future<List<RecentEntry>> getRecent({int limit = 20});
  Future<void> recordOpen(String bookId, {String? entryPath});

  // 설정
  Future<String?> getSetting(String key);
  Future<void> setSetting(String key, String value);
}
```

---

## 5. UI/UX Design

### 5.1 Navigation Structure

```
BottomNavigationBar
├── 서재 (Library)   → LibraryScreen
├── 최근 (Recent)    → RecentScreen
└── 설정 (Settings)  → SettingsScreen

LibraryScreen
└── 책 탭 → ReaderScreen (단일 파일)
          → ArchiveBrowserScreen (zip)
               └── 항목 탭 → ReaderScreen

ReaderScreen
└── TOC 버튼 → TocDrawer (epub 전용)
```

### 5.2 Screen Layouts

#### LibraryScreen

```
┌──────────────────────────────┐
│  서재                    [+] │  ← FAB: 파일 추가
├──────────────────────────────┤
│  ┌────┐ ┌────┐ ┌────┐       │
│  │커버│ │커버│ │커버│       │  ← GridView (2열)
│  │    │ │    │ │    │       │
│  │제목│ │제목│ │제목│       │
│  └────┘ └────┘ └────┘       │
│  ...                         │
└──────────────────────────────┘
```

#### RecentScreen

```
┌──────────────────────────────┐
│  최근 읽은 파일               │
├──────────────────────────────┤
│  [커버] 제목                 │
│         경로 · 진행률 ██░░  │  ← 진행 바
│         2시간 전             │
├──────────────────────────────┤
│  [커버] 제목                 │
│         압축파일/내부경로     │  ← 압축 파일은 경로 표시
│         어제                 │
└──────────────────────────────┘
```

#### ArchiveBrowserScreen (zip 선택 시)

```
┌──────────────────────────────┐
│  ← archive.zip               │
├──────────────────────────────┤
│  📁 folder/                  │
│    📄 chapter01.txt    120KB │
│    📄 chapter02.txt    98KB  │
│  📄 intro.epub         2.1MB │
└──────────────────────────────┘
```

#### ReaderScreen (TXT)

```
┌──────────────────────────────┐
│  ← 제목              ⚙️ 목차 │  ← 탭하면 컨트롤 토글
├──────────────────────────────┤
│                              │
│  본문 텍스트 내용이 여기에   │
│  표시됩니다. 스크롤 또는     │
│  좌우 스와이프로 이동합니다. │
│                              │
├──────────────────────────────┤
│  ██████░░░░░░  45%  3/7챕터  │  ← 진행 바
└──────────────────────────────┘
```

### 5.3 Widget 목록

| Widget | 위치 | 역할 |
|--------|------|------|
| `BookCard` | `widgets/book_card.dart` | 서재 그리드 항목 |
| `RecentItem` | `widgets/recent_item.dart` | Recent 목록 항목 |
| `ArchiveEntryTile` | `widgets/archive_entry_tile.dart` | 압축 내 파일 항목 |
| `TxtReader` | `features/reader/txt_reader.dart` | TXT ListView 렌더러 |
| `EpubReader` | `features/reader/epub_reader.dart` | EPUB WebView 렌더러 |
| `ReaderControls` | `features/reader/reader_controls.dart` | 상단/하단 컨트롤 바 |
| `ProgressBar` | `widgets/progress_bar.dart` | 읽기 진행 바 |
| `TocDrawer` | `features/reader/toc_drawer.dart` | EPUB 목차 드로어 |
| `ReadingSettingsSheet` | `features/settings/reading_settings_sheet.dart` | 폰트·테마 설정 바텀시트 |

### 5.4 User Flow

```
앱 시작
  ├── 서재 비어있음 → "파일 추가" 안내 → FilePicker
  └── 서재 있음 → LibraryScreen 표시

파일 추가 흐름:
  FilePicker → 파일 선택
    ├── .txt/.epub → Book 생성 → LibraryScreen 추가
    └── .zip → Book(zip) 생성 → LibraryScreen 추가

읽기 흐름:
  LibraryScreen → 책 탭
    ├── Book(txt) → TxtReader → 스크롤/페이지 이동 → 위치 자동저장
    ├── Book(epub) → EpubReader → 페이지 이동 → CFI 자동저장
    └── Book(zip) → ArchiveBrowserScreen → 항목 선택
          ├── .txt 항목 → TxtReader → (zipPath, entryPath, offset) 저장
          └── .epub 항목 → EpubReader → (zipPath, entryPath, cfi) 저장

이어읽기 흐름:
  RecentScreen → 항목 탭 → ReadingPosition 조회
    ├── 단일 파일 → seek(byteOffset) → TxtReader / EpubReader
    └── 압축 파일 → extractEntry(entryPath) → seek(byteOffset/cfi)
```

---

## 6. Error Handling

### 6.1 에러 정의

| 코드 | 상황 | 처리 방법 |
|------|------|----------|
| `FILE_NOT_FOUND` | 파일이 이동/삭제됨 | 스낵바 알림 + 서재에서 제거 제안 |
| `FILE_TOO_LARGE` | 단일 파일 > 500MB | 경고 다이얼로그 (계속 진행 선택 가능) |
| `UNSUPPORTED_FORMAT` | zip 내 지원 불가 파일 | 해당 항목 비활성화 표시 |
| `PARSE_ERROR` | EPUB 파싱 실패 | 에러 화면 + 원인 메시지 |
| `STORAGE_ERROR` | DB 읽기/쓰기 실패 | 스낵바 알림 (읽기는 계속 가능) |
| `PERMISSION_DENIED` | 파일 접근 권한 거부 | 권한 요청 다이얼로그 |

### 6.2 Isolate 에러 처리

```dart
// Isolate에서 발생한 예외는 SendPort로 전달
void _isolateTask(SendPort sendPort) {
  try {
    // 파일 처리 로직
  } catch (e, stack) {
    sendPort.send(IsolateError(e.toString(), stack.toString()));
  }
}
```

---

## 7. Security Considerations

- [ ] 파일 접근: `file_picker` 통해 사용자가 명시적으로 선택한 파일만 접근 (Scoped Storage 준수)
- [ ] 압축 파일: Zip Slip 공격 방지 — entryPath가 상위 디렉토리(`../`)를 포함하면 차단
- [ ] 임시 파일: EPUB/압축 항목 추출 시 앱 캐시 디렉토리만 사용, 앱 종료 시 정리
- [ ] DB: 민감 정보 없음 (파일 경로·읽기 위치만 저장), 암호화 불필요

---

## 8. Test Plan

### 8.1 테스트 범위

| 타입 | 대상 | 도구 |
|------|------|------|
| Unit Test | ArchiveService, StorageService, BookParser | flutter_test |
| Widget Test | TxtReader, BookCard, RecentItem | flutter_test |
| Integration Test | 파일 열기 → 읽기 → 위치 저장 → 이어읽기 흐름 | integration_test |

### 8.2 주요 테스트 케이스

- [ ] .txt 파일 열기 → 청크 로딩 → 스크롤 위치 저장 → 재시작 후 복원
- [ ] .epub 파일 열기 → CFI 위치 저장 → 복원
- [ ] .zip 열기 → 내부 .txt 선택 → (zipPath, entryPath, offset) 저장 → 복원
- [ ] .zip 열기 → 내부 .epub 선택 → (zipPath, entryPath, cfi) 저장 → 복원
- [ ] Recent 목록: 최근 순 정렬, 최대 항목 수 제한
- [ ] 500MB 대용량 .txt: Isolate에서 청크 로딩, UI 블로킹 없음 확인
- [ ] 파일 삭제 후 열기 시도: FILE_NOT_FOUND 에러 처리

---

## 9. Clean Architecture

### 9.1 Layer Structure

| Layer | 역할 | 위치 |
|-------|------|------|
| **Presentation** | Screen, Widget, GoRouter | `lib/features/*/`, `lib/widgets/`, `lib/app/` |
| **Application** | Riverpod Provider, Use Case | `lib/features/*/*_provider.dart` |
| **Domain** | Entity, Repository Interface | `lib/models/`, `lib/services/` (abstract) |
| **Infrastructure** | drift DB, dart:io, archive pkg | `lib/services/` (impl) |

### 9.2 Layer Assignment

| Component | Layer | 위치 |
|-----------|-------|------|
| `LibraryScreen` | Presentation | `lib/features/library/library_screen.dart` |
| `TxtReader` | Presentation | `lib/features/reader/txt_reader.dart` |
| `LibraryProvider` | Application | `lib/features/library/library_provider.dart` |
| `ReaderProvider` | Application | `lib/features/reader/reader_provider.dart` |
| `Book`, `ReadingPosition` | Domain | `lib/models/book.dart` |
| `FileService` (abstract) | Domain | `lib/services/file_service.dart` |
| `FileServiceImpl` | Infrastructure | `lib/services/file_service_impl.dart` |
| `ArchiveServiceImpl` | Infrastructure | `lib/services/archive_service_impl.dart` |
| `StorageServiceImpl` (drift) | Infrastructure | `lib/services/storage_service_impl.dart` |

---

## 10. Coding Convention Reference

### 10.1 Naming Conventions

| 대상 | 규칙 | 예시 |
|------|------|------|
| 클래스 / 위젯 | PascalCase | `TxtReader`, `BookCard` |
| 파일 | snake_case | `txt_reader.dart`, `book_card.dart` |
| 변수 / 함수 | camelCase | `readingPosition`, `loadNextChunk()` |
| 상수 | lowerCamelCase (Dart 관례) | `const chunkSize = 65536` |
| Provider | camelCase + `Provider` suffix | `libraryProvider`, `readerProvider` |

### 10.2 Import Order

```dart
// 1. dart: 표준 라이브러리
import 'dart:io';
import 'dart:isolate';

// 2. package: 외부 패키지
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// 3. 내부 모듈 (절대 경로)
import 'package:kreader/models/book.dart';
import 'package:kreader/services/file_service.dart';
```

### 10.3 이 기능의 컨벤션

| 항목 | 적용 컨벤션 |
|------|------------|
| 상태 관리 | Riverpod `AsyncNotifierProvider` 사용 |
| 에러 처리 | `AsyncValue.error` + `ScaffoldMessenger` 스낵바 |
| Isolate 통신 | `compute()` (단순) / `Isolate.spawn + SendPort` (스트리밍) |
| DB 접근 | 항상 `StorageService` 추상화를 통해 접근 (직접 drift 호출 금지) |

---

## 11. Implementation Guide

### 11.1 File Structure

```
lib/
├── main.dart
├── app/
│   └── router.dart              # GoRouter 라우트 정의
├── widgets/                     # 공통 위젯
│   ├── book_card.dart
│   ├── recent_item.dart
│   ├── archive_entry_tile.dart
│   └── progress_bar.dart
├── features/
│   ├── library/
│   │   ├── library_screen.dart
│   │   └── library_provider.dart
│   ├── reader/
│   │   ├── reader_screen.dart
│   │   ├── txt_reader.dart
│   │   ├── epub_reader.dart
│   │   ├── reader_controls.dart
│   │   ├── toc_drawer.dart
│   │   └── reader_provider.dart
│   ├── archive/
│   │   ├── archive_browser_screen.dart
│   │   └── archive_provider.dart
│   ├── recent/
│   │   ├── recent_screen.dart
│   │   └── recent_provider.dart
│   └── settings/
│       ├── settings_screen.dart
│       ├── reading_settings_sheet.dart
│       └── settings_provider.dart
├── services/
│   ├── file_service.dart          # abstract
│   ├── file_service_impl.dart
│   ├── archive_service.dart       # abstract
│   ├── archive_service_impl.dart
│   ├── storage_service.dart       # abstract
│   └── storage_service_impl.dart  # drift 구현
└── models/
    ├── book.dart
    ├── reading_position.dart
    └── recent_entry.dart
```

### 11.2 Implementation Order

1. [ ] `models/` — Book, ReadingPosition, RecentEntry 엔티티 정의
2. [ ] `services/storage_service_impl.dart` — drift DB 스키마 및 CRUD 구현
3. [ ] `services/file_service_impl.dart` — file_picker + dart:io 청크 로딩
4. [ ] `services/archive_service_impl.dart` — archive 패키지 스트리밍 파싱
5. [ ] `features/library/` — 서재 화면 및 Provider
6. [ ] `features/reader/txt_reader.dart` — ListView.builder + Isolate 청크 로딩
7. [ ] `features/reader/epub_reader.dart` — epub_view 연동
8. [ ] `features/archive/` — 압축 파일 브라우저 화면
9. [ ] `features/recent/` — Recent 목록 및 이어읽기
10. [ ] `features/settings/` — 폰트·테마 설정
11. [ ] `app/router.dart` — GoRouter 라우트 연결
12. [ ] Widget 테스트 및 Integration 테스트

### 11.3 주요 패키지

```yaml
dependencies:
  flutter_riverpod: ^2.x
  go_router: ^14.x
  drift: ^2.x
  sqlite3_flutter_libs: ^0.x
  file_picker: ^8.x
  path_provider: ^2.x
  archive: ^3.x              # zip 스트리밍 파싱
  epub_view: ^3.x            # EPUB 렌더링 (순수 Flutter 위젯)
  flex_color_scheme: ^8.x    # 테마

dev_dependencies:
  flutter_test:
    sdk: flutter
  integration_test:
    sdk: flutter
  drift_dev: ^2.x
  build_runner: ^2.x
```

---

## Version History

| Version | Date | Changes | Author |
|---------|------|---------|--------|
| 0.1 | 2026-02-23 | Initial design (Flutter, 압축 파일, Recent 포함) | kimhc |
