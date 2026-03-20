// ignore_for_file: invalid_use_of_protected_member
part of 'reader_screen.dart';

extension _ReaderAutoScrollExtension on _ReaderScreenState {
  void _startAutoScroll() {
    if (_txtLines == null) return;
    if (!mounted) return;
    final generation = ++_scrollGeneration;
    setState(() {
      _autoScrollEnabled = true;
      _controlsVisible = false;
    });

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
          .then((_) => scroll(), onError: (_) {});
    }

    scroll();
  }

  void _stopAutoScroll() {
    _scrollGeneration++; // 진행 중인 scroll 체인 즉시 무효화
    _manualScrollResumeTimer?.cancel();
    _manualScrolling = false;
    _scrollOffsetController.animateScroll(offset: 0, duration: Duration.zero);
    if (mounted) setState(() => _autoScrollEnabled = false);
  }

  void _showAutoScrollPauseDialog() {
    final tc = _readerThemeColors(
        ref.read(settingsProvider).valueOrNull?.theme ?? AppTheme.light);
    setState(() => _controlsVisible = true);
    bool stoppedByUser = false;
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => StatefulBuilder(
        builder: (innerCtx, setDialogState) {
          final speed = _autoScrollSpeed;
          final speedLabel = speed <= _scrollSpeedSlowMax
              ? '느림'
              : speed <= _scrollSpeedNormalMax
                  ? '보통'
                  : '빠름';
          return Dialog(
            alignment: const Alignment(0, 0.4),
            backgroundColor: tc.sheetBg,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(speedLabel,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: tc.progressColor)),
                      Text('${speed.round()} px/s',
                          style: TextStyle(
                              fontSize: 13,
                              color: tc.barFg.withValues(alpha: 0.6))),
                    ],
                  ),
                  Slider(
                    value: speed,
                    min: _scrollSpeedMin,
                    max: _scrollSpeedMax,
                    divisions: 39,
                    activeColor: tc.progressColor,
                    onChanged: (v) => setDialogState(() => _autoScrollSpeed = v),
                    onChangeEnd: (v) =>
                        ref.read(settingsProvider.notifier).setAutoScrollSpeed(v),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        iconSize: 40,
                        icon: const Icon(Icons.play_circle_outline),
                        color: tc.progressColor,
                        onPressed: () => Navigator.pop(innerCtx),
                      ),
                      const SizedBox(width: 16),
                      IconButton(
                        iconSize: 40,
                        icon: const Icon(Icons.stop_circle_outlined),
                        color: Colors.red.shade400,
                        onPressed: () {
                          stoppedByUser = true;
                          Navigator.pop(innerCtx);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).then((_) {
      if (!stoppedByUser && mounted) {
        setState(() => _controlsVisible = false);
        _startAutoScroll();
      }
    });
  }

  Widget _buildSpeedIndicator(_ReaderThemeColors tc) {
    final speed = _autoScrollSpeed;
    final ratio =
        (speed - _scrollSpeedMin) / (_scrollSpeedMax - _scrollSpeedMin);
    final label = speed <= _scrollSpeedSlowMax
        ? '느림'
        : speed <= _scrollSpeedNormalMax
            ? '보통'
            : '빠름';

    return Positioned(
      left: 24,
      right: 24,
      top: 80,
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
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 6,
                  backgroundColor: tc.barFg.withValues(alpha: 0.15),
                  valueColor: AlwaysStoppedAnimation<Color>(tc.progressColor),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('5',
                      style: TextStyle(
                          fontSize: 11,
                          color: tc.barFg.withValues(alpha: 0.4))),
                  Text('200',
                      style: TextStyle(
                          fontSize: 11,
                          color: tc.barFg.withValues(alpha: 0.4))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
