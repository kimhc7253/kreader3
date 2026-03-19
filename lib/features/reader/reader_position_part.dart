part of 'reader_screen.dart';

extension _ReaderPositionExtension on _ReaderScreenState {
  void _debounceSaveTxt() {
    _saveDebounceTimer?.cancel();
    _saveDebounceTimer =
        Timer(const Duration(seconds: 1), _saveTxtPosition);
  }

  Future<void> _saveTxtPosition() async {
    if (!mounted || _book == null || _txtLines == null) return;
    final totalLines = _txtLines!.length;
    final progress =
        totalLines > 1 ? (_firstVisibleLine / (totalLines - 1)).clamp(0.0, 1.0) : 0.0;
    await ref.read(storageServiceProvider).savePosition(ReadingPosition(
          bookId: _book!.id,
          entryPath: widget.entryPath,
          byteOffset: _firstVisibleLine,
          progressPercent: progress,
          savedAt: DateTime.now(),
        ));
  }

  Future<void> _saveEpubPosition() async {
    if (!mounted || _book == null || _epubController == null) return;
    final cfi = _epubController!.generateEpubCfi();
    if (cfi == null) return;
    await ref.read(storageServiceProvider).savePosition(ReadingPosition(
          bookId: _book!.id,
          entryPath: widget.entryPath,
          cfi: cfi,
          progressPercent: _currentProgress(),
          savedAt: DateTime.now(),
        ));
  }
}
