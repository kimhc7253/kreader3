import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kreader/features/library/library_provider.dart';
import 'package:kreader/features/settings/settings_provider.dart';
import 'package:kreader/models/book.dart';
import 'package:kreader/models/recent_entry.dart';
import 'package:kreader/services/zip_name_decoder.dart';

final recentProvider = FutureProvider<List<RecentEntry>>((ref) {
  return ref.watch(storageServiceProvider).getRecent();
});

// ── 화면 테마 색상 ─────────────────────────────────────

class _RecentColors {
  const _RecentColors({
    required this.scaffoldBg,
    required this.appBarBg,
    required this.appBarBorder,
    required this.titleColor,
    required this.listBg,
    required this.itemTitleColor,
    required this.percentageColor,
    required this.dividerColor,
  });
  final Color scaffoldBg;
  final Color appBarBg;
  final Color appBarBorder;
  final Color titleColor;
  final Color listBg;
  final Color itemTitleColor;
  final Color percentageColor;
  final Color dividerColor;
}

_RecentColors _recentColors(AppTheme theme) {
  switch (theme) {
    case AppTheme.light:
      return const _RecentColors(
        scaffoldBg: Color(0xFFF8F6F1),
        appBarBg: Color(0xFFFFFFFF),
        appBarBorder: Color(0xFFE5E2DC),
        titleColor: Color(0xFF111118),
        listBg: Color(0xFFFFFFFF),
        itemTitleColor: Color(0xFF111118),
        percentageColor: Color(0xFF6B6B80),
        dividerColor: Color(0xFFF2F0EB),
      );
    case AppTheme.dark:
      return const _RecentColors(
        scaffoldBg: Color(0xFF111113),
        appBarBg: Color(0xFF2C2C2E),
        appBarBorder: Color(0xFF3A3A3C),
        titleColor: Color(0xFFF2F2F7),
        listBg: Color(0xFF2C2C2E),
        itemTitleColor: Color(0xFFF2F2F7),
        percentageColor: Color(0xFF8E8E93),
        dividerColor: Color(0xFF2C2C2E),
      );
    case AppTheme.sepia:
      return const _RecentColors(
        scaffoldBg: Color(0xFFF5EDD6),
        appBarBg: Color(0xFFFBF5E6),
        appBarBorder: Color(0xFFD4C8A8),
        titleColor: Color(0xFF3D2B1A),
        listBg: Color(0xFFFBF5E6),
        itemTitleColor: Color(0xFF3D2B1A),
        percentageColor: Color(0xFF7A5C3E),
        dividerColor: Color(0xFFE8D8C0),
      );
  }
}

// 테마별 파일 타입 아이콘/진행바 색상
({Color icon, Color iconBg, Color progressBg, Color progressFill})
    _recentTypeColors(FileType? type, AppTheme theme) {
  switch (theme) {
    case AppTheme.light:
      switch (type) {
        case FileType.epub:
          return (
            icon: const Color(0xFF3730A3),
            iconBg: const Color(0xFFEEF0FF),
            progressBg: const Color(0xFFF0EFFF),
            progressFill: const Color(0xFF3730A3),
          );
        case FileType.txt:
          return (
            icon: const Color(0xFF9A3412),
            iconBg: const Color(0xFFFFF0EC),
            progressBg: const Color(0xFFFEE2E2),
            progressFill: const Color(0xFF9A3412),
          );
        case FileType.zip:
          return (
            icon: const Color(0xFF15803D),
            iconBg: const Color(0xFFF0FDF4),
            progressBg: const Color(0xFFDCFCE7),
            progressFill: const Color(0xFF15803D),
          );
        default:
          return (
            icon: const Color(0xFF3730A3),
            iconBg: const Color(0xFFEEF0FF),
            progressBg: const Color(0xFFF0EFFF),
            progressFill: const Color(0xFF3730A3),
          );
      }
    case AppTheme.dark:
      switch (type) {
        case FileType.epub:
          return (
            icon: const Color(0xFF7C8CF8),
            iconBg: const Color(0xFF1E1E3A),
            progressBg: const Color(0xFF2C2C3E),
            progressFill: const Color(0xFF7C8CF8),
          );
        case FileType.txt:
          return (
            icon: const Color(0xFFC96A3A),
            iconBg: const Color(0xFF2A1E10),
            progressBg: const Color(0xFF2C1A1A),
            progressFill: const Color(0xFFC96A3A),
          );
        case FileType.zip:
          return (
            icon: const Color(0xFF4ADE80),
            iconBg: const Color(0xFF0F2018),
            progressBg: const Color(0xFF0F2018),
            progressFill: const Color(0xFF4ADE80),
          );
        default:
          return (
            icon: const Color(0xFF7C8CF8),
            iconBg: const Color(0xFF1E1E3A),
            progressBg: const Color(0xFF2C2C3E),
            progressFill: const Color(0xFF7C8CF8),
          );
      }
    case AppTheme.sepia:
      switch (type) {
        case FileType.epub:
          return (
            icon: const Color(0xFF3730A3),
            iconBg: const Color(0xFFE8DCC8),
            progressBg: const Color(0xFFE8D8C0),
            progressFill: const Color(0xFF3730A3),
          );
        case FileType.txt:
          return (
            icon: const Color(0xFF9A3412),
            iconBg: const Color(0xFFF0E0CC),
            progressBg: const Color(0xFFF0DDD0),
            progressFill: const Color(0xFF9A3412),
          );
        case FileType.zip:
          return (
            icon: const Color(0xFF15803D),
            iconBg: const Color(0xFFDDE8D0),
            progressBg: const Color(0xFFD8E8D0),
            progressFill: const Color(0xFF15803D),
          );
        default:
          return (
            icon: const Color(0xFF3730A3),
            iconBg: const Color(0xFFE8DCC8),
            progressBg: const Color(0xFFE8D8C0),
            progressFill: const Color(0xFF3730A3),
          );
      }
  }
}

