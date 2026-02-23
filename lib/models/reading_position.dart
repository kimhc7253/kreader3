class ReadingPosition {
  final String bookId;
  final String? entryPath; // null = 단일 파일, non-null = 압축 내 경로
  final int byteOffset;
  final String? cfi; // EPUB CFI 위치
  final double progressPercent;
  final DateTime savedAt;

  const ReadingPosition({
    required this.bookId,
    this.entryPath,
    this.byteOffset = 0,
    this.cfi,
    this.progressPercent = 0.0,
    required this.savedAt,
  });
}
