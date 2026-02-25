# Auto Brightness Design Document

> **Summary**: 주변광 센서 기반 화면 밝기 자동 조절 — 상세 설계
>
> **Project**: kreader
> **Version**: 0.1.0
> **Author**: kimhc
> **Date**: 2026-02-25
> **Status**: Draft
> **Planning Doc**: [auto-brightness.plan.md](../../01-plan/features/auto-brightness.plan.md)

---

## 1. Overview

### 1.1 Design Goals

- Android 주변광 센서(lux) 스트림을 실시간 구독하여 화면 밝기 자동 조절
- 자동 모드 ON 시에도 왼쪽 드래그로 선호 오프셋 조절 가능 (`실제 밝기 = auto + offset`)
- 센서 없는 기기 폴백: 자동 모드 버튼 숨김
- 기존 수동 밝기(`_brightness`, `_saveBrightness`) 흐름과 최소 충돌

### 1.2 Affected Files

| 파일 | 변경 유형 |
|------|-----------|
| `pubspec.yaml` | 패키지 추가: `light_sensor` |
| `lib/features/settings/settings_provider.dart` | 필드 추가, 메서드 추가 |
| `lib/features/reader/reader_screen.dart` | 상태 변수·로직·UI 변경 |

---

## 2. Package

### 2.1 선택 패키지

```yaml
# pubspec.yaml
dependencies:
  light_sensor: ^2.0.0   # Android 주변광 센서 전용
```

### 2.2 API 사용

```dart
import 'package:light_sensor/light_sensor.dart';

// 센서 존재 여부
final bool hasSensor = await LightSensor.hasSensor();

// lux 스트림 (int 단위, SENSOR_DELAY_NORMAL ≈ 200ms)
final Stream<int> luxStream = LightSensor.luxStream();
```

---

## 3. Data Model Changes

### 3.1 AppSettings — 신규 필드

```dart
class AppSettings {
  const AppSettings({
    this.fontSize = 16.0,
    this.theme = AppTheme.light,
    this.brightness = 0.5,       // 기존: 수동 모드 밝기
    this.autoBrightness = false, // 신규: 자동 모드 ON/OFF
    this.brightnessOffset = 0.0, // 신규: 자동값 대비 사용자 선호 오프셋 (-1.0 ~ 1.0)
  });

  final double fontSize;
  final AppTheme theme;
  final double brightness;
  final bool autoBrightness;
  final double brightnessOffset;

  AppSettings copyWith({
    double? fontSize,
    AppTheme? theme,
    double? brightness,
    bool? autoBrightness,
    double? brightnessOffset,
  }) { ... }
}
```

### 3.2 SettingsNotifier — 신규 메서드

```dart
// 자동 모드 토글 저장
Future<void> setAutoBrightness(bool enabled) async {
  await storage.setSetting('autoBrightness', '$enabled');
  state = AsyncData(current.copyWith(autoBrightness: enabled));
}

// 자동 모드 선호 오프셋 저장 (자동 모드 드래그 시 호출)
Future<void> setBrightnessOffset(double offset) async {
  final clamped = offset.clamp(-1.0, 1.0);
  await storage.setSetting('brightnessOffset', '$clamped');
  state = AsyncData(current.copyWith(brightnessOffset: clamped));
}
```

### 3.3 설정 스토리지 키

| 키 | 타입 | 기본값 | 설명 |
|----|------|--------|------|
| `autoBrightness` | bool (string) | `'false'` | 자동 모드 ON/OFF |
| `brightnessOffset` | double (string) | `'0.0'` | 선호 오프셋 |
| `brightness` | double (string) | `'0.5'` | 수동 모드 밝기 (기존 유지) |

---

## 4. ReaderScreen State Changes

### 4.1 신규 상태 변수

```dart
// 자동 밝기
bool _autoBrightnessEnabled = false;   // 자동 모드 활성 여부
bool _hasSensor = false;               // 센서 존재 여부 (AB-07)
double _brightnessOffset = 0.0;        // 자동값 대비 선호 오프셋
double _autoComputedBrightness = 0.5;  // 센서에서 계산된 자동 밝기 (표시용)
StreamSubscription<int>? _luxSub;      // light_sensor 구독
Timer? _luxDebounceTimer;              // 빠른 lux 변화 debounce
```