IconData _recentIconForType(FileType? type) {
  switch (type) {
    case FileType.epub:
      return Symbols.menu_book;
    case FileType.zip:
      return Symbols.folder_zip;
    default:
      return Symbols.article;
  }
}

// ── 화면 ─────────────────────────────────────────────

class RecentScreen extends ConsumerWidget {
  const RecentScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentProvider);
    final appTheme =
        ref.watch(settingsProvider).valueOrNull?.theme ?? AppTheme.light;
    final rc = _recentColors(appTheme);

    return Scaffold(
      backgroundColor: rc.scaffoldBg,
      appBar: AppBar(
        backgroundColor: rc.appBarBg,
        foregroundColor: rc.titleColor,
        elevation: 0,
        title: Text(
          '최근',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: rc.titleColor,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: rc.appBarBorder),
        ),
      ),
      body: recent.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('오류: $e')),
        data: (list) => list.isEmpty
            ? Center(
                child: Text(
                  '최근 읽은 파일이 없습니다',
                  style: TextStyle(color: rc.percentageColor),
                ),
              )
            : Container(
                color: rc.listBg,
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (context, index) => _RecentItem(
                    entry: list[index],
                    rc: rc,
                    appTheme: appTheme,
                  ),
                ),
              ),
      ),
    );
  }
}

class _RecentItem extends ConsumerStatefulWidget {
  const _RecentItem({
    required this.entry,
    required this.rc,
    required this.appTheme,
  });

  final RecentEntry entry;
  final _RecentColors rc;
  final AppTheme appTheme;

  @override
  ConsumerState<_RecentItem> createState() => _RecentItemState();
}

class _RecentItemState extends ConsumerState<_RecentItem> {
  late Future<(Book?, String?)> _dataFuture;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  @override
  void didUpdateWidget(covariant _RecentItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.bookId != widget.entry.bookId ||
        oldWidget.entry.entryPath != widget.entry.entryPath) {
      _dataFuture = _loadData();
    }
  }

  Future<(Book?, String?)> _loadData() async {
    final book = await ref
        .read(storageServiceProvider)
        .getBookById(widget.entry.bookId);
    if (widget.entry.entryPath == null) return (book, null);
    final decoded =
        await decodeZipEntryName(widget.entry.entryPath!.split('/').last);
    return (book, decoded);
  }

  void _resume(BuildContext context) {
    if (widget.entry.entryPath != null) {
      context.push(
          '/reader/${widget.entry.bookId}?entryPath=${Uri.encodeComponent(widget.entry.entryPath!)}');
    } else {
      context.push('/reader/${widget.entry.bookId}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(Book?, String?)>(
      future: _dataFuture,
      builder: (context, snapshot) {
        final book = snapshot.data?.$1;
        final decodedEntryName = snapshot.data?.$2;
        final title = decodedEntryName != null
            ? '${book?.title ?? ''} / $decodedEntryName'
            : book?.title ?? '';
        final progress = widget.entry.lastPosition.progressPercent;
        final progressText = '${(progress * 100).toStringAsFixed(0)}%';
        final tc = _recentTypeColors(book?.fileType, widget.appTheme);

        return GestureDetector(
          onTap: () => _resume(context),
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
                child: SizedBox(
                  height: 76,
                  child: Row(
                    children: [
                      // 아이콘 컨테이너
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: tc.iconBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Icon(
                            _recentIconForType(book?.fileType),
                            size: 20,
                            color: tc.icon,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      // 제목 + 진행 바
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: widget.rc.itemTitleColor,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 4,
                                backgroundColor: tc.progressBg,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                    tc.progressFill),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      // 진행률 텍스트
                      Text(
                        progressText,
                        style: TextStyle(
                            fontSize: 12, color: widget.rc.percentageColor),
                      ),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: widget.rc.dividerColor),
            ],
          ),
        );
      },
    );
  }

}
