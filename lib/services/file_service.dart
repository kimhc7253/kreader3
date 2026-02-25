import 'package:kreader/models/book.dart';

class TextChunk {
  const TextChunk({
    required this.index,
    required this.startOffset,
    required this.endOffset,
    required this.content,
  });

  final int index;
  final int startOffset;
  final int endOffset;
  final String content;
}

abstract class FileService {
  /// 파일 피커로 파일 선택 (txt, epub, zip). 취소 시 null 반환.
  Future<String?> pickFile();

  /// TXT 파일을 청크 단위로 스트리밍 (Isolate에서 호출)
  Stream<TextChunk> readTxtChunks(String path, {int chunkSize = 65536});

  /// 특정 바이트 오프셋에서 청크 로드 (이어읽기용)
  Future<TextChunk> readChunkAt(String path, int byteOffset,
      {int chunkSize = 65536});

  /// 파일 타입 판별
  FileType detectFileType(String path);
}
