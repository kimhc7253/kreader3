import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kreader/features/library/library_provider.dart';
import 'package:kreader/features/settings/settings_provider.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:path/path.dart' as p;

enum _BrowserMode { pick, folderSelect }

// ── 테마 색상 ──────────────────────────────────────────

class _FbColors {
  const _FbColors({
    required this.bg,
    required this.barBg,
    required this.barBorder,
    required this.itemBg,
    required this.selectedItemBg,
    required this.selectedBorder,
    required this.divider,
    required this.titleColor,
    required this.subtitleColor,
    required this.iconColor,
    required this.disabledColor,
  });
  final Color bg;
  final Color barBg;
  final Color barBorder;
  final Color itemBg;
  final Color selectedItemBg;
  final Color selectedBorder;
  final Color divider;
  final Color titleColor;
  final Color subtitleColor;
  final Color iconColor;
  final Color disabledColor;
}

_FbColors _fbColors(AppTheme theme) {
  switch (theme) {
    case AppTheme.light:
      return const _FbColors(
        bg: Color(0xFFF8F6F1),
        barBg: Color(0xFFFFFFFF),
        barBorder: Color(0xFFE5E2DC),
        itemBg: Color(0xFFFFFFFF),
        selectedItemBg: Color(0xFFE8F0FE),
        selectedBorder: Color(0xFF1A73E8),
        divider: Color(0xFFE5E2DC),
        titleColor: Color(0xFF111118),
        subtitleColor: Color(0xFF6B6B80),
        iconColor: Color(0xFF6B6B80),
        disabledColor: Color(0xFFBBBBCC),
      );
    case AppTheme.dark:
      return const _FbColors(
        bg: Color(0xFF111113),
        barBg: Color(0xFF2C2C2E),
        barBorder: Color(0xFF3A3A3C),
        itemBg: Color(0xFF111113),
        selectedItemBg: Color(0x260A84FF),
        selectedBorder: Color(0xFF0A84FF),
        divider: Color(0xFF2C2C2E),
        titleColor: Color(0xFFF2F2F7),
        subtitleColor: Color(0xFF8E8E93),
        iconColor: Color(0xFF8E8E93),
        disabledColor: Color(0xFF3A3A3C),
      );
    case AppTheme.sepia:
      return const _FbColors(
        bg: Color(0xFFF5EDD6),
        barBg: Color(0xFFFBF5E6),
        barBorder: Color(0xFFD4C8A8),
        itemBg: Color(0xFFFBF5E6),
        selectedItemBg: Color(0xFFE8DCC8),
        selectedBorder: Color(0xFF8B6914),
        divider: Color(0xFFD4C8A8),
        titleColor: Color(0xFF3D2B1A),
        subtitleColor: Color(0xFF7A5C3E),
        iconColor: Color(0xFF7A5C3E),
        disabledColor: Color(0xFFCCBB99),
      );
  }
}

IconData _iconForEntity(FileSystemEntity entity) {
  if (entity is Directory) return Symbols.folder;
  final ext = p.extension(entity.path).toLowerCase();
  switch (ext) {
    case '.epub':
      return Symbols.menu_book;
    case '.zip':
      return Symbols.folder_zip;
    default:
      return Symbols.article;
  }
}

bool _isPickableFile(FileSystemEntity entity) {
  if (entity is Directory) return false;
  final ext = p.extension(entity.path).toLowerCase();
  return ext == '.txt' || ext == '.epub' || ext == '.zip';
}

// ── 화면 ──────────────────────────────────────────────

class FileBrowserScreen extends ConsumerStatefulWidget {
  const FileBrowserScreen({
    super.key,
    _BrowserMode mode = _BrowserMode.pick,
    String? initialPath,
    void Function(String filePath)? onFilePicked,
  })  : _mode = mode,
        _initialPath = initialPath,
        _onFilePicked = onFilePicked;

  final _BrowserMode _mode;
  final String? _initialPath;
  final void Function(String filePath)? _onFilePicked;

  @override
  ConsumerState<FileBrowserScreen> createState() => _FileBrowserScreenState();
}

class _FileBrowserScreenState extends ConsumerState<FileBrowserScreen> {
  static const String _rootPath = '/storage/emulated/0';

