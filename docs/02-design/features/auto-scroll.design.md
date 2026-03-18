# Design: auto-scroll

## 1. 개요

리더 화면에서 텍스트를 일정 속도로 자동 스크롤하는 기능.
TXT/EPUB 모두 지원하며, 속도 조절·터치 일시정지를 포함한다.

---

## 2. 상태 변수 (`_ReaderScreenState`)

기존 state에 아래 필드를 추가한다:

```dart
// 자동 스크롤
bool _autoScrollEnabled = false;
double _autoScrollSpeed = 30.0;   // px/s, 기본값 30
Timer? _autoScrollTimer;
ScrollController? _txtScrollController;   // TXT 전용 픽셀 스크롤용
```

> TXT는 현재 `ItemScrollController`(인덱스 기반)를 사용하므로,
> 픽셀 단위 자동 스크롤을 위해 별도 `ScrollController`를 **추가** 연결한다.
> (ScrollablePositionedList의 `physics`를 유지하면서 별도 컨트롤러 불필요 — 대신 `_itemScrollController.scrollTo`를 작은 delta로 반복 호출하는 방식으로 대체 가능)

실제 구현 전략: **Timer.periodic + `_itemScrollController.scrollTo` 반복**
- 50ms 간격으로 현재 첫 번째 보이는 행에서 약간씩 앞으로 이동
- 이동량 = `_autoScrollSpeed * 0.05 / (fontSize * lineHeight)` (행 단위 환산)

EPUB은 `EpubController.scrollTo` / `jumpTo` API 대신,
epub_view 내부 ScrollController를 직접 접근하기 어려우므로 **챕터 단위 전진**으로 대체한다.
(EPUB 지원은 Phase 2로 분리 — 초기 버전은 TXT만 지원)

---

## 3. 설정 저장

`AppSettings`에 필드 추가:

```dart
// settings_provider.dart
final double autoScrollSpeed;   // 기본값 30.0 (px/s 기준)
```

`SettingsNotifier`에 메서드 추가:

```dart
Future<void> setAutoScrollSpeed(double speed) async { ... }
```

Storage key: `'autoScrollSpeed'`

---

## 4. UI 변경

### 4-1. 상단 바 — 자동 스크롤 토글 버튼

`_buildTopBar` → actions에 아이콘 버튼 추가 (TXT 전용):

```
아이콘: Icons.play_circle  (실행 중: Icons.pause_circle)
툴팁: '자동 스크롤'
위치: 기존 text_fields 버튼 왼쪽
```

### 4-2. 속도 조절 — Bottom Sheet

자동 스크롤 버튼 **길게 누르기(onLongPress)** 또는
실행 중일 때 아이콘 탭 → `_showAutoScrollSpeedSheet()` 호출

Bottom Sheet 구성:
```
┌──────────────────────────────┐
│  자동 스크롤 속도              │
│                              │
│  느림  ──●──────────  빠름    │
│         (30 px/s)            │
│                              │
│  [시작 / 정지]               │
└──────────────────────────────┘
```
- Slider: min=5, max=100, divisions=19
- 속도 레이블: 느림(5~25) / 보통(26~60) / 빠름(61~100)

### 4-3. 터치 일시정지

`GestureDetector.onTapUp` 내부 (기존 `_controlsVisible` 토글 로직 앞):

```dart
if (_autoScrollEnabled) {
  _pauseAutoScroll();   // 일시정지 (타이머 취소, _autoScrollEnabled = false)
  return;
}
```

---

## 5. 핵심 메서드

```dart
void _startAutoScroll() {
  _autoScrollTimer?.cancel();
  _autoScrollEnabled = true;
  const interval = Duration(milliseconds: 50);
  _autoScrollTimer = Timer.periodic(interval, (_) {
    if (!mounted || _txtLines == null) return;
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;

    // 현재 첫 줄 index
    final first = positions.map((p) => p.index).reduce(min);
    final totalLines = _txtLines!.length;
    if (first >= totalLines - 1) {
      _stopAutoScroll();   // 끝 도달 시 정지
      return;
    }

    // 행 단위 delta 계산 (0.05s * speed / lineHeightPx)
    final lineH = _fontSize * _lineHeight + 4;
    final viewH = MediaQuery.of(context).size.height;
    final pixelDelta = _autoScrollSpeed * 0.05;
    final fracDelta = pixelDelta / viewH;

    _itemScrollController.scrollTo(
      index: first,
      alignment: positions
              .firstWhere((p) => p.index == first)
              .itemLeadingEdge - fracDelta,
      duration: const Duration(milliseconds: 50),
      curve: Curves.linear,
    );
  });
  setState(() {});
}

void _stopAutoScroll() {
  _autoScrollTimer?.cancel();
  _autoScrollTimer = null;
  if (mounted) setState(() => _autoScrollEnabled = false);
}
```

---

## 6. dispose 처리

```dart
@override
void dispose() {
  _autoScrollTimer?.cancel();   // 추가
  // ... 기존 dispose 코드
}
```

---

## 7. 구현 순서

1. `AppSettings` + `SettingsNotifier` — `autoScrollSpeed` 필드 추가
2. `_ReaderScreenState` — 상태 변수 추가, `_startAutoScroll` / `_stopAutoScroll` 구현
3. `_buildTopBar` — 자동 스크롤 토글 버튼 추가
4. `_showAutoScrollSpeedSheet` — 속도 조절 Bottom Sheet 구현
5. `GestureDetector.onTapUp` — 터치 일시정지 처리
6. `dispose` — 타이머 정리

---

## 8. 영향 파일

| 파일 | 변경 내용 |
|------|-----------|
| `lib/features/settings/settings_provider.dart` | `autoScrollSpeed` 필드·메서드 추가 |
| `lib/features/reader/reader_screen.dart` | 자동 스크롤 로직·UI 전체 |

---

## 9. 제약 및 비고

- **EPUB 자동 스크롤은 v1 범위 제외** — epub_view의 내부 ScrollController 접근이 불안정함
- 자동 스크롤 중에도 손가락 스와이프로 수동 스크롤 가능 (충돌 없음 — 타이머가 매우 짧은 주기로 scrollTo 호출하므로 사용자 제스처가 우선됨)
- 끝 도달 시 자동 정지
