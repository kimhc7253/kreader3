# Plan: auto-scroll

## 개요
리더 화면에서 텍스트를 일정 속도로 자동 스크롤하는 기능. 손을 사용하지 않고도 독서할 수 있게 한다.

## 목표
- TXT/EPUB 리더에서 자동 스크롤 ON/OFF 토글
- 스크롤 속도 조절 (느림 ~ 빠름)
- 사용자가 화면을 터치하면 자동 스크롤 일시정지

## 범위

### 포함
- 자동 스크롤 시작/정지 버튼 (리더 컨트롤 UI)
- 속도 조절 슬라이더 (느림/보통/빠름, 또는 연속 슬라이더)
- 터치 시 일시정지 → 다시 터치 시 재개
- TXT 파일 지원 (`ScrollablePositionedList` 기반)
- EPUB 파일 지원 (`EpubController` 기반)
- 설정에 마지막 속도 저장

### 제외
- 음성 TTS 연동
- 페이지 넘김 방식 (현재 스크롤 방식만)

## 구현 방향
- `Timer.periodic`으로 일정 간격마다 스크롤 오프셋 증가
- TXT: `ItemScrollController.scrollTo()` 또는 `ScrollController`로 픽셀 이동
- EPUB: `EpubController`의 스크롤 제어
- 속도는 ms당 픽셀 이동량으로 환산
- 설정(`SettingsNotifier`)에 `autoScrollSpeed` 필드 추가

## 영향 파일
- `lib/features/reader/reader_screen.dart` — 자동 스크롤 로직, UI 버튼
- `lib/features/settings/settings_provider.dart` — autoScrollSpeed 저장
- `lib/services/storage_service.dart` / `storage_service_impl.dart` — 설정 영속화

## 우선순위
High — 독서 편의성 핵심 기능