### 4.2 initState 변경

```dart
@override
void initState() {
  super.initState();
  final settings = ref.read(settingsProvider).valueOrNull;
  _fontSize = settings?.fontSize ?? 16.0;
  _brightness = settings?.brightness ?? 0.5;
  _autoBrightnessEnabled = settings?.autoBrightness ?? false;
  _brightnessOffset = settings?.brightnessOffset ?? 0.0;

  _initAutobrightness();   // 센서 확인 + 자동 모드면 구독 시작
  _loadBook();
}

Future<void> _initAutobrightness() async {
  _hasSensor = await LightSensor.hasSensor();
  if (!_hasSensor || !_autoBrightnessEnabled) return;
  _subscribeLuxStream();
}
```

### 4.3 dispose 변경

```dart
@override
void dispose() {
  _luxSub?.cancel();
  _luxDebounceTimer?.cancel();
  _brightnessIndicatorTimer?.cancel();
  // ... 기존 cancel/dispose ...
  ScreenBrightness().resetScreenBrightness();
  super.dispose();
}
```

---

## 5. Brightness Logic

### 5.1 Lux → Auto 밝기 매핑 (로그 스케일)

```dart
double _luxToBrightness(int lux) {
  // log 스케일: 0 lux → 0.05, 10000+ lux → 1.0
  // log(lux + 1) / log(10001) 로 정규화
  import 'dart:math';
  final logVal = log(lux.clamp(0, 10000) + 1) / log(10001);
  return logVal.clamp(0.05, 1.0);
}
```

참고 매핑 테이블:

| Lux 범위 | 환경 | 자동 밝기 |
|----------|------|-----------|
| 0 ~ 10 | 매우 어두운 방 | 0.05 ~ 0.15 |
| 10 ~ 100 | 어두운 실내 | 0.15 ~ 0.40 |
| 100 ~ 1000 | 일반 실내 | 0.40 ~ 0.70 |
| 1000 ~ 10000 | 밝은 실내/야외 | 0.70 ~ 1.00 |

### 5.2 실제 밝기 계산

```dart
double _effectiveBrightness() {
  if (_autoBrightnessEnabled) {
    return (_autoComputedBrightness + _brightnessOffset).clamp(0.0, 1.0);
  }
  return _brightness;
}
```

### 5.3 Lux 스트림 구독 + Debounce

```dart
void _subscribeLuxStream() {
  _luxSub = LightSensor.luxStream().listen((lux) {
    final newAuto = _luxToBrightness(lux);
    // 변화량이 0.02 미만이면 무시 (미세한 깜빡임 방지)
    if ((newAuto - _autoComputedBrightness).abs() < 0.02) return;

    _luxDebounceTimer?.cancel();
    _luxDebounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _autoComputedBrightness = newAuto);
      ScreenBrightness().setScreenBrightness(_effectiveBrightness());
    });
  });
}
```

### 5.4 _adjustBrightness 변경 (드래그 핸들러)

```dart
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
    // 수동 모드: 기존 동일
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
```

### 5.5 _saveBrightness 변경 (드래그 종료 핸들러)

```dart
void _saveBrightness() {
  if (_autoBrightnessEnabled) {
    ref.read(settingsProvider.notifier).setBrightnessOffset(_brightnessOffset);
  } else {
    ref.read(settingsProvider.notifier).setBrightness(_brightness);
  }
}
```

---

## 6. UI Changes

### 6.1 상단 바 — 자동 밝기 토글 버튼 (AB-03)

`_buildTopBar`의 `actions` 리스트에 추가:

```dart
// 센서가 있는 기기에서만 표시 (AB-07)
if (_hasSensor)
  IconButton(
    icon: Icon(
      _autoBrightnessEnabled
          ? Icons.brightness_auto   // 자동 ON
          : Icons.brightness_6,     // 수동
    ),
    tooltip: _autoBrightnessEnabled ? '자동 밝기 ON' : '자동 밝기 OFF',
    onPressed: _toggleAutoMode,
  ),
```

