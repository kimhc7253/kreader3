import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

import 'package:archive/archive_io.dart';
import 'package:kreader/services/zip_name_decoder.dart';
import 'package:path/path.dart' as p;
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
  final entry = archive.files.cast<ArchiveFile?>().firstWhere(
    (f) => f?.name == args.entryName,
    orElse: () => null,
  );
  if (entry == null) throw Exception('ZIP 내 파일을 찾을 수 없습니다: ${args.entryName}');
  final content = entry.content;
  if (content == null) throw Exception('파일 내용이 비어 있습니다: ${args.entryName}');
  return Uint8List.fromList(content);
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
  String? _entryDisplayName;
  bool _controlsVisible = true;
  String? _loadError;

  // TXT
  List<String>? _txtLines;
  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _itemPositionsListener =
      ItemPositionsListener.create();
  int _firstVisibleLine = 0;
  late double _fontSize;
  late double _lineHeight;
  Timer? _saveDebounceTimer;

  // EPUB
  EpubController? _epubController;
  Timer? _epubSaveDebounceTimer;
  VoidCallback? _epubValueListener;

  // 밝기
  double _brightness = 0.5;
  bool _showBrightnessIndicator = false;
  Timer? _brightnessIndicatorTimer;

  // 자동 스크롤
  static const double _scrollSpeedMin = 5.0;
  static const double _scrollSpeedMax = 200.0;
  static const double _scrollSpeedDefault = 30.0;
  static const double _scrollSpeedSlowMax = 25.0;
  static const double _scrollSpeedNormalMax = 60.0;
  static const double _scrollDragSensitivity = 0.5;
  static const Duration _scrollAnimDuration = Duration(milliseconds: 1500);
  static const double _scrollAnimMultiplier = 1.5; // offset = speed * multiplier

  bool _autoScrollEnabled = false;
  double _autoScrollSpeed = _scrollSpeedDefault;
  int _scrollGeneration = 0; // 중복 체인 방지용
  final ScrollOffsetController _scrollOffsetController = ScrollOffsetController();
  bool _showSpeedIndicator = false;
  Timer? _speedIndicatorTimer;
  bool _manualScrolling = false;
  Timer? _manualScrollResumeTimer;
  // 드래그 방향 감지 (none / horizontal / vertical)
  _DragDir _dragDir = _DragDir.none;
  Offset _dragStart = Offset.zero;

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
    _lineHeight = settings?.lineHeight ?? 1.7;
    _brightness = settings?.brightness ?? 0.5;
    _autoBrightnessEnabled = settings?.autoBrightness ?? false;
    _brightnessOffset = settings?.brightnessOffset ?? 0.0;
    _autoScrollSpeed = settings?.autoScrollSpeed ?? _scrollSpeedDefault;
    _applyFullScreenMode(settings?.fullScreen ?? false);
    _applyOrientation(settings?.readerOrientation ?? ReaderOrientation.auto);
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

  void _applyOrientation(ReaderOrientation orientation) {
    switch (orientation) {
      case ReaderOrientation.portrait:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
      case ReaderOrientation.landscape:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      case ReaderOrientation.auto:
        SystemChrome.setPreferredOrientations([]);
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

      final pos = await storage.getPosition(widget.bookId, entryPath: widget.entryPath);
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
        // ZIP 내 파일명 디코딩 (CP949 등 non-UTF-8 대응)
        final decoded = await decodeZipEntryName(p.basename(widget.entryPath!));
        final displayName = p.basenameWithoutExtension(decoded);
        if (mounted) setState(() => _entryDisplayName = displayName);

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
    _epubValueListener = () {
      _epubSaveDebounceTimer?.cancel();
      _epubSaveDebounceTimer =
          Timer(const Duration(seconds: 1), _saveEpubPosition);
    };
    controller.currentValueListenable.addListener(_epubValueListener!);
  }

  // ── 위치 저장 ──────────────────────────────────────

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

  @override
  void dispose() {
    _scrollGeneration++; // 재귀 Future 체인 명시적 종료
    _speedIndicatorTimer?.cancel();
    _manualScrollResumeTimer?.cancel();
    _saveDebounceTimer?.cancel();
    _epubSaveDebounceTimer?.cancel();
    _brightnessIndicatorTimer?.cancel();
    _luxSub?.cancel();
    _luxDebounceTimer?.cancel();
    _itemPositionsListener.itemPositions.removeListener(_onItemPositionsChanged);
    if (_epubValueListener != null) {
      _epubController?.currentValueListenable.removeListener(_epubValueListener!);
    }
    _epubController?.dispose();
    ScreenBrightness().resetScreenBrightness();
    // 전체화면·방향 해제: 다른 화면에서 복원되도록
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 전체화면·방향 설정 변경 감지
    ref.listen<AsyncValue<AppSettings>>(settingsProvider, (prev, next) {
      final prevFs = prev?.valueOrNull?.fullScreen ?? false;
      final nextFs = next.valueOrNull?.fullScreen ?? false;
      if (prevFs != nextFs) _applyFullScreenMode(nextFs);
      final prevOr = prev?.valueOrNull?.readerOrientation ?? ReaderOrientation.auto;
      final nextOr = next.valueOrNull?.readerOrientation ?? ReaderOrientation.auto;
      if (prevOr != nextOr) _applyOrientation(nextOr);
    });

    final fullScreen =
        ref.watch(settingsProvider).valueOrNull?.fullScreen ?? false;
    final theme =
        ref.watch(settingsProvider).valueOrNull?.theme ?? AppTheme.light;
    final tc = _readerThemeColors(theme);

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

    final tapLayout = ref.read(settingsProvider).valueOrNull?.tapLayout ??
        TapLayout.leftRight;

    Widget body = GestureDetector(
      onTapUp: (details) {
        // 자동 스크롤 중 터치 → 일시정지 + 팝업
        if (_autoScrollEnabled) {
          _stopAutoScroll();
          _showAutoScrollPauseDialog();
          return;
        }
        final size = MediaQuery.of(context).size;
        if (tapLayout == TapLayout.leftRight) {
          if (_txtLines != null) {
            final x = details.localPosition.dx;
            if (x < size.width * 0.25) {
              _scrollPage(forward: false);
              return;
            } else if (x > size.width * 0.75) {
              _scrollPage(forward: true);
              return;
            }
          }
        } else {
          // topBottom: 상 50% → 메뉴, 중 25% → 이전, 하 25% → 다음
          final y = details.localPosition.dy;
          if (y > size.height * 0.75) {
            _scrollPage(forward: true);
            return;
          } else if (y > size.height * 0.5) {
            _scrollPage(forward: false);
            return;
          }
          // 상 50%: 메뉴 토글 (fall-through)
        }
        setState(() => _controlsVisible = !_controlsVisible);
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _autoScrollEnabled
            ? (e) {
                _dragDir = _DragDir.none;
                _dragStart = e.position;
              }
            : null,
        onPointerMove: _autoScrollEnabled
            ? (e) {
                if (_dragDir == _DragDir.none) {
                  final d = e.position - _dragStart;
                  if (d.distance < 8) return;
                  _dragDir = d.dx.abs() >= d.dy.abs()
                      ? _DragDir.horizontal
                      : _DragDir.vertical;
                  if (_dragDir == _DragDir.vertical && !_manualScrolling) {
                    // 수직 드래그 감지 → 자동 스크롤 일시정지
                    _manualScrolling = true;
                    _scrollGeneration++;
                    _scrollOffsetController.animateScroll(
                        offset: 0, duration: Duration.zero);
                    _manualScrollResumeTimer?.cancel();
                  }
                }
                if (_dragDir == _DragDir.horizontal) {
                  final newSpeed =
                      (_autoScrollSpeed + e.delta.dx * _scrollDragSensitivity).clamp(_scrollSpeedMin, _scrollSpeedMax);
                  if ((newSpeed - _autoScrollSpeed).abs() > 0.1) {
                    setState(() {
                      _autoScrollSpeed = newSpeed;
                      _showSpeedIndicator = true;
                    });
                    _speedIndicatorTimer?.cancel();
                  }
                }
              }
            : null,
        onPointerUp: _autoScrollEnabled
            ? (_) {
                if (_dragDir == _DragDir.horizontal) {
                  ref
                      .read(settingsProvider.notifier)
                      .setAutoScrollSpeed(_autoScrollSpeed);
                  _startAutoScroll();
                  _speedIndicatorTimer?.cancel();
                  _speedIndicatorTimer =
                      Timer(_scrollAnimDuration, () {
                    if (mounted) setState(() => _showSpeedIndicator = false);
                  });
                } else if (_dragDir == _DragDir.vertical) {
                  // 수동 스크롤 끝 → fling 완료 후 자동 스크롤 재개
                  _manualScrollResumeTimer?.cancel();
                  _manualScrollResumeTimer =
                      Timer(const Duration(milliseconds: 800), () {
                    if (mounted && _autoScrollEnabled && _manualScrolling) {
                      _manualScrolling = false;
                      _startAutoScroll();
                    }
                  });
                }
                _dragDir = _DragDir.none;
              }
            : null,
        child: Stack(
          children: [
            _buildReader(tc),
            if (_controlsVisible) _buildTopBar(context, tc),
            if (_controlsVisible)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: _buildBottomBar(tc),
              ),
            // 자동 스크롤 속도 인디케이터
            if (_showSpeedIndicator) _buildSpeedIndicator(tc),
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
        ),   // Stack
      ),     // Listener
    );       // GestureDetector

    // 전체화면 OFF: SafeArea로 OS 영역 회피
    if (!fullScreen) {
      body = SafeArea(child: body);
    }

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: tc.contentBg,
      endDrawer: _epubController != null ? _buildTocDrawer(tc) : null,
      body: body,
    );
  }

  void _scrollPage({required bool forward}) {
    if (_txtLines == null) return;
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;
    final viewportH = MediaQuery.of(context).size.height;
    final fontLineFrac = (_fontSize * _lineHeight + 4) / viewportH;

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

  Widget _buildReader(_ReaderThemeColors tc) {
    if (_txtLines != null) {
      return ColoredBox(
        color: tc.contentBg,
        child: GestureDetector(
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            if (velocity < -300) {
              _scrollPage(forward: true);
            } else if (velocity > 300) {
              _scrollPage(forward: false);
            }
          },
          child: _buildTxtReader(tc),
        ),
      );
    }
    if (_epubController != null) {
      return EpubView(controller: _epubController!);
    }
    return const Center(child: CircularProgressIndicator());
  }

  Widget _buildTxtReader(_ReaderThemeColors tc) {
    final lines = _txtLines!;
    return ScrollablePositionedList.builder(
      itemScrollController: _itemScrollController,
      itemPositionsListener: _itemPositionsListener,
      scrollOffsetController: _scrollOffsetController,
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
                  style: TextStyle(
                      fontSize: _fontSize, height: _lineHeight, color: tc.textColor),
                ),
              );
      },
    );
  }

  Widget _buildTopBar(BuildContext context, _ReaderThemeColors tc) {
    return SafeArea(
      child: Column(
        children: [
          AppBar(
            backgroundColor: tc.barBg,
            foregroundColor: tc.barFg,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
            toolbarHeight: 48,
            titleSpacing: 0,
            leadingWidth: 40,
            title: Stack(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 24),
                    child: Text(
                      _entryDisplayName ?? _book!.title,
                      style: const TextStyle(fontSize: 17),
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 24,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          tc.barBg.withValues(alpha: 0),
                          tc.barBg,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              const SizedBox(width: 8),
              if (_hasSensor)
                SizedBox(
                  width: 36,
                  height: 48,
                  child: IconButton(
                    icon: Icon(
                      _autoBrightnessEnabled
                          ? Icons.brightness_auto
                          : Icons.brightness_6,
                    ),
                    tooltip: _autoBrightnessEnabled ? '자동 밝기 ON' : '자동 밝기 OFF',
                    padding: EdgeInsets.zero,
                    onPressed: _toggleAutoMode,
                  ),
                ),
              if (_txtLines != null)
                SizedBox(
                  width: 36,
                  height: 48,
                  child: IconButton(
                    icon: Icon(
                      _autoScrollEnabled
                          ? Icons.pause_circle_outline
                          : Icons.play_circle_outline,
                      color: _autoScrollEnabled ? tc.progressColor : null,
                    ),
                    tooltip: _autoScrollEnabled ? '자동 스크롤 중지' : '자동 스크롤',
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      if (_autoScrollEnabled) {
                        _stopAutoScroll();
                      } else {
                        _showAutoScrollSpeedSheet();
                      }
                    },
                    onLongPress: _showAutoScrollSpeedSheet,
                  ),
                ),
              if (_txtLines != null)
                SizedBox(
                  width: 36,
                  height: 48,
                  child: IconButton(
                    icon: const Icon(Icons.text_fields),
                    padding: EdgeInsets.zero,
                    onPressed: _showFontSizeDialog,
                  ),
                ),
              if (_epubController != null)
                SizedBox(
                  width: 36,
                  height: 48,
                  child: IconButton(
                    icon: const Icon(Icons.list),
                    tooltip: '목차',
                    padding: EdgeInsets.zero,
                    onPressed: () =>
                        _scaffoldKey.currentState?.openEndDrawer(),
                  ),
                ),
              const SizedBox(width: 8),
            ],
          ),
          if (tc.barBorder != Colors.transparent)
            Container(height: 1, color: tc.barBorder),
        ],
      ),
    );
  }

  Widget _buildTocDrawer(_ReaderThemeColors tc) {
    return Drawer(
      backgroundColor: tc.contentBg,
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
                        color: isSub
                            ? tc.textColor.withValues(alpha: 0.6)
                            : tc.textColor,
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

  // ── 자동 스크롤 ────────────────────────────────────

  void _startAutoScroll() {
    if (_txtLines == null) return; // EPUB 등 미지원 형식 방어
    if (!mounted) return;
    final generation = ++_scrollGeneration; // 이전 체인 무효화
    setState(() {
      _autoScrollEnabled = true;
      _controlsVisible = false;
    });

    // animateScroll Future 완료 후 재귀 호출 — 겹침 없는 연속 스크롤
    void scroll() {
      if (!mounted || !_autoScrollEnabled || _scrollGeneration != generation) return;
      final positions = _itemPositionsListener.itemPositions.value;
      if (positions.isNotEmpty) {
        final first = positions.map((p) => p.index).reduce(min);
        if (first >= _txtLines!.length - 1) {
          _stopAutoScroll();
          return;
        }
      }
      _scrollOffsetController
          .animateScroll(
            offset: _autoScrollSpeed * _scrollAnimMultiplier,
            duration: _scrollAnimDuration,
            curve: Curves.linear,
          )
          .then((_) => scroll());
    }

    scroll();
  }

  void _stopAutoScroll() {
    _manualScrollResumeTimer?.cancel();
    _manualScrolling = false;
    // 진행 중인 애니메이션 즉시 중단
    _scrollOffsetController.animateScroll(
        offset: 0, duration: Duration.zero);
    if (mounted) setState(() => _autoScrollEnabled = false);
  }

  void _showAutoScrollPauseDialog() {
    final tc = _readerThemeColors(
        ref.read(settingsProvider).valueOrNull?.theme ?? AppTheme.light);
    bool stoppedByUser = false;
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: tc.sheetBg,
        title: Text('자동 스크롤 일시정지',
            style: TextStyle(color: tc.barFg, fontSize: 16)),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            child: const Text('자동 스크롤 중지',
                style: TextStyle(color: Colors.red, fontSize: 15)),
            onPressed: () {
              stoppedByUser = true;
              Navigator.pop(ctx);
            },
          ),
        ],
      ),
    ).then((_) {
      // 버튼 외 영역 탭으로 닫힌 경우 → 자동 스크롤 재개
      if (!stoppedByUser && mounted) {
        _startAutoScroll();
      }
    });
  }

  Widget _buildSpeedIndicator(_ReaderThemeColors tc) {
    final speed = _autoScrollSpeed;
    final ratio = (speed - _scrollSpeedMin) / (_scrollSpeedMax - _scrollSpeedMin);
    final label = speed <= _scrollSpeedSlowMax
        ? '느림'
        : speed <= _scrollSpeedNormalMax
            ? '보통'
            : '빠름';

    return Positioned(
      left: 24,
      right: 24,
      bottom: 80,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: tc.sheetBg.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('자동 스크롤 속도',
                      style: TextStyle(
                          fontSize: 13,
                          color: tc.barFg.withValues(alpha: 0.7))),
                  Text('$label  ${speed.round()} px/s',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: tc.progressColor)),
                ],
              ),
              const SizedBox(height: 10),
              // 슬라이더 바
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 6,
                  backgroundColor: tc.barFg.withValues(alpha: 0.15),
                  valueColor:
                      AlwaysStoppedAnimation<Color>(tc.progressColor),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('5', style: TextStyle(fontSize: 11, color: tc.barFg.withValues(alpha: 0.4))),
                  Text('200', style: TextStyle(fontSize: 11, color: tc.barFg.withValues(alpha: 0.4))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAutoScrollSpeedSheet() {
    var speed = _autoScrollSpeed;
    final tc = _readerThemeColors(
        ref.read(settingsProvider).valueOrNull?.theme ?? AppTheme.light);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: tc.sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            24, 24, 24, MediaQuery.of(context).padding.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40, height: 4,
                  decoration: BoxDecoration(
                    color: tc.barFg.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('자동 스크롤 속도',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: tc.barFg)),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: Icon(Icons.close, color: tc.barFg.withValues(alpha: 0.5)),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('느림', style: TextStyle(fontSize: 12, color: tc.barFg.withValues(alpha: 0.5))),
                  Text(
                    speed <= _scrollSpeedSlowMax ? '느림' : speed <= _scrollSpeedNormalMax ? '보통' : '빠름',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tc.progressColor),
                  ),
                  Text('빠름', style: TextStyle(fontSize: 12, color: tc.barFg.withValues(alpha: 0.5))),
                ],
              ),
              Slider(
                value: speed,
                min: _scrollSpeedMin,
                max: _scrollSpeedMax,
                divisions: 39,
                activeColor: tc.progressColor,
                onChanged: (v) => setModalState(() => speed = v),
                onChangeEnd: (v) {
                  setState(() => _autoScrollSpeed = v);
                  ref.read(settingsProvider.notifier).setAutoScrollSpeed(v);
                  if (_autoScrollEnabled) {
                    _startAutoScroll(); // 속도 변경 시 재시작
                  }
                },
              ),
              Text(
                '${speed.toStringAsFixed(0)} px/s',
                style: TextStyle(fontSize: 12, color: tc.barFg.withValues(alpha: 0.5)),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _autoScrollEnabled
                        ? Colors.red.shade400
                        : tc.progressColor,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: Icon(_autoScrollEnabled ? Icons.stop_circle_outlined : Icons.play_circle_outline),
                  label: Text(_autoScrollEnabled ? '자동 스크롤 중지' : '자동 스크롤 시작',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (_autoScrollEnabled) {
                      _stopAutoScroll();
                    } else {
                      _startAutoScroll();
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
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

    final tc = _readerThemeColors(
        ref.read(settingsProvider).valueOrNull?.theme ?? AppTheme.light);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: tc.sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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

          const fieldBorder = OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(10)),
          );

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              24,
              20,
              MediaQuery.of(context).viewInsets.bottom +
                  MediaQuery.of(context).padding.bottom +
                  20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 헤더: 타이틀 + 닫기 버튼
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      '페이지 이동',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8F6F1),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(Icons.close,
                            size: 18, color: Color(0xFF636366)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Slider(
                  value: sliderValue,
                  onChanged: syncFromSlider,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: percentCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: '진행률 (%)',
                          floatingLabelBehavior:
                              FloatingLabelBehavior.always,
                          border: fieldBorder,
                          enabledBorder: fieldBorder,
                          focusedBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.all(Radius.circular(10)),
                            borderSide: BorderSide(
                                color: Color(0xFF3730A3), width: 1.5),
                          ),
                          isDense: true,
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 12, vertical: 14),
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
                          floatingLabelBehavior:
                              FloatingLabelBehavior.always,
                          border: fieldBorder,
                          enabledBorder: fieldBorder,
                          focusedBorder: const OutlineInputBorder(
                            borderRadius:
                                BorderRadius.all(Radius.circular(10)),
                            borderSide: BorderSide(
                                color: Color(0xFF3730A3), width: 1.5),
                          ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 14),
                        ),
                        onChanged: syncFromItem,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('취소'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _navigateTo(sliderValue);
                          },
                          child: const Text('이동'),
                        ),
                      ),
                    ],
                  ),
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

  Widget _buildBottomBar(_ReaderThemeColors tc) {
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
            barColor: tc.barBg,
            progressColor: tc.progressColor,
            textColor: tc.barFg,
            borderColor: tc.barBorder,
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
              final progress = total > 1
                  ? ((current - 1) / (total - 1)).clamp(0.0, 1.0)
                  : 0.0;
              final chapterInfo = total > 0 ? '$current/$total챕터' : '';
              return _ReaderStatusBar(
                progress: progress,
                label: '${(progress * 100).toStringAsFixed(2)}%',
                chapterInfo: chapterInfo,
                barColor: tc.barBg,
                progressColor: tc.progressColor,
                textColor: tc.barFg,
                borderColor: tc.barBorder,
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
    final tc = _readerThemeColors(
        ref.read(settingsProvider).valueOrNull?.theme ?? AppTheme.light);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: tc.sheetBg,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            24,
            24,
            MediaQuery.of(context).padding.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('글자 크기',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  Text('${_fontSize.round()}pt'),
                ],
              ),
              Slider(
                value: _fontSize,
                min: 12,
                max: 32,
                divisions: 20,
                label: '${_fontSize.round()}pt',
                onChanged: (v) {
                  setModalState(() {});
                  setState(() => _fontSize = v);
                  ref.read(settingsProvider.notifier).setFontSize(v);
                },
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('줄간격',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(_lineHeight.toStringAsFixed(1)),
                ],
              ),
              Slider(
                value: _lineHeight,
                min: 1.0,
                max: 2.5,
                divisions: 15,
                label: _lineHeight.toStringAsFixed(1),
                onChanged: (v) {
                  setModalState(() {});
                  setState(() => _lineHeight = v);
                  ref.read(settingsProvider.notifier).setLineHeight(v);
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
    this.barColor = const Color(0x8A000000),
    this.progressColor = const Color(0xB3FFFFFF),
    this.textColor = const Color(0xFFFFFFFF),
    this.borderColor = Colors.transparent,
  });

  final double progress;
  final String label;
  final String chapterInfo;
  final Color barColor;
  final Color progressColor;
  final Color textColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: barColor,
        border: borderColor != Colors.transparent
            ? Border(top: BorderSide(color: borderColor, width: 1))
            : null,
      ),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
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
                  valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                  minHeight: 4,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(color: textColor, fontSize: 12),
            ),
            if (chapterInfo.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                chapterInfo,
                style: TextStyle(
                    color: textColor.withValues(alpha: 0.7), fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── 리더 테마 색상 ──────────────────────────────────

enum _DragDir { none, horizontal, vertical }

class _ReaderThemeColors {
  const _ReaderThemeColors({
    required this.barBg,
    required this.contentBg,
    required this.textColor,
    required this.progressColor,
    required this.barFg,
    this.barBorder = Colors.transparent,
    Color? sheetBg,
  }) : sheetBg = sheetBg ?? contentBg;

  final Color barBg;
  final Color contentBg;
  final Color textColor;
  final Color progressColor;
  final Color barFg;
  /// 상단/하단 바와 컨텐츠 사이 구분선 색상
  final Color barBorder;
  /// 바텀시트 배경색 (기본값: contentBg)
  final Color sheetBg;
}

_ReaderThemeColors _readerThemeColors(AppTheme theme) {
  switch (theme) {
    case AppTheme.light:
      return const _ReaderThemeColors(
        barBg: Color(0xFF161618),
        contentBg: Color(0xFFFFFDF8),
        textColor: Color(0xFF1C1C1E),
        progressColor: Color(0xFF7C8CF8),
        barFg: Color(0xFFFFFFFF),
      );
    case AppTheme.dark:
      return const _ReaderThemeColors(
        barBg: Color(0xFF2C2C2E),
        contentBg: Color(0xFF111113),
        textColor: Color(0xFFD4D4D8),
        progressColor: Color(0xFF7C8CF8),
        barFg: Color(0xFFF2F2F7),
        barBorder: Color(0xFF2C2C2E),
        sheetBg: Color(0xFF2C2C2E),
      );
    case AppTheme.sepia:
      return const _ReaderThemeColors(
        barBg: Color(0xFF2C1810),
        contentBg: Color(0xFFFBF5E6),
        textColor: Color(0xFF3D2B1A),
        progressColor: Color(0xFF8B6B4A),
        barFg: Color(0xFFEDE0C8),
      );
  }
}
