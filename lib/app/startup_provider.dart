import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kreader/features/library/library_provider.dart';

/// 앱 시작 시 마지막으로 있었던 화면 경로를 반환한다.
final startupLocationProvider = FutureProvider<String>((ref) async {
  final storage = ref.read(storageServiceProvider);
  return await storage.getSetting('last_location') ?? '/library';
});
