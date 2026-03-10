import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kreader/features/settings/settings_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '설정',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
      ),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('오류: $e')),
        data: (settings) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const _SectionHeader(title: '화면'),
            SwitchListTile(
              title: const Text('전체화면 모드'),
              subtitle: const Text('상태바·가상버튼 숨김'),
              value: settings.fullScreen,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setFullScreen(v),
            ),
            const SizedBox(height: 24),
            const _SectionHeader(title: '읽기 테마'),
            _ThemeTile(current: settings.theme),
            const SizedBox(height: 24),
            const _SectionHeader(title: '글자 크기'),
            _FontSizeTile(current: settings.fontSize),
            const SizedBox(height: 24),
            const _SectionHeader(title: '줄간격'),
            _LineHeightTile(current: settings.lineHeight),
            const SizedBox(height: 24),
            const _SectionHeader(title: '화면 방향'),
            _OrientationTile(current: settings.readerOrientation),
            const SizedBox(height: 24),
            const _SectionHeader(title: '터치 조작'),
            _TapLayoutTile(current: settings.tapLayout),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}

class _ThemeTile extends ConsumerWidget {
  const _ThemeTile({required this.current});
  final AppTheme current;

  static const _labels = {
    AppTheme.light: '라이트',
    AppTheme.dark: '다크',
    AppTheme.sepia: '세피아',
  };

  static const _icons = {
    AppTheme.light: Icons.light_mode,
    AppTheme.dark: Icons.dark_mode,
    AppTheme.sepia: Icons.auto_stories,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: AppTheme.values.map((theme) {
        final selected = theme == current;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: GestureDetector(
              onTap: () =>
                  ref.read(settingsProvider.notifier).setTheme(theme),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: selected
                      ? Theme.of(context).colorScheme.primaryContainer
                      : Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: selected
                      ? Border.all(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2)
                      : null,
                ),
                child: Column(
                  children: [
                    Icon(_icons[theme],
                        color: selected
                            ? Theme.of(context).colorScheme.primary
                            : null),
                    const SizedBox(height: 4),
                    Text(
                      _labels[theme]!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _FontSizeTile extends ConsumerWidget {
  const _FontSizeTile({required this.current});
  final double current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('가나다', style: TextStyle(fontSize: 12)),
                Text('${current.round()}pt',
                    style: Theme.of(context).textTheme.bodySmall),
                Text('가나다', style: TextStyle(fontSize: current.clamp(12, 32))),
              ],
            ),
            Slider(
              value: current,
              min: 12,
              max: 32,
              divisions: 20,
              label: '${current.round()}pt',
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setFontSize(v),
            ),
          ],
        ),
      ),
    );
  }
}

class _LineHeightTile extends ConsumerWidget {
  const _LineHeightTile({required this.current});
  final double current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('줄간격', style: TextStyle(fontSize: 12)),
                Text(current.toStringAsFixed(1),
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            Slider(
              value: current,
              min: 1.0,
              max: 2.5,
              divisions: 15,
              label: current.toStringAsFixed(1),
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setLineHeight(v),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrientationTile extends ConsumerWidget {
  const _OrientationTile({required this.current});
  final ReaderOrientation current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SegmentedButton<ReaderOrientation>(
        segments: const [
          ButtonSegment(
            value: ReaderOrientation.auto,
            label: Text('자동'),
            icon: Icon(Icons.screen_rotation),
          ),
          ButtonSegment(
            value: ReaderOrientation.portrait,
            label: Text('세로'),
            icon: Icon(Icons.stay_current_portrait),
          ),
          ButtonSegment(
            value: ReaderOrientation.landscape,
            label: Text('가로'),
            icon: Icon(Icons.stay_current_landscape),
          ),
        ],
        selected: {current},
        onSelectionChanged: (s) =>
            ref.read(settingsProvider.notifier).setReaderOrientation(s.first),
      ),
    );
  }
}

class _TapLayoutTile extends ConsumerWidget {
  const _TapLayoutTile({required this.current});
  final TapLayout current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('페이지 넘기기 터치 영역'),
          const SizedBox(height: 12),
          SegmentedButton<TapLayout>(
            segments: const [
              ButtonSegment(
                value: TapLayout.leftRight,
                label: Text('좌/우'),
                icon: Icon(Icons.swap_horiz),
              ),
              ButtonSegment(
                value: TapLayout.topBottom,
                label: Text('상/하'),
                icon: Icon(Icons.swap_vert),
              ),
            ],
            selected: {current},
            onSelectionChanged: (s) =>
                ref.read(settingsProvider.notifier).setTapLayout(s.first),
          ),
          const SizedBox(height: 8),
          Text(
            current == TapLayout.leftRight
                ? '좌 25% → 이전  ·  우 25% → 다음  ·  중앙 → 메뉴'
                : '상 50% → 메뉴  ·  중 25% → 이전  ·  하 25% → 다음',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
