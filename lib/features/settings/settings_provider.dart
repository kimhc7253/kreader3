import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kreader/features/library/library_provider.dart';

enum AppTheme { light, dark, sepia }

/// 페이지 넘기기 터치 영역 배치
enum TapLayout {
  /// 좌 25% → 이전, 우 25% → 다음, 중앙 → 메뉴 (기본값)
  leftRight,
  /// 상 50% → 메뉴, 중 25% → 이전, 하 25% → 다음
  topBottom,
}

/// 리더 화면 방향 고정
enum ReaderOrientation {
  /// 자동 회전 (기본값)
  auto,
  /// 세로 고정
  portrait,
  /// 가로 고정
  landscape,
}

class AppSettings {
  const AppSettings({
    this.fontSize = 16.0,
    this.lineHeight = 1.7,
    this.theme = AppTheme.light,
    this.brightness = 0.5,
    this.autoBrightness = false,
    this.brightnessOffset = 0.0,
    this.fullScreen = false,
    this.tapLayout = TapLayout.leftRight,
    this.readerOrientation = ReaderOrientation.auto,
    this.autoScrollSpeed = 30.0, // _scrollSpeedDefault (reader_screen.dart)
  });

  final double fontSize;

  /// 줄간격 (1.0 ~ 2.5). 기본값 1.7.
  final double lineHeight;

  final AppTheme theme;

  /// 수동 모드 화면 밝기 (0.0 ~ 1.0). 기본값 0.5.
  final double brightness;

  /// 자동 밝기 모드 ON/OFF.
  final bool autoBrightness;

  /// 자동 밝기 모드에서 사용자 선호 오프셋 (-1.0 ~ 1.0). 기본값 0.0.
  final double brightnessOffset;

  /// 전체화면 모드 (상태바·가상버튼 숨김). 기본값 false.
  final bool fullScreen;

  /// 페이지 넘기기 터치 영역 배치. 기본값 leftRight.
  final TapLayout tapLayout;

  /// 리더 화면 방향 고정. 기본값 auto.
  final ReaderOrientation readerOrientation;

  /// 자동 스크롤 속도 (px/s). 기본값 30.0.
  final double autoScrollSpeed;

  AppSettings copyWith({
    double? fontSize,
    double? lineHeight,
    AppTheme? theme,
    double? brightness,
    bool? autoBrightness,
    double? brightnessOffset,
    bool? fullScreen,
    TapLayout? tapLayout,
    ReaderOrientation? readerOrientation,
    double? autoScrollSpeed,
  }) {
    return AppSettings(
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      theme: theme ?? this.theme,
      brightness: brightness ?? this.brightness,
      autoBrightness: autoBrightness ?? this.autoBrightness,
      brightnessOffset: brightnessOffset ?? this.brightnessOffset,
      fullScreen: fullScreen ?? this.fullScreen,
      tapLayout: tapLayout ?? this.tapLayout,
      readerOrientation: readerOrientation ?? this.readerOrientation,
      autoScrollSpeed: autoScrollSpeed ?? this.autoScrollSpeed,
    );
  }
}

final settingsProvider =
    AsyncNotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

class SettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    final storage = ref.watch(storageServiceProvider);
    final fontSizeStr = await storage.getSetting('fontSize');
    final lineHeightStr = await storage.getSetting('lineHeight');
    final themeStr = await storage.getSetting('theme');
    final brightnessStr = await storage.getSetting('brightness');
    final autoBrightnessStr = await storage.getSetting('autoBrightness');
    final brightnessOffsetStr = await storage.getSetting('brightnessOffset');
    final fullScreenStr = await storage.getSetting('fullScreen');
    final tapLayoutStr = await storage.getSetting('tapLayout');
    final readerOrientationStr = await storage.getSetting('readerOrientation');
    final autoScrollSpeedStr = await storage.getSetting('autoScrollSpeed');
    return AppSettings(
      fontSize:
          fontSizeStr != null ? double.tryParse(fontSizeStr) ?? 16.0 : 16.0,
      lineHeight: lineHeightStr != null
          ? double.tryParse(lineHeightStr) ?? 1.7
          : 1.7,
      theme: themeStr != null
          ? AppTheme.values.firstWhere((t) => t.name == themeStr,
              orElse: () => AppTheme.light)
          : AppTheme.light,
      brightness: brightnessStr != null
          ? double.tryParse(brightnessStr) ?? 0.5
          : 0.5,
      autoBrightness: autoBrightnessStr == 'true',
      brightnessOffset: brightnessOffsetStr != null
          ? double.tryParse(brightnessOffsetStr) ?? 0.0
          : 0.0,
      fullScreen: fullScreenStr == 'true',
      tapLayout: tapLayoutStr != null
          ? TapLayout.values.firstWhere((t) => t.name == tapLayoutStr,
              orElse: () => TapLayout.leftRight)
          : TapLayout.leftRight,
      readerOrientation: readerOrientationStr != null
          ? ReaderOrientation.values.firstWhere(
              (t) => t.name == readerOrientationStr,
              orElse: () => ReaderOrientation.auto)
          : ReaderOrientation.auto,
      autoScrollSpeed: autoScrollSpeedStr != null
          ? double.tryParse(autoScrollSpeedStr) ?? 30.0
          : 30.0,
    );
  }

  Future<void> setFontSize(double size) async {
    await ref.read(storageServiceProvider).setSetting('fontSize', '$size');
    state = AsyncData((state.valueOrNull ?? const AppSettings())
        .copyWith(fontSize: size));
  }

  Future<void> setLineHeight(double height) async {
    final clamped = height.clamp(1.0, 2.5);
    await ref.read(storageServiceProvider).setSetting('lineHeight', '$clamped');
    state = AsyncData((state.valueOrNull ?? const AppSettings())
        .copyWith(lineHeight: clamped));
  }

  Future<void> setTheme(AppTheme theme) async {
    await ref.read(storageServiceProvider).setSetting('theme', theme.name);
    state = AsyncData(
        (state.valueOrNull ?? const AppSettings()).copyWith(theme: theme));
  }

  Future<void> setBrightness(double brightness) async {
    final clamped = brightness.clamp(0.0, 1.0);
    await ref
        .read(storageServiceProvider)
        .setSetting('brightness', '$clamped');
    state = AsyncData((state.valueOrNull ?? const AppSettings())
        .copyWith(brightness: clamped));
  }

  Future<void> setAutoBrightness(bool enabled) async {
    await ref
        .read(storageServiceProvider)
        .setSetting('autoBrightness', '$enabled');
    state = AsyncData((state.valueOrNull ?? const AppSettings())
        .copyWith(autoBrightness: enabled));
  }

  Future<void> setBrightnessOffset(double offset) async {
    final clamped = offset.clamp(-1.0, 1.0);
    await ref
        .read(storageServiceProvider)
        .setSetting('brightnessOffset', '$clamped');
    state = AsyncData((state.valueOrNull ?? const AppSettings())
        .copyWith(brightnessOffset: clamped));
  }

  Future<void> setFullScreen(bool enabled) async {
    await ref
        .read(storageServiceProvider)
        .setSetting('fullScreen', '$enabled');
    state = AsyncData((state.valueOrNull ?? const AppSettings())
        .copyWith(fullScreen: enabled));
  }

  Future<void> setTapLayout(TapLayout layout) async {
    await ref
        .read(storageServiceProvider)
        .setSetting('tapLayout', layout.name);
    state = AsyncData((state.valueOrNull ?? const AppSettings())
        .copyWith(tapLayout: layout));
  }

  Future<void> setReaderOrientation(ReaderOrientation orientation) async {
    await ref
        .read(storageServiceProvider)
        .setSetting('readerOrientation', orientation.name);
    state = AsyncData((state.valueOrNull ?? const AppSettings())
        .copyWith(readerOrientation: orientation));
  }

  Future<void> setAutoScrollSpeed(double speed) async {
    final clamped = speed.clamp(5.0, 200.0); // _scrollSpeedMin ~ _scrollSpeedMax
    await ref
        .read(storageServiceProvider)
        .setSetting('autoScrollSpeed', '$clamped');
    state = AsyncData((state.valueOrNull ?? const AppSettings())
        .copyWith(autoScrollSpeed: clamped));
  }
}
