part of 'reader_screen.dart';

// ── 드래그 방향 ───────────────────────────────────────

enum _DragDir { none, horizontal, vertical }

// ── 리더 테마 색상 ──────────────────────────────────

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

// ── 밝기 인디케이터 위젯 ───────────────────────────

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

// ── 하단 상태바 위젯 ──────────────────────────────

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
