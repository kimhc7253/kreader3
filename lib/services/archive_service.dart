import 'package:kreader/models/book.dart';
import 'package:kreader/services/file_service.dart';

class ArchiveEntry {
  const ArchiveEntry({
    required this.entryPath,
    required this.fileType,
    required this.compressedSize,
    required this.uncompressedSize,
  });

  final String entryPath;
  final FileType fileType;
  final int compressedSize;
  final int uncompressedSize;
}

abstract class ArchiveService {
  /// 압축 파일 내 지원 파일 목록 (txt, epub만)
  Future<List<ArchiveEntry>> listEntries(String zipPath);

  /// 특정 항목을 앱 캐시 디렉토리에 추출. 추출된 경로 반환.
  Future<String> extractEntry(String zipPath, String entryPath);

  /// 추출 없이 스트리밍으로 txt 항목 읽기 (대용량용)
  Stream<TextChunk> streamEntryAsText(String zipPath, String entryPath,
      {int chunkSize = 65536});
}
