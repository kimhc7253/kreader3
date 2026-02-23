enum FileType { txt, epub, zip }

class Book {
  final String id;
  final String title;
  final String filePath;
  final FileType fileType;
  final String? coverPath;
  final DateTime addedAt;
  final DateTime updatedAt;

  const Book({
    required this.id,
    required this.title,
    required this.filePath,
    required this.fileType,
    this.coverPath,
    required this.addedAt,
    required this.updatedAt,
  });
}
