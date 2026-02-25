import 'dart:io';

import 'package:file_picker/file_picker.dart' as fp;
import 'package:kreader/models/book.dart';
import 'package:kreader/services/file_service.dart';

class FileServiceImpl implements FileService {
  @override
  Future<String?> pickFile() async {
    final result = await fp.FilePicker.platform.pickFiles(
      type: fp.FileType.custom,
      allowedExtensions: ['txt', 'epub', 'zip'],
    );
    return result?.files.single.path;
  }

  @override
  Stream<TextChunk> readTxtChunks(String path,
      {int chunkSize = 65536}) async* {
    final file = File(path);
    final bytes = await file.readAsBytes();
    final content = _decodeBytes(bytes);
    final lines = content;
    var index = 0;
    var offset = 0;

    while (offset < lines.length) {
      final end =
          (offset + chunkSize).clamp(0, lines.length);
      yield TextChunk(
        index: index++,
        startOffset: offset,
        endOffset: end,
        content: lines.substring(offset, end),
      );
      offset = end;
    }
  }

  @override
  Future<TextChunk> readChunkAt(String path, int byteOffset,
      {int chunkSize = 65536}) async {
    final file = File(path);
    final bytes = await file.readAsBytes();
    final content = _decodeBytes(bytes);
    final start = byteOffset.clamp(0, content.length);
    final end = (start + chunkSize).clamp(0, content.length);
    return TextChunk(
      index: 0,
      startOffset: start,
      endOffset: end,
      content: content.substring(start, end),
    );
  }

  @override
  FileType detectFileType(String path) {
    final ext = path.split('.').last.toLowerCase();
    switch (ext) {
      case 'epub':
        return FileType.epub;
      case 'zip':
        return FileType.zip;
      default:
        return FileType.txt;
    }
  }

  String _decodeBytes(List<int> bytes) {
    // UTF-8 시도 후 실패 시 latin-1로 폴백
    try {
      return String.fromCharCodes(bytes);
    } catch (_) {
      return bytes.map((b) => String.fromCharCode(b)).join();
    }
  }
}