  late String _currentPath;
  List<FileSystemEntity> _entries = [];
  bool _loading = true;
  bool _selectionMode = false;
  final Set<String> _selected = {};

  static const String _lastPathKey = 'fileBrowserLastPath';

  @override
  void initState() {
    super.initState();
    if (widget._initialPath != null) {
      _loadDirectory(widget._initialPath!);
    } else {
      _initPath();
    }
  }

  Future<void> _initPath() async {
    String? saved;
    if (widget._mode == _BrowserMode.pick) {
      saved = await ref.read(storageServiceProvider).getSetting(_lastPathKey);
    }
    if (saved != null && Directory(saved).existsSync()) {
      _loadDirectory(saved);
    } else {
      final fallback = Directory('$_rootPath/Download').existsSync()
          ? '$_rootPath/Download'
          : _rootPath;
      _loadDirectory(fallback);
    }
  }

  void _loadDirectory(String path) {
    setState(() {
      _loading = true;
      _entries = [];
      _selected.clear();
      _selectionMode = false;
    });
    try {
      final dir = Directory(path);
      if (!dir.existsSync()) {
        _loadDirectory(_rootPath);
        return;
      }
      final list = dir.listSync(followLinks: false)
        ..sort((a, b) {
          final aIsDir = a is Directory;
          final bIsDir = b is Directory;
          if (aIsDir != bIsDir) return aIsDir ? -1 : 1;
          return p
              .basename(a.path)
              .toLowerCase()
              .compareTo(p.basename(b.path).toLowerCase());
        });
      setState(() {
        _currentPath = path;
        _entries = list
            .where((e) => !p.basename(e.path).startsWith('.'))
            .toList();
        _loading = false;
      });
      if (widget._mode == _BrowserMode.pick) {
        ref.read(storageServiceProvider).setSetting(_lastPathKey, path);
      }
    } catch (_) {
      setState(() {
        _currentPath = path;
        _loading = false;
      });
    }
  }

  bool get _canGoUp => _currentPath != _rootPath;

  bool _handlePop() {
    if (_selectionMode) {
      setState(() {
        _selectionMode = false;
        _selected.clear();
      });
      return false;
    }
    if (_canGoUp) {
      _loadDirectory(p.dirname(_currentPath));
      return false;
    }
    return true;
  }

  void _onItemTap(FileSystemEntity entity) {
    if (entity is Directory) {
      if (_selectionMode) return;
      _loadDirectory(entity.path);
    } else {
      if (_selectionMode) {
        _toggleSelection(entity.path);
      } else if (widget._mode == _BrowserMode.pick &&
          _isPickableFile(entity)) {
        if (widget._onFilePicked != null) {
          widget._onFilePicked!(entity.path);
        } else {
          Navigator.pop(context, entity.path);
        }
      }
    }
  }

  void _onItemLongPress(FileSystemEntity entity) {
    if (entity is Directory) return;
    if (widget._mode == _BrowserMode.folderSelect) return;
    if (!_isPickableFile(entity)) return;
    setState(() {
      _selectionMode = true;
      _selected.add(entity.path);
    });
  }

  void _toggleSelection(String path) {
    setState(() {
      if (_selected.contains(path)) {
        _selected.remove(path);
        if (_selected.isEmpty) _selectionMode = false;
      } else {
        _selected.add(path);
      }
    });
  }

  Future<void> _deleteSelected() async {
    final toDelete = List<String>.from(_selected);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('파일 삭제'),
        content: Text(
            '선택한 ${toDelete.length}개 파일을 영구 삭제할까요?\n이 작업은 되돌릴 수 없습니다.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('삭제',
                style: TextStyle(color: Color(0xFFFF453A))),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final storage = ref.read(storageServiceProvider);
    for (final path in toDelete) {
      try {
        final book = await storage.getBookByFilePath(path);
        if (book != null) await storage.deleteBook(book.id);
        File(path).deleteSync();
      } catch (_) {}
    }
    _loadDirectory(_currentPath);
  }

