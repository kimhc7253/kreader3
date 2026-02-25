import 'dart:io';

import 'package:file_picker/file_picker.dart' as fp;
import 'package:kreader/models/book.dart';
import 'package:kreader/services/file_service.dart';
import 'package:permission_handler/permission_handler.dart';

class FileServiceImpl implements FileService {
  @override
  Future<String?> pickFile() async {
    // Android 11+: 전체 저장소 접근 권한 요청
    if (Platform.isAndroid) {
      final status = await Permission.manageExternalStorage.status;
      if (!status.isGranted) {
        await Permission.manageExternalStorage.request();
      }
    }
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
