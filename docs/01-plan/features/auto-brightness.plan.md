# Auto Brightness Planning Document

> **Summary**: 주변광 센서 기반 화면 밝기 자동 조절 기능
>
> **Project**: kreader
> **Version**: 0.1.0
> **Author**: kimhc
> **Date**: 2026-02-25
> **Status**: Draft

---

## 1. Overview

### 1.1 Purpose

리더 화면에서 주변 조도(lux)를 실시간으로 감지하여 화면 밝기를 자동으로 조절한다.
밝은 환경에서는 화면을 밝게, 어두운 환경에서는 화면을 어둡게 조절하여
눈의 피로를 줄이고 독서 편의성을 향상시킨다.

### 1.2 Background

- 현재 구현: 리더 화면 왼쪽 가장자리를 위아래로 드래그해서 수동으로 밝기 조절 가능
- 문제점: 주변 환경이 바뀔 때마다 수동으로 조절해야 함
- 해결책: 주변광 센서 값을 읽어 자동으로 밝기를 조절하는 자동 모드 추가

### 1.3 Related Documents

- Plan: `docs/01-plan/features/ebook-reader.plan.md`
- Design: `docs/02-design/features/ebook-reader.design.md`
- Design (New): `docs/02-design/features/auto-brightness.design.md` (예정)

---

## 2. Scope

### 2.1 In Scope

- [x] 주변광 센서(Ambient Light Sensor) 구독 및 lux 값 읽기
- [x] lux → 화면 밝기(0.0~1.0) 매핑 알고리즘
- [x] 자동 밝기 모드 ON/OFF 토글 (리더 상단 바 또는 설정)
- [x] 자동 모드 활성화 시 수동 드래그 비활성화 (또는 임시 오버라이드)
- [x] 자동 모드 설정 저장 (앱 재시작 후 유지)
- [x] 리더 화면 이탈 시 시스템 밝기 복원

### 2.2 Out of Scope

- 앱 전역(리더 밖) 밝기 자동 조절
- iOS 지원 (1차는 Android만)
- 사용자 지정 lux-밝기 커스텀 곡선
- 머신러닝 기반 개인화 밝기 조절

---

## 3. Requirements

### 3.1 Functional Requirements

| ID | Requirement | Priority | Status |
|----|-------------|----------|--------|
| AB-01 | 주변광 센서 값(lux)을 실시간으로 읽는다 | High | Pending |
| AB-02 | lux 값을 화면 밝기(0.0~1.0)로 매핑하여 자동 조절한다 | High | Pending |
| AB-03 | 리더 화면 상단 바에 자동 밝기 토글 버튼을 제공한다 | High | Pending |
| AB-04 | 자동 모드 ON 상태를 앱 재시작 후에도 유지한다 | Medium | Pending |
| AB-05 | 자동 모드 ON 시에도 왼쪽 드래그 밝기 조절이 동작한다 | Medium | Pending |
| AB-05a | 드래그 조절값은 사용자 선호 오프셋(offset)으로 저장된다 | Medium | Pending |
| AB-05b | 실제 밝기 = 자동 계산값 + 사용자 오프셋 (clamp 0.0~1.0) | Medium | Pending |
| AB-05c | 사용자 오프셋은 앱 재시작 후에도 유지된다 | Low | Pending |
| AB-06 | 리더 화면 이탈 시 시스템 밝기를 복원한다 | High | Pending |
| AB-07 | 센서 없는 기기에서는 자동 모드 버튼을 숨기거나 비활성화한다 | Medium | Pending |

### 3.2 Non-Functional Requirements

| Category | Criteria | Measurement Method |
|----------|----------|-------------------|
| Performance | 센서 갱신 간격: 500ms 이내 반영 | 실기기 테스트 |
| Battery | 센서 구독 시 배터리 소모 최소화 (SENSOR_DELAY_NORMAL 사용) | 배터리 모니터링 |
| Stability | 센서 읽기 실패 시 마지막 유효값 유지 | 예외 처리 테스트 |

---

## 4. Success Criteria

### 4.1 Definition of Done

- [ ] 실기기에서 조도 변화 시 화면 밝기가 자동 조절됨
- [ ] 자동/수동 모드 토글이 동작함
- [ ] 자동 모드 상태가 앱 재시작 후 유지됨
- [ ] 리더 이탈 시 시스템 밝기 복원됨
- [ ] 센서 없는 기기에서 크래시 없음

