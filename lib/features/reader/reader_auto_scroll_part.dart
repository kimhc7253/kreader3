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
    bool stoppedByUser = false;
    showDialog<void>(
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
      if (!stoppedByUser && mounted) {
        _startAutoScroll();
      }
    });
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
                    speed <= _scrollSpeedSlowMax
                        ? '느림'
                        : speed <= _scrollSpeedNormalMax
                            ? '보통'
                            : '빠름',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: tc.progressColor),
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
                    _startAutoScroll();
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
                  icon: Icon(_autoScrollEnabled
                      ? Icons.stop_circle_outlined
                      : Icons.play_circle_outline),
                  label: Text(
                      _autoScrollEnabled ? '자동 스크롤 중지' : '자동 스크롤 시작',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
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
