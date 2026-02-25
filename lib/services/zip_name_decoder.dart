import 'dart:typed_data';

import 'package:flutter_charset_detector/flutter_charset_detector.dart';

/// ZIP 파일명이 CP949 등 non-UTF-8로 인코딩된 경우를 감지해 올바르게 디코딩한다.
/// archive 패키지는 non-UTF-8 이름을 Latin-1로 읽으므로,
/// codeUnit이 모두 ≤ 0xFF이고 일부 > 0x7F이면 원본 바이트로 복원 후 재디코딩한다.
Future<String> decodeZipEntryName(String rawName) async {
  final units = rawName.codeUnits;
  final needsDecode =
      units.every((c) => c <= 0xFF) && units.any((c) => c > 0x7F);
  if (!needsDecode) return rawName;

  final bytes = Uint8List.fromList(units);
  final result = await CharsetDetector.autoDecode(bytes);
  return result.string;
}