### 6.2 _toggleAutoMode

```dart
Future<void> _toggleAutoMode() async {
  final newAuto = !_autoBrightnessEnabled;
  setState(() => _autoBrightnessEnabled = newAuto);
  await ref.read(settingsProvider.notifier).setAutoBrightness(newAuto);

  if (newAuto && _hasSensor) {
    _subscribeLuxStream();
  } else {
    await _luxSub?.cancel();
    _luxSub = null;
    // 수동 모드로 전환 시 저장된 _brightness 복원
    ScreenBrightness().setScreenBrightness(_brightness);
  }
}
```

### 6.3 _BrightnessIndicator — 표시 내용 변경

자동 모드일 때 인디케이터에 "AUTO" 라벨 표시:

```dart
// 기존 _BrightnessIndicator 위젯에 isAuto 파라미터 추가
_BrightnessIndicator(
  value: _effectiveBrightness(),
  isAuto: _autoBrightnessEnabled,
)

// _BrightnessIndicator.build 내 텍스트 변경
Text(
  isAuto ? 'AUTO' : '${(value * 100).round()}',
  style: const TextStyle(color: Colors.white70, fontSize: 10),
),
```

### 6.4 UI 흐름 다이어그램

```
[상단 바]
  brightness_6 아이콘 탭
       ↓
  _toggleAutoMode()
       ↓
  autoBrightness = true
  센서 구독 시작
       ↓
  lux 스트림 → _luxToBrightness() → _autoComputedBrightness
       ↓
  실제 밝기 = autoComputed + offset  ←──── 왼쪽 드래그 → offset 조절
       ↓
  ScreenBrightness.setScreenBrightness()

[자동 모드 OFF 시]
  autoBrightness = false
  센서 구독 해제
  ScreenBrightness.setScreenBrightness(_brightness) // 수동 밝기 복원
```

---

## 7. Implementation Order

1. **pubspec.yaml**: `light_sensor: ^2.0.0` 추가 → `flutter pub get`
2. **settings_provider.dart**:
   - `AppSettings`에 `autoBrightness`, `brightnessOffset` 필드 추가
   - `copyWith` 수정
   - `build()`에서 두 값 로드
   - `setAutoBrightness()`, `setBrightnessOffset()` 추가
3. **reader_screen.dart**:
   - import `light_sensor`
   - 상태 변수 추가 (`_autoBrightnessEnabled`, `_hasSensor`, `_brightnessOffset`, `_autoComputedBrightness`, `_luxSub`, `_luxDebounceTimer`)
   - `initState` 수정: `_initAutobrightness()` 호출
   - `dispose` 수정: `_luxSub?.cancel()`, `_luxDebounceTimer?.cancel()`
   - `_effectiveBrightness()` 메서드 추가
   - `_luxToBrightness()` 메서드 추가
   - `_subscribeLuxStream()` 메서드 추가
   - `_toggleAutoMode()` 메서드 추가
   - `_adjustBrightness()` 수정: auto/manual 분기
   - `_saveBrightness()` 수정: auto/manual 분기
   - `_buildTopBar()`: 토글 버튼 추가 (`_hasSensor`일 때만)
   - `_BrightnessIndicator`: `isAuto` 파라미터 추가 → "AUTO" 라벨

---

## 8. Edge Cases

| 시나리오 | 처리 |
|----------|------|
| 센서 없는 기기 | `_hasSensor = false` → 토글 버튼 숨김, 자동 모드 진입 불가 |
| 자동 모드 ON + 오프셋으로 0.0 또는 1.0 도달 | `clamp(0.0, 1.0)` 처리 |
| 앱 백그라운드 진입 | 리더 화면이 dispose될 때 `resetScreenBrightness` 호출 |
| lux 스트림 에러 | `listen()` onError: 로그만 출력, 마지막 유효값 유지 |
| 자동 모드 ON으로 저장 후 재시작 | `initState`에서 `autoBrightness=true`이면 자동 구독 시작 |

---

## Version History

| Version | Date | Changes | Author |
|---------|------|---------|--------|
| 0.1 | 2026-02-25 | Initial draft | kimhc |
