import 'dart:async';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:epub_view/epub_view.dart';
// ignore: implementation_imports
import 'package:epub_view/src/data/models/chapter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_charset_detector/flutter_charset_detector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kreader/features/library/library_provider.dart';
import 'package:kreader/features/recent/recent_screen.dart';
import 'package:kreader/features/settings/settings_provider.dart';
import 'package:kreader/models/book.dart';
import 'package:kreader/models/reading_position.dart';

// 백그라운드 isolate: 일반 파일 읽기
Future<Uint8List> _readFileBytes(String path) async {
  return File(path).readAsBytes();
}

// 백그라운드 isolate: ZIP에서 엔트리 추출
typedef _ZipArgs = ({String zipPath, String entryName});

Future<Uint8List> _readZipEntry(_ZipArgs args) async {
  final zipBytes = await File(args.zipPath).readAsBytes();
  final archive = ZipDecoder().decodeBytes(zipBytes);
  final entry = archive.files.firstWhere((f) => f.name == args.entryName);
  return Uint8List.fromList(entry.content as List<int>);
}

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.bookId, this.entryPath});

  final String bookId;
  final String? entryPath;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  Book? _book;
  bool _controlsVisible = true;
  String? _loadError;

  // TXT
  List<String>? _txtLines;
  final ScrollController _scrollController = ScrollController();
  late double _fontSize;
  Timer? _saveDebounceTimer;

  // EPUB
  EpubController? _epubController;
  Timer? _epubSaveDebounceTimer;

  @override
  void initState() {
    super.initState();
    // 설정에서 fontSize 초기화 (로드 전이면 기본값 사용)
    final settings = ref.read(settingsProvider).valueOrNull;
    _fontSize = settings?.fontSize ?? 16.0;
    _loadBook();
  }

  Future<void> _loadBook() async {
    try {
      final storage = ref.read(storageServiceProvider);
      // getBooks()는 inLibrary=true만 반환 → 최근이력에서 열 때 soft-delete된 책도 포함
      final book = await storage.getBookById(widget.bookId);
      if (book == null) throw Exception('책을 찾을 수 없습니다.');
      setState(() => _book = book);

      final pos = await storage.getPosition(widget.bookId);
      await storage.recordOpen(widget.bookId, entryPath: widget.entryPath);
      ref.invalidate(recentProvider);

      // 마지막 열람 위치 저장 (재시작 시 복원용)
      String lastLocation = '/reader/${widget.bookId}';
      if (widget.entryPath != null) {
        lastLocation +=
            '?entryPath=${Uri.encodeComponent(widget.entryPath!)}';
      }
      await storage.setSetting('last_location', lastLocation);

      if (book.fileType == FileType.zip && widget.entryPath != null) {
        // ZIP 내 파일 → 백그라운드에서 bytes 추출 후 처리
        final entryName = widget.entryPath!;
        final bytes = await compute(
          _readZipEntry,
          (zipPath: book.filePath, entryName: entryName),
        );
        if (entryName.endsWith('.epub')) {
          await _loadEpubFromBytes(bytes, pos);
        } else {
          await _loadTxtFromBytes(bytes, pos);
        }
      } else if (book.fileType == FileType.txt) {
        final bytes = await compute(_readFileBytes, book.filePath);
        await _loadTxtFromBytes(bytes, pos);
      } else {
        await _loadEpub(book.filePath, pos);
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = e.toString());
    }
  }

  Future<void> _loadTxtFromBytes(Uint8List bytes, ReadingPosition? pos) async {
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
    _scrollController.addListener(_debounceSaveTxt);
  }

  Future<void> _loadEpub(String path, ReadingPosition? pos) async {
    final controller = EpubController(
      document: EpubDocument.openFile(File(path)),
      epubCfi: pos?.cfi,
    );
    _attachEpubListener(controller);
    setState(() => _epubController = controller);
  }

  Future<void> _loadEpubFromBytes(
      Uint8List bytes, ReadingPosition? pos) async {
    final controller = EpubController(
      document: EpubDocument.openData(bytes),
      epubCfi: pos?.cfi,
    );
    _attachEpubListener(controller);
    setState(() => _epubController = controller);
  }

  void _attachEpubListener(EpubController controller) {
    controller.currentValueListenable.addListener(() {
      _epubSaveDebounceTimer?.cancel();
      _epubSaveDebounceTimer =
          Timer(const Duration(seconds: 1), _saveEpubPosition);
    });
  }

  // ── 위치 저장 ──────────────────────────────────────

  void _debounceSaveTxt() {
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

  Future<void> _saveEpubPosition() async {
    if (_book == null || _epubController == null) return;
    final cfi = _epubController!.generateEpubCfi();
    if (cfi == null) return;
    await ref.read(storageServiceProvider).savePosition(ReadingPosition(
          bookId: _book!.id,
          entryPath: widget.entryPath,
          cfi: cfi,
          progressPercent: 0,
          savedAt: DateTime.now(),
        ));
  }

  @override
  void dispose() {
    _saveDebounceTimer?.cancel();
    _epubSaveDebounceTimer?.cancel();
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
      key: _scaffoldKey,
      endDrawer: _epubController != null ? _buildTocDrawer() : null,
      body: GestureDetector(
        onTapUp: (details) {
          if (_txtLines != null) {
            final width = MediaQuery.of(context).size.width;
            final x = details.localPosition.dx;
            if (x < width * 0.25) {
              _scrollPage(forward: false);
              return;
            } else if (x > width * 0.75) {
              _scrollPage(forward: true);
              return;
            }
          }
          setState(() => _controlsVisible = !_controlsVisible);
        },
        child: Stack(
          children: [
            _buildReader(),
            if (_controlsVisible) _buildTopBar(context),
          ],
        ),
      ),
    );
  }

  void _scrollPage({required bool forward}) {
    if (!_scrollController.hasClients) return;
    final pageHeight = MediaQuery.of(context).size.height;
    final target = forward
        ? _scrollController.offset + pageHeight
        : _scrollController.offset - pageHeight;
    _scrollController.animateTo(
      target.clamp(0.0, _scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Widget _buildReader() {
    if (_txtLines != null) {
      return GestureDetector(
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity < -300) {
            _scrollPage(forward: true);
          } else if (velocity > 300) {
            _scrollPage(forward: false);
          }
        },
        child: _buildTxtReader(),
      );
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
              if (_txtLines != null)
                IconButton(
                  icon: const Icon(Icons.text_fields),
                  onPressed: _showFontSizeDialog,
                ),
              if (_epubController != null)
                IconButton(
                  icon: const Icon(Icons.list),
                  tooltip: '목차',
                  onPressed: () =>
                      _scaffoldKey.currentState?.openEndDrawer(),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTocDrawer() {
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '목차',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () =>
                        _scaffoldKey.currentState?.closeEndDrawer(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: EpubViewTableOfContents(
                controller: _epubController!,
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemBuilder: (context, index, chapter, total) {
                  final isSub = chapter is EpubViewSubChapter;
                  return ListTile(
                    contentPadding: EdgeInsets.only(
                      left: isSub ? 32 : 16,
                      right: 16,
                    ),
                    title: Text(
                      chapter.title?.trim() ?? '',
                      style: TextStyle(
                        fontSize: isSub ? 13 : 15,
                        fontWeight:
                            isSub ? FontWeight.normal : FontWeight.w500,
                        color: isSub ? Colors.grey.shade700 : null,
                      ),
                    ),
                    onTap: () {
                      _epubController?.jumpTo(index: chapter.startIndex);
                      _scaffoldKey.currentState?.closeEndDrawer();
                    },
                  );
                },
              ),
            ),
          ],
        ),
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
                  ref.read(settingsProvider.notifier).setFontSize(v);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
