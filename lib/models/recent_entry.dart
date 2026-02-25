import 'package:kreader/models/reading_position.dart';

class RecentEntry {
  const RecentEntry({
    required this.id,
    required this.bookId,
    this.entryPath,
    required this.openedAt,
    required this.lastPosition,
  });

  final String id;
  final String bookId;
  final String? entryPath; // 압축 파일 내 경로 (없으면 null)
  final DateTime openedAt;
  final ReadingPosition lastPosition;
}
