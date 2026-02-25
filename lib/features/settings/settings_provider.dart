import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kreader/features/library/library_provider.dart';

enum AppTheme { light, dark, sepia }

class AppSettings {
  const AppSettings({this.fontSize = 16.0, this.theme = AppTheme.light});

  final double fontSize;
  final AppTheme theme;

  AppSettings copyWith({double? fontSize, AppTheme? theme}) {
    return AppSettings(
      fontSize: fontSize ?? this.fontSize,
      theme: theme ?? this.theme,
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
    final themeStr = await storage.getSetting('theme');
    return AppSettings(
      fontSize:
          fontSizeStr != null ? double.tryParse(fontSizeStr) ?? 16.0 : 16.0,
      theme: themeStr != null
          ? AppTheme.values.firstWhere((t) => t.name == themeStr,
              orElse: () => AppTheme.light)
          : AppTheme.light,
    );
  }

  Future<void> setFontSize(double size) async {
    await ref.read(storageServiceProvider).setSetting('fontSize', '$size');
    state = AsyncData((state.valueOrNull ?? const AppSettings())
        .copyWith(fontSize: size));
  }

  Future<void> setTheme(AppTheme theme) async {
    await ref.read(storageServiceProvider).setSetting('theme', theme.name);
    state = AsyncData(
        (state.valueOrNull ?? const AppSettings()).copyWith(theme: theme));
  }
}