### 4.2 Quality Criteria

- [ ] 예외 처리: 센서 접근 실패 시 수동 모드 폴백
- [ ] 밝기 변화가 너무 잦으면 debounce 적용 (깜빡임 방지)

---

## 5. Risks and Mitigation

| Risk | Impact | Likelihood | Mitigation |
|------|--------|------------|------------|
| Android 일부 기기에 주변광 센서 없음 | Medium | Low | `SensorManager.getDefaultSensor()` null 체크, 폴백 처리 |
| lux → 밝기 매핑이 부자연스러울 수 있음 | Medium | Medium | 로그 스케일 매핑으로 자연스러운 전환 |
| 센서 구독으로 인한 배터리 소모 | Low | Medium | `SENSOR_DELAY_NORMAL`(5Hz 이하) 사용, 리더 화면에서만 구독 |
| 밝기 변화가 너무 잦아 눈 피로 | Medium | High | 300ms debounce + lux 변화 임계값(delta 10% 이상일 때만 조절) |

---

## 6. Architecture Considerations

### 6.1 Flutter Sensor Access

Flutter에서 Android 주변광 센서에 접근하는 방법:

| 방법 | 패키지 | 장단점 |
|------|--------|--------|
| `sensors_plus` | `sensors_plus: ^6.x` | 공식 Flutter 센서 패키지, 주변광 미지원 |
| Platform Channel | 직접 구현 | 완전한 제어 가능, 구현 복잡 |
| `light_sensor` | `light_sensor: ^3.x` | 주변광 전용, 경량, 검증됨 |

> **선택**: `light_sensor` 패키지 사용 — 주변광 센서에 특화되어 API가 단순하고 검증됨

### 6.2 Lux → 밝기 매핑

```
0~10 lux   (매우 어두운 실내) → brightness: 0.05~0.15
10~100 lux (어두운 실내)      → brightness: 0.15~0.40
100~1000 lux (일반 실내)      → brightness: 0.40~0.70
1000~10000 lux (밝은 실내/외) → brightness: 0.70~1.00
```

로그 스케일로 매핑: `brightness = (log(lux + 1) / log(10001)).clamp(0.05, 1.0)`

### 6.3 State Management

- `AppSettings`에 `autoBrightness: bool`, `brightnessOffset: double` 필드 추가
- `SettingsNotifier`에 `setAutoBrightness(bool)`, `setBrightnessOffset(double)` 추가
- `_ReaderScreenState`에서 자동 모드 활성화 시 `light_sensor` 구독

### 6.4 자동 모드 + 수동 드래그 동작 방식

```
실제 밝기 = clamp(자동계산값 + 사용자오프셋, 0.0, 1.0)

예시:
  - 어두운 방(lux 20): 자동계산 0.25, 오프셋 +0.10 → 실제 0.35
  - 드래그 업 → 오프셋 +0.05 → 실제 0.40 (오프셋 저장)
  - 밝은 곳(lux 500): 자동계산 0.65, 오프셋 +0.10 → 실제 0.75

수동 모드(auto=OFF)에서는 오프셋 무시, _brightness 그대로 사용
```

---

## 7. Implementation Plan

### Phase 1: 패키지 추가 및 센서 통합
1. `light_sensor` 패키지를 `pubspec.yaml`에 추가
2. `AppSettings.autoBrightness` 필드 및 저장 로직 추가
3. `ReaderScreen`에서 센서 스트림 구독/해제

### Phase 2: 자동 모드 UI
4. 상단 바에 자동 밝기 토글 아이콘 추가
5. 자동 모드 ON 시 수동 드래그 비활성화
6. 밝기 인디케이터에 "자동" 표시

### Phase 3: 검증
7. 실기기에서 조도 변화 테스트
8. 센서 없는 기기 폴백 확인

---

## 8. Next Steps

1. [ ] Design 문서 작성 (`/pdca design auto-brightness`)
2. [ ] `light_sensor` 패키지 조사 및 API 확인
3. [ ] 구현 시작

---

## Version History

| Version | Date | Changes | Author |
|---------|------|---------|--------|
| 0.1 | 2026-02-25 | Initial draft | kimhc |
