import 'dart:async';
import 'dart:io';

import 'package:epub_view/epub_view.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_charset_detector/flutter_charset_detector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kreader/features/library/library_provider.dart';
import 'package:kreader/models/book.dart';
import 'package:kreader/models/reading_position.dart';

// 백그라운드 isolate에서 bytes 읽기
Future<Uint8List> _readFileBytes(String path) async {
  return File(path).readAsBytes();
}

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.bookId, this.entryPath});

  final String bookId;
  final String? entryPath;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  Book? _book;
  bool _controlsVisible = true;
  String? _loadError;

  // TXT
  List<String>? _txtLines;
  final ScrollController _scrollController = ScrollController();
  double _fontSize = 16;
  Timer? _saveDebounceTimer;

  // EPUB
  EpubController? _epubController;

  @override
  void initState() {
    super.initState();
    _loadBook();
  }

  Future<void> _loadBook() async {
    try {
      final storage = ref.read(storageServiceProvider);
      final books = await storage.getBooks();
      final book = books.firstWhere((b) => b.id == widget.bookId);
      setState(() => _book = book);

      final pos = await storage.getPosition(widget.bookId);
      await storage.recordOpen(widget.bookId, entryPath: widget.entryPath);

      final filePath = widget.entryPath ?? book.filePath;

      if (book.fileType == FileType.txt ||
          (book.fileType == FileType.zip && filePath.endsWith('.txt'))) {
        await _loadTxt(filePath, pos);
      } else {
        await _loadEpub(filePath, pos);
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = e.toString());
    }
  }

  Future<void> _loadTxt(String path, ReadingPosition? pos) async {
    final bytes = await compute(_readFileBytes, path);
    // Mozilla 기반 인코딩 분석 — 감지 + 디코딩 한 번에
    final result = await CharsetDetector.autoDecode(bytes);
    setState(() => _txtLines = result.string.split('\n'));

    if (pos != null && pos.progressPercent > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(
            pos.progressPercent * _scrollController.position.maxScrollExtent,
          );
        }
      });
    }

    // 디바운스: 스크롤 멈춘 뒤 1초 후 저장
    _scrollController.addListener(_debounceSave);
  }

  Future<void> _loadEpub(String path, ReadingPosition? pos) async {
    _epubController = EpubController(
      document: EpubDocument.openFile(File(path)),
      epubCfi: pos?.cfi,
    );
    setState(() {});
  }

  void _debounceSave() {
    _saveDebounceTimer?.cancel();
    _saveDebounceTimer =
        Timer(const Duration(seconds: 1), _saveTxtPosition);
  }

  Future<void> _saveTxtPosition() async {
    if (_book == null || !_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    if (max == 0) return;
    final progress = _scrollController.offset / max;
    await ref.read(storageServiceProvider).savePosition(ReadingPosition(
          bookId: _book!.id,
          entryPath: widget.entryPath,
          byteOffset: (_scrollController.offset * 100).toInt(),
          progressPercent: progress,
          savedAt: DateTime.now(),
        ));
  }

  @override
  void dispose() {
    _saveDebounceTimer?.cancel();
    _scrollController.dispose();
    _epubController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('읽기 오류')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('파일을 열 수 없습니다.\n$_loadError',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red)),
          ),
        ),
      );
    }
    if (_book == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      body: GestureDetector(
        onTap: () => setState(() => _controlsVisible = !_controlsVisible),
        child: Stack(
          children: [
            _buildReader(),
            if (_controlsVisible) _buildTopBar(context),
          ],
        ),
      ),
    );
  }

  Widget _buildReader() {
    if (_txtLines != null) {
      return _buildTxtReader();
    }
    if (_epubController != null) {
      return EpubView(controller: _epubController!);
    }
    return const Center(child: CircularProgressIndicator());
  }

  Widget _buildTxtReader() {
    final lines = _txtLines!;
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(20, 80, 20, 40),
      itemCount: lines.length,
      itemBuilder: (context, i) {
        final line = lines[i];
        return line.isEmpty
            ? const SizedBox(height: 12)
            : Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  line,
                  style: TextStyle(fontSize: _fontSize, height: 1.7),
                ),
              );
      },
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          AppBar(
            backgroundColor: Colors.black54,
            foregroundColor: Colors.white,
            title: Text(_book!.title, style: const TextStyle(fontSize: 14)),
            actions: [
              IconButton(
                icon: const Icon(Icons.text_fields),
                onPressed: _showFontSizeDialog,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showFontSizeDialog() {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('글자 크기',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              Slider(
                value: _fontSize,
                min: 12,
                max: 32,
                divisions: 10,
                label: '${_fontSize.round()}pt',
                onChanged: (v) {
                  setModalState(() {});
                  setState(() => _fontSize = v);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
