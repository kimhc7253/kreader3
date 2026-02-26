import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

import 'package:archive/archive_io.dart';
import 'package:epub_view/epub_view.dart';
// ignore: implementation_imports
import 'package:epub_view/src/data/models/chapter.dart';
// ignore: implementation_imports
import 'package:epub_view/src/data/models/chapter_view_value.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_charset_detector/flutter_charset_detector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kreader/features/library/library_provider.dart';
import 'package:light_sensor/light_sensor.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:screen_brightness/screen_brightness.dart';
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
  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _itemPositionsListener =
      ItemPositionsListener.create();
  int _firstVisibleLine = 0;
  late double _fontSize;
  Timer? _saveDebounceTimer;

  // EPUB
  EpubController? _epubController;
  Timer? _epubSaveDebounceTimer;

  // 밝기
  double _brightness = 0.5;
  bool _showBrightnessIndicator = false;
  Timer? _brightnessIndicatorTimer;

  // 자동 밝기
  bool _autoBrightnessEnabled = false;
  bool _hasSensor = false;
  double _brightnessOffset = 0.0;
  double _autoComputedBrightness = 0.5;
  StreamSubscription<int>? _luxSub;
  Timer? _luxDebounceTimer;

  @override
  void initState() {
    super.initState();
    // 설정에서 fontSize, brightness, autoBrightness 초기화 (로드 전이면 기본값 사용)
    final settings = ref.read(settingsProvider).valueOrNull;
    _fontSize = settings?.fontSize ?? 16.0;
    _brightness = settings?.brightness ?? 0.5;
    _autoBrightnessEnabled = settings?.autoBrightness ?? false;
    _brightnessOffset = settings?.brightnessOffset ?? 0.0;
    _applyFullScreenMode(settings?.fullScreen ?? false);
    _initAutoBrightness();
    _loadBook();
  }

  void _applyFullScreenMode(bool fullScreen) {
    if (fullScreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  Future<void> _initAutoBrightness() async {
    _hasSensor = await LightSensor.hasSensor();
    if (mounted) setState(() {});
    if (_hasSensor && _autoBrightnessEnabled) {
      _subscribeLuxStream();
    } else {
      ScreenBrightness().setScreenBrightness(_brightness);
    }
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

  void _onItemPositionsChanged() {
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;
    final first = positions.map((p) => p.index).reduce(min);
    if (first != _firstVisibleLine) {
      _firstVisibleLine = first;
      _debounceSaveTxt();
    }
  }

  Future<void> _loadTxtFromBytes(Uint8List bytes, ReadingPosition? pos) async {
    final result = await CharsetDetector.autoDecode(bytes);
    final lines = result.string.split('\n');
    setState(() => _txtLines = lines);

    if (pos != null && pos.progressPercent > 0) {
      final restoreIndex =
          (pos.progressPercent * (lines.length - 1)).round().clamp(0, lines.length - 1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (restoreIndex > 0) _itemScrollController.jumpTo(index: restoreIndex);
      });
    }
    _itemPositionsListener.itemPositions.addListener(_onItemPositionsChanged);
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
    if (_book == null || _txtLines == null) return;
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
    _brightnessIndicatorTimer?.cancel();
    _luxSub?.cancel();
    _luxDebounceTimer?.cancel();
    _itemPositionsListener.itemPositions.removeListener(_onItemPositionsChanged);
    _epubController?.dispose();
    ScreenBrightness().resetScreenBrightness();
    // 전체화면 해제: 다른 화면에서 OS 바가 복원되도록
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 전체화면 설정 변경 감지
    ref.listen<AsyncValue<AppSettings>>(settingsProvider, (prev, next) {
      final prevFs = prev?.valueOrNull?.fullScreen ?? false;
      final nextFs = next.valueOrNull?.fullScreen ?? false;
      if (prevFs != nextFs) _applyFullScreenMode(nextFs);
    });

    final fullScreen =
        ref.watch(settingsProvider).valueOrNull?.fullScreen ?? false;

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

    Widget body = GestureDetector(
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
          if (_controlsVisible)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: _buildBottomBar(),
            ),
          // 왼쪽 가장자리: 위아래 드래그로 밝기 조절
          Positioned(
            top: 0,
            bottom: 0,
            left: 0,
            width: MediaQuery.of(context).size.width * 0.15,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragUpdate: (details) {
                _adjustBrightness(-details.delta.dy / 300);
              },
              onVerticalDragEnd: (_) => _saveBrightness(),
            ),
          ),
          // 밝기 인디케이터
          if (_showBrightnessIndicator)
            Positioned(
              left: 16,
              top: 0,
              bottom: 0,
              child: Center(
                child: _BrightnessIndicator(
                  value: _effectiveBrightness(),
                  isAuto: _autoBrightnessEnabled,
                ),
              ),
            ),
        ],
      ),
    );

    // 전체화면 OFF: SafeArea로 OS 영역 회피
    if (!fullScreen) {
      body = SafeArea(child: body);
    }

    return Scaffold(
      key: _scaffoldKey,
      endDrawer: _epubController != null ? _buildTocDrawer() : null,
      body: body,
    );
  }

  void _scrollPage({required bool forward}) {
    if (_txtLines == null) return;
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;
    final viewportH = MediaQuery.of(context).size.height;
    final fontLineFrac = (_fontSize * 1.7 + 4) / viewportH;

    const dur = Duration(milliseconds: 300);
    const curve = Curves.easeInOut;

    if (forward) {
      final last = positions.reduce((a, b) => a.index > b.index ? a : b);
      _itemScrollController.scrollTo(
        index: last.index,
        alignment: last.itemLeadingEdge - 1.0 + fontLineFrac,
        duration: dur, curve: curve,
      );
    } else {
      final first = positions.reduce((a, b) => a.index < b.index ? a : b);
      _itemScrollController.scrollTo(
        index: first.index,
        alignment: first.itemLeadingEdge + 1.0 - fontLineFrac,
        duration: dur, curve: curve,
      );
    }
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
    return ScrollablePositionedList.builder(
      itemScrollController: _itemScrollController,
      itemPositionsListener: _itemPositionsListener,
      padding: const EdgeInsets.fromLTRB(20, 80, 20, 80),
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
              if (_hasSensor)
                IconButton(
                  icon: Icon(
                    _autoBrightnessEnabled
                        ? Icons.brightness_auto
                        : Icons.brightness_6,
                  ),
                  tooltip: _autoBrightnessEnabled ? '자동 밝기 ON' : '자동 밝기 OFF',
                  onPressed: _toggleAutoMode,
                ),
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

  // ── 페이지 이동 헬퍼 ───────────────────────────────

  double _currentProgress() {
    if (_txtLines != null) {
      final totalLines = _txtLines!.length;
      return totalLines > 1
          ? (_firstVisibleLine / (totalLines - 1)).clamp(0.0, 1.0)
          : 0.0;
    }
    if (_epubController != null) {
      final toc = _epubController!.tableOfContentsListenable.value;
      final value = _epubController!.currentValueListenable.value;
      if (toc.length > 1 && value != null) {
        return ((value.chapterNumber - 1) / (toc.length - 1)).clamp(0.0, 1.0);
      }
    }
    return 0.0;
  }

  int _getTotalItems() {
    if (_txtLines != null) return _txtLines!.length;
    if (_epubController != null) {
      final count = _epubController!.tableOfContentsListenable.value.length;
      return count > 0 ? count : 1;
    }
    return 1;
  }

  int _progressToItem(double progress, int totalItems) {
    if (totalItems <= 1) return 1;
    return (progress * (totalItems - 1)).round() + 1;
  }

  void _navigateTo(double progress) {
    if (_txtLines != null) {
      final totalLines = _txtLines!.length;
      final lineIndex =
          (progress * (totalLines - 1)).round().clamp(0, totalLines - 1);
      _itemScrollController.scrollTo(
        index: lineIndex,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else if (_epubController != null) {
      final toc = _epubController!.tableOfContentsListenable.value;
      if (toc.isNotEmpty) {
        final idx =
            (progress * (toc.length - 1)).round().clamp(0, toc.length - 1);
        _epubController!.jumpTo(index: toc[idx].startIndex);
      }
    }
  }

  // ── 밝기 조절 ───────────────────────────────────────

  double _effectiveBrightness() {
    if (_autoBrightnessEnabled) {
      return (_autoComputedBrightness + _brightnessOffset).clamp(0.0, 1.0);
    }
    return _brightness;
  }

  double _luxToBrightness(int lux) {
    final logVal = log(lux.clamp(0, 10000) + 1) / log(10001);
    return logVal.clamp(0.05, 1.0);
  }

  void _subscribeLuxStream() {
    _luxSub?.cancel();
    _luxSub = LightSensor.luxStream().listen(
      (lux) {
        final newAuto = _luxToBrightness(lux);
        if ((newAuto - _autoComputedBrightness).abs() < 0.02) return;
        _luxDebounceTimer?.cancel();
        _luxDebounceTimer = Timer(const Duration(milliseconds: 300), () {
          if (!mounted) return;
          setState(() => _autoComputedBrightness = newAuto);
          ScreenBrightness().setScreenBrightness(_effectiveBrightness());
        });
      },
      onError: (_) {}, // 에러 시 마지막 유효값 유지
    );
  }

  Future<void> _toggleAutoMode() async {
    final newAuto = !_autoBrightnessEnabled;
    setState(() => _autoBrightnessEnabled = newAuto);
    await ref.read(settingsProvider.notifier).setAutoBrightness(newAuto);

    if (newAuto && _hasSensor) {
      _subscribeLuxStream();
    } else {
      _luxSub?.cancel();
      _luxSub = null;
      _luxDebounceTimer?.cancel();
      ScreenBrightness().setScreenBrightness(_brightness);
    }
  }

  void _adjustBrightness(double delta) {
    if (_autoBrightnessEnabled) {
      // 자동 모드: 오프셋 조절
      final newOffset = (_brightnessOffset + delta).clamp(-1.0, 1.0);
      if (newOffset == _brightnessOffset) return;
      setState(() {
        _brightnessOffset = newOffset;
        _showBrightnessIndicator = true;
      });
      ScreenBrightness().setScreenBrightness(_effectiveBrightness());
    } else {
      // 수동 모드
      final newVal = (_brightness + delta).clamp(0.0, 1.0);
      if (newVal == _brightness) return;
      setState(() {
        _brightness = newVal;
        _showBrightnessIndicator = true;
      });
      ScreenBrightness().setScreenBrightness(_brightness);
    }

    _brightnessIndicatorTimer?.cancel();
    _brightnessIndicatorTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _showBrightnessIndicator = false);
    });
  }

  void _saveBrightness() {
    if (_autoBrightnessEnabled) {
      ref.read(settingsProvider.notifier).setBrightnessOffset(_brightnessOffset);
    } else {
      ref.read(settingsProvider.notifier).setBrightness(_brightness);
    }
  }

  void _showGoToDialog() {
    final isEpub = _epubController != null;
    var sliderValue = _currentProgress();
    final totalItems = _getTotalItems();
    final label = isEpub ? '챕터' : '행';

    final percentCtrl = TextEditingController(
      text: (sliderValue * 100).toStringAsFixed(2),
    );
    final itemCtrl = TextEditingController(
      text: _progressToItem(sliderValue, totalItems).toString(),
    );

    bool syncing = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          void syncFromSlider(double val) {
            if (syncing) return;
            syncing = true;
            sliderValue = val.clamp(0.0, 1.0);
            percentCtrl.text = (sliderValue * 100).toStringAsFixed(2);
            itemCtrl.text =
                _progressToItem(sliderValue, totalItems).toString();
            setModalState(() {});
            syncing = false;
          }

          void syncFromPercent(String text) {
            if (syncing) return;
            final val = double.tryParse(text);
            if (val == null) return;
            syncing = true;
            sliderValue = (val / 100).clamp(0.0, 1.0);
            itemCtrl.text =
                _progressToItem(sliderValue, totalItems).toString();
            setModalState(() {});
            syncing = false;
          }

          void syncFromItem(String text) {
            if (syncing) return;
            final item = int.tryParse(text);
            if (item == null || totalItems <= 1) return;
            syncing = true;
            sliderValue =
                ((item - 1) / (totalItems - 1)).clamp(0.0, 1.0);
            percentCtrl.text = (sliderValue * 100).toStringAsFixed(2);
            setModalState(() {});
            syncing = false;
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              24,
              24,
              MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '페이지 이동',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Slider(
                  value: sliderValue,
                  onChanged: syncFromSlider,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: percentCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: '진행률 (%)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: syncFromPercent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: itemCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: '$label (1~$totalItems)',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: syncFromItem,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('취소'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _navigateTo(sliderValue);
                        },
                        child: const Text('이동'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(() {
      percentCtrl.dispose();
      itemCtrl.dispose();
    });
  }

  Widget _buildBottomBar() {
    Widget bar;
    if (_txtLines != null) {
      final totalLines = _txtLines!.length;
      bar = ValueListenableBuilder<Iterable<ItemPosition>>(
        valueListenable: _itemPositionsListener.itemPositions,
        builder: (context, positions, _) {
          final firstLine = positions.isEmpty
              ? _firstVisibleLine
              : positions.map((p) => p.index).reduce(min);
          final progress = totalLines > 1
              ? (firstLine / (totalLines - 1)).clamp(0.0, 1.0)
              : 0.0;
          return _ReaderStatusBar(
            progress: progress,
            label: '${(progress * 100).toStringAsFixed(2)}%',
            chapterInfo: '${firstLine + 1}/$totalLines행',
          );
        },
      );
    } else if (_epubController != null) {
      bar = ValueListenableBuilder<List<EpubViewChapter>>(
        valueListenable: _epubController!.tableOfContentsListenable,
        builder: (context, toc, _) {
          return ValueListenableBuilder<EpubChapterViewValue?>(
            valueListenable: _epubController!.currentValueListenable,
            builder: (context, value, _) {
              final total = toc.length;
              final current = value?.chapterNumber ?? 0;
              final progress =
                  total > 0 ? (current / total).clamp(0.0, 1.0) : 0.0;
              final chapterInfo = total > 0 ? '$current/$total챕터' : '';
              return _ReaderStatusBar(
                progress: progress,
                label: '${(progress * 100).toStringAsFixed(2)}%',
                chapterInfo: chapterInfo,
              );
            },
          );
        },
      );
    } else {
      return const SizedBox.shrink();
    }

    return GestureDetector(
      onTap: _showGoToDialog,
      behavior: HitTestBehavior.opaque,
      child: bar,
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

class _BrightnessIndicator extends StatelessWidget {
  const _BrightnessIndicator({required this.value, this.isAuto = false});

  final double value;
  final bool isAuto;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isAuto ? Icons.brightness_auto : Icons.brightness_high,
            color: Colors.white70,
            size: 18,
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 100,
            child: RotatedBox(
              quarterTurns: 3,
              child: LinearProgressIndicator(
                value: value,
                backgroundColor: Colors.white24,
                valueColor:
                    const AlwaysStoppedAnimation<Color>(Colors.white70),
                minHeight: 6,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isAuto ? 'AUTO' : '${(value * 100).round()}',
            style: const TextStyle(color: Colors.white70, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _ReaderStatusBar extends StatelessWidget {
  const _ReaderStatusBar({
    required this.progress,
    required this.label,
    this.chapterInfo = '',
  });

  final double progress;
  final String label;
  final String chapterInfo;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black54,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: progress,
                  backgroundColor: Colors.white24,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(Colors.white70),
                  minHeight: 4,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
            if (chapterInfo.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                chapterInfo,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