  Future<void> _moveSelected() async {
    final destPath = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => FileBrowserScreen(
          mode: _BrowserMode.folderSelect,
          initialPath: _currentPath,
        ),
      ),
    );
    if (destPath == null || !mounted) return;
    final storage = ref.read(storageServiceProvider);
    for (final fromPath in List<String>.from(_selected)) {
      final fileName = p.basename(fromPath);
      final toPath = p.join(destPath, fileName);
      if (fromPath == toPath) continue;
      try {
        final book = await storage.getBookByFilePath(fromPath);
        try {
          File(fromPath).renameSync(toPath);
        } catch (_) {
          File(fromPath).copySync(toPath);
          File(fromPath).deleteSync();
        }
        if (book != null) {
          await storage.updateBookFilePath(
              book.id, toPath, p.basenameWithoutExtension(toPath));
        }
      } catch (_) {}
    }
    _loadDirectory(_currentPath);
  }

  Future<void> _renameSelected() async {
    if (_selected.length != 1) return;
    final path = _selected.first;
    final ext = p.extension(path);
    final currentName = p.basenameWithoutExtension(path);
    final controller = TextEditingController(text: currentName);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('이름 변경'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: '새 이름', suffixText: ext),
          onSubmitted: (v) {
            final t = v.trim();
            if (t.isNotEmpty) Navigator.pop(ctx, t);
          },
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('취소')),
          TextButton(
            onPressed: () {
              final t = controller.text.trim();
              if (t.isNotEmpty) Navigator.pop(ctx, t);
            },
            child: const Text('확인'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (newName == null || newName.isEmpty || newName == currentName ||
        !mounted) return;
    final dir = p.dirname(path);
    final newPath = p.join(dir, '$newName$ext');
    try {
      final storage = ref.read(storageServiceProvider);
      final book = await storage.getBookByFilePath(path);
      File(path).renameSync(newPath);
      if (book != null) {
        await storage.updateBookFilePath(book.id, newPath, newName);
      }
    } catch (_) {}
    _loadDirectory(_currentPath);
  }

  @override
  Widget build(BuildContext context) {
    final appTheme =
        ref.watch(settingsProvider).valueOrNull?.theme ?? AppTheme.dark;
    final sc = _fbColors(appTheme);
    final isFolderSelect = widget._mode == _BrowserMode.folderSelect;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_handlePop() && widget._onFilePicked == null) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: sc.bg,
        appBar: _selectionMode
            ? _buildSelectionBar(sc)
            : _buildNormalBar(sc, isFolderSelect),
        body: Column(
          children: [
            Expanded(child: _buildList(sc, isFolderSelect)),
            if (isFolderSelect) _buildFolderConfirmBar(sc),
            if (_selectionMode) _buildActionBar(sc),
          ],
        ),
      ),
    );
  }

  /// /storage/emulated/0/foo/bar → [('/', root), ('foo', root/foo), ('bar', root/foo/bar)]
  List<(String, String)> _breadcrumbSegments() {
    final segments = <(String, String)>[('/', _rootPath)];
    final relative = _currentPath.startsWith(_rootPath)
        ? _currentPath.substring(_rootPath.length)
        : _currentPath;
    String cumPath = _rootPath;
    for (final part in relative.split('/')) {
      if (part.isEmpty) continue;
      cumPath = '$cumPath/$part';
      segments.add((part, cumPath));
    }
    return segments;
  }

  Widget _buildBreadcrumb(_FbColors sc) {
    final segments = _breadcrumbSegments();
    final accent = Theme.of(context).colorScheme.primary;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (int i = 0; i < segments.length; i++) ...[
            if (i > 0)
              Icon(Icons.chevron_right, size: 14, color: sc.subtitleColor),
            GestureDetector(
              onTap: i < segments.length - 1
                  ? () => _loadDirectory(segments[i].$2)
                  : null,
              child: Text(
                segments[i].$1,
                style: TextStyle(
                  fontSize: 12,
                  color: i == segments.length - 1 ? sc.titleColor : accent,
                  fontWeight: i == segments.length - 1
                      ? FontWeight.w600
                      : FontWeight.normal,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  PreferredSizeWidget _buildNormalBar(_FbColors sc, bool isFolderSelect) {
    return AppBar(
      backgroundColor: sc.barBg,
      foregroundColor: sc.titleColor,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isFolderSelect ? '이동할 폴더 선택' : '파일 브라우저',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          _buildBreadcrumb(sc),
        ],
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: sc.barBorder),
      ),
    );
  }

  PreferredSizeWidget _buildSelectionBar(_FbColors sc) {
    return AppBar(
      backgroundColor: sc.barBg,
      foregroundColor: sc.titleColor,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      title: Text(
        '${_selected.length}개 선택됨',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() {
            _selectionMode = false;
            _selected.clear();
          }),
          child: Text('취소',
              style: TextStyle(color: Theme.of(context).colorScheme.primary)),
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: sc.barBorder),
      ),
    );
  }

  Widget _buildList(_FbColors sc, bool isFolderSelect) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_entries.isEmpty) {
      return Center(
        child: Text('비어 있음', style: TextStyle(color: sc.subtitleColor)),
      );
    }
    return ListView.builder(
      itemCount: _entries.length,
      itemBuilder: (context, i) =>
          _buildItem(_entries[i], sc, isFolderSelect),
    );
  }

  Widget _buildItem(
      FileSystemEntity entity, _FbColors sc, bool isFolderSelect) {
    final name = p.basename(entity.path);
    final isDir = entity is Directory;
    final isSelected = _selected.contains(entity.path);
    final isPickable = _isPickableFile(entity);
    final isDimmed =
        isFolderSelect && !isDir; // 폴더 선택 모드에서 파일은 희미하게

    final bg = isSelected ? sc.selectedItemBg : sc.itemBg;
    final borderColor = isSelected ? sc.selectedBorder : sc.divider;

    return GestureDetector(
      onTap: () => _onItemTap(entity),
      onLongPress: () => _onItemLongPress(entity),
      child: Container(
        color: bg,
        child: Column(
          children: [
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
              child: SizedBox(
                height: 56,
                child: Row(
                  children: [
                    if (_selectionMode && !isDir)
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected
                                ? Theme.of(context).colorScheme.primary
                                : sc.divider,
                          ),
                          child: isSelected
                              ? const Icon(Icons.check,
                                  size: 14, color: Colors.white)
                              : null,
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Icon(
                          _iconForEntity(entity),
                          size: 22,
                          color: isDimmed
                              ? sc.disabledColor
                              : isDir
                                  ? sc.subtitleColor
                                  : sc.iconColor,
                        ),
                      ),
                    Expanded(
                      child: Text(
                        name,
                        style: TextStyle(
                          fontSize: 15,
                          color: isDimmed
                              ? sc.disabledColor
                              : !isPickable && !isDir
                                  ? sc.subtitleColor
                                  : sc.titleColor,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isDir)
                      Icon(Icons.chevron_right,
                          size: 20, color: sc.subtitleColor),
                  ],
                ),
              ),
            ),
            Container(
                height: 1,
                margin: const EdgeInsets.only(left: 50),
                color: borderColor),
          ],
        ),
      ),
    );
  }

  Widget _buildFolderConfirmBar(_FbColors sc) {
    return Container(
      color: sc.barBg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(height: 1, color: sc.barBorder),
          SafeArea(
            top: false,
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, _currentPath),
                  child: const Text('여기로 이동'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionBar(_FbColors sc) {
    const red = Color(0xFFFF453A);
    final white = sc.titleColor;
    final disabled = sc.disabledColor;
    final canRename = _selected.length == 1;

    return Container(
      color: sc.barBg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(height: 1, color: sc.barBorder),
          SafeArea(
            top: false,
            child: SizedBox(
              height: 64,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _actionBtn(
                      icon: Symbols.delete,
                      label: '삭제',
                      color: red,
                      onTap: _deleteSelected),
                  _actionBtn(
                      icon: Symbols.drive_file_move,
                      label: '이동',
                      color: white,
                      onTap: _moveSelected),
                  _actionBtn(
                      icon: Symbols.edit,
                      label: '이름변경',
                      color: canRename ? white : disabled,
                      onTap: canRename ? _renameSelected : null),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionBtn({
    required IconData icon,
    required String label,
    required Color color,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 80,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 24, color: color),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 12, color: color)),
          ],
        ),
      ),
    );
  }
}
