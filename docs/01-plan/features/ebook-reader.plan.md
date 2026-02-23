# eBook Reader Planning Document

> **Summary**: Android(+iOS) 크로스플랫폼 eBook/텍스트 파일 리더 앱
>
> **Project**: kreader
> **Version**: 0.3.0
> **Author**: kimhc
> **Date**: 2026-02-23
> **Status**: Draft

---

## 1. Overview

### 1.1 Purpose

텍스트 파일(.txt)과 eBook 파일(.epub)을 읽을 수 있는 모바일 리더 앱을 개발한다.
Android를 주 타겟으로 하되, 향후 iOS 지원이 가능한 크로스플랫폼 구조로 설계한다.

### 1.2 Background

- 기존 eBook 리더 앱들은 무겁거나 불필요한 기능이 많음
- 가볍고 핵심 기능에 집중하는 리더가 필요
- 텍스트 파일과 EPUB를 하나의 앱에서 읽을 수 있어야 함
- 향후 iOS 확장 가능성을 고려하여 크로스플랫폼 프레임워크 채택

### 1.3 Related Documents

- Design: `docs/02-design/features/ebook-reader.design.md` (예정)

---

## 2. Scope

### 2.1 In Scope

- [ ] 텍스트 파일(.txt) 열기 및 읽기
- [ ] EPUB 파일(.epub) 열기 및 읽기
- [ ] 압축 파일(.zip 등) 내 .txt/.epub 열기 및 읽기
- [ ] 기기 내 파일 탐색 및 선택 (파일 피커)
- [ ] 읽기 위치 저장 및 이어읽기
  - 단일 파일: 파일 내 위치
  - 압축 파일: (압축 내 파일 경로, 해당 파일 내 위치) 쌍으로 저장
- [ ] 최근 읽은 파일 목록 (Recent) - 선택 시 마지막 읽기 위치에서 이어읽기
- [ ] 기본 읽기 설정 (폰트 크기, 배경색, 밝기)
- [ ] 서재 (라이브러리) - 추가한 책 목록 관리
- [ ] Android 지원 (1차 타겟)

### 2.2 Out of Scope

- PDF 지원 (향후 확장 고려)
- DRM 보호 콘텐츠 지원
- 온라인 서점/스토어 연동
- 소셜 기능 (하이라이트 공유 등)
- iOS 빌드 (구조만 준비, 1차에서는 제외)
- 클라우드 동기화

---

## 3. Requirements

### 3.1 Functional Requirements

| ID | Requirement | Priority | Status |
|----|-------------|----------|--------|
| FR-01 | 기기에서 .txt, .epub, .zip 파일을 선택할 수 있다 | High | Pending |
| FR-02 | .txt 파일을 열어 내용을 화면에 표시한다 | High | Pending |
| FR-03 | .epub 파일을 파싱하여 챕터별로 읽을 수 있다 | High | Pending |
| FR-04 | .zip 등 압축 파일 내의 .txt/.epub 파일 목록을 탐색하고 열 수 있다 | High | Pending |
| FR-05 | 서재에서 추가한 책 목록을 확인할 수 있다 | High | Pending |
| FR-06 | 읽기 위치를 자동 저장하고 이어읽기 할 수 있다 | High | Pending |
| FR-07 | 압축 파일의 읽기 위치를 (내부 파일 경로, 파일 내 위치) 쌍으로 저장하고 복원한다 | High | Pending |
| FR-08 | 최근 읽은 파일 목록을 표시한다 | High | Pending |
| FR-09 | Recent 목록에서 파일 선택 시 마지막으로 읽던 위치에서 이어읽기 한다 | High | Pending |
| FR-10 | 폰트 크기를 조절할 수 있다 | Medium | Pending |
| FR-11 | 배경 테마를 변경할 수 있다 (밝은/어두운/세피아) | Medium | Pending |
| FR-12 | 목차(TOC)를 표시하고 챕터 이동이 가능하다 | Medium | Pending |
| FR-13 | 페이지 넘김 제스처 (스와이프/탭) 지원 | Medium | Pending |
| FR-14 | 검색 기능 (텍스트 내 키워드 검색) | Low | Pending |

### 3.2 Non-Functional Requirements

| Category | Criteria | Measurement Method |
|----------|----------|-------------------|
| Performance | 파일 열기 2초 이내 (10MB 이하 파일) | 실기기 테스트 |
| Performance | 페이지 전환 60fps 유지 | Profiler |
| Compatibility | Android 10 (API 29) 이상 지원 | 기기 테스트 |
| Storage | 앱 크기 50MB 이하 | APK 분석 |
| UX | 오프라인 완전 동작 (네트워크 불필요) | 비행기모드 테스트 |

---

## 4. Success Criteria

### 4.1 Definition of Done

- [ ] .txt 파일 열기 및 읽기 동작
- [ ] .epub 파일 열기 및 읽기 동작
- [ ] .zip 압축 파일 내 .txt/.epub 탐색 및 읽기 동작
- [ ] 읽기 위치 저장/복원 동작 (단일 파일 및 압축 파일 모두)
- [ ] 최근 읽은 파일 목록 표시 및 이어읽기 동작
- [ ] 서재에 책 추가/삭제 동작
- [ ] 읽기 설정 (폰트 크기, 테마) 동작
- [ ] Android 실기기에서 정상 구동

### 4.2 Quality Criteria

- [ ] Dart strict mode 적용 (analysis_options.yaml)
- [ ] 주요 화면 위젯 렌더링 테스트
- [ ] 빌드 성공 (Android APK/AAB)

---

## 5. Risks and Mitigation

| Risk | Impact | Likelihood | Mitigation |
|------|--------|------------|------------|
| EPUB 렌더링 라이브러리 성숙도 부족 | High | Medium | vocsy_epub_viewer, flutter_html + webview_flutter 복수 검토 |
| 대용량 파일(수백 MB) 메모리 이슈 | High | Medium | Dart Isolate 기반 청크 로딩, ListView.builder 가상 스크롤 적용 |
| 대용량 압축 파일 해제 시 메모리/시간 이슈 | High | Medium | 압축 파일 전체 해제 없이 스트리밍 방식으로 개별 파일 접근 (archive 패키지 활용) |
| 파일 접근 권한 이슈 (Android 13+) | High | High | file_picker 패키지 사용으로 Scoped Storage 준수 |
| WebView 기반 EPUB 렌더링 성능 | Medium | Low | webview_flutter 최적화, 필요 시 네이티브 렌더러 전환 |
| 눈동자 추적 네이티브 연동 복잡도 | High | Medium | Platform Channel + ML Kit(Android) / ARKit(iOS) 단계적 구현 |
| iOS 확장 시 Platform Channel 호환성 | Medium | Low | 플랫폼별 인터페이스 추상화, 단계적 구현 |

---

## 6. Architecture Considerations

### 6.1 Project Level Selection

| Level | Characteristics | Recommended For | Selected |
|-------|-----------------|-----------------|:--------:|
| **Starter** | Simple structure (`components/`, `lib/`, `types/`) | Static sites, portfolios, landing pages | |
| **Dynamic** | Feature-based modules, service layer | Web apps with backend, fullstack apps | **X** |
| **Enterprise** | Strict layer separation, DI, microservices | High-traffic systems, complex architectures | |

> **Dynamic** 선택 이유: Feature-based 모듈 구조가 리더 앱의 기능 분리(서재, 리더, 설정)에 적합. 백엔드 불필요하지만 로컬 데이터 관리가 필요.

### 6.2 Key Architectural Decisions

| Decision | Options | Selected | Rationale |
|----------|---------|----------|-----------|
| Framework | React Native CLI / Expo / Flutter | **Flutter (stable)** | Dart Isolate로 대용량 처리, 눈동자 추적 등 네이티브 확장 용이 |
| Navigation | GoRouter / Navigator 2.0 | **GoRouter** | 선언형 라우팅, 딥링크 지원, Flutter 공식 권장 |
| State Management | Provider / Riverpod / Bloc | **Riverpod** | 타입 안전, 비동기 처리 우수, 테스트 용이 |
| EPUB Rendering | vocsy_epub_viewer / flutter_html | **vocsy_epub_viewer** | WebView 기반 EPUB 렌더링, 검증된 패키지 |
| TXT Rendering | Text Widget / CustomPainter | **Text Widget + ListView.builder** | 가상 스크롤로 대용량 파일 대응 |
| File Access | path_provider + dart:io | **path_provider + dart:io** | Flutter 공식, Isolate에서 직접 파일 I/O 가능 |
| File Picker | file_picker | **file_picker** | Scoped Storage 준수, Android/iOS 통합 지원 |
| Local Storage | sqflite / drift / Hive | **drift (sqflite 기반)** | 타입 안전 ORM, 서재 메타데이터 및 읽기 위치 관리 |
| Styling | ThemeData / flex_color_scheme | **ThemeData + flex_color_scheme** | Material 3 기반, 다크/라이트/세피아 테마 관리 |
| Testing | flutter_test / integration_test | **flutter_test + integration_test** | 위젯 테스트 및 통합 테스트 |
| Language | Dart | **Dart** | Flutter 기본, Isolate 멀티스레딩, 강타입 |
| Native Extension | Platform Channel | **Platform Channel** | 눈동자 추적 (ML Kit / ARKit) 연동 인터페이스 |

### 6.3 Clean Architecture Approach

```
Selected Level: Dynamic

Folder Structure Preview:
┌─────────────────────────────────────────────────────┐
│  kreader/                                           │
│  ├── lib/                                           │
│  │   ├── main.dart            # 앱 진입점           │
│  │   ├── app/                                       │
│  │   │   └── router.dart      # GoRouter 설정       │
│  │   ├── widgets/             # 공통 UI 위젯        │
│  │   │   ├── book_card.dart                         │
│  │   │   ├── reader_view.dart                       │
│  │   │   └── ...                                    │
│  │   ├── features/            # 기능별 모듈         │
│  │   │   ├── library/         # 서재 기능           │
│  │   │   │   ├── library_screen.dart                │
│  │   │   │   └── library_provider.dart              │
│  │   │   ├── reader/          # 리더 기능           │
│  │   │   │   ├── txt_reader.dart                    │
│  │   │   │   ├── epub_reader.dart                   │
│  │   │   │   └── reader_provider.dart               │
│  │   │   └── settings/        # 설정 기능           │
│  │   │       ├── settings_screen.dart               │
│  │   │       └── settings_provider.dart             │
│  │   ├── services/            # 비즈니스 로직       │
│  │   │   ├── file_service.dart   # 파일 I/O         │
│  │   │   ├── book_parser.dart    # 파일 파싱        │
│  │   │   └── storage_service.dart # 로컬 DB         │
│  │   └── models/              # Dart 데이터 모델    │
│  │       └── book.dart                              │
│  ├── android/                 # Android 네이티브    │
│  ├── ios/                     # iOS 네이티브        │
│  ├── assets/                  # 정적 자원           │
│  ├── pubspec.yaml             # Flutter 의존성      │
│  └── analysis_options.yaml   # Dart lint 설정      │
└─────────────────────────────────────────────────────┘
```

---

## 7. Convention Prerequisites

### 7.1 Existing Project Conventions

- [ ] `CLAUDE.md` has coding conventions section
- [ ] `analysis_options.yaml` (Dart lint 규칙)
- [ ] `pubspec.yaml` (의존성 및 메타데이터)

> 신규 프로젝트이므로 `flutter create` 시 기본 설정 생성 예정.

### 7.2 Conventions to Define/Verify

| Category | Current State | To Define | Priority |
|----------|---------------|-----------|:--------:|
| **Naming** | missing | PascalCase (클래스/위젯), snake_case (파일/변수/함수) | High |
| **Folder structure** | missing | Feature-based 모듈 구조 (위 6.3 참조) | High |
| **Import order** | missing | dart: > package: > 내부 모듈 순 | Medium |
| **Error handling** | missing | try-catch + 사용자 친화적 에러 메시지, Isolate 예외 처리 | Medium |

### 7.3 Environment Variables Needed

| Variable | Purpose | Scope |
|----------|---------|-------|
| (없음) | 오프라인 앱이므로 환경 변수 불필요 | - |

> 서버 연동 없음. 모든 데이터는 로컬에 저장.

---

## 8. Next Steps

1. [ ] Design 문서 작성 (`/pdca design ebook-reader`)
2. [ ] Flutter 프로젝트 초기화 (`flutter create kreader`)
3. [ ] 핵심 기능 구현 시작

---

## Version History

| Version | Date | Changes | Author |
|---------|------|---------|--------|
| 0.1 | 2026-02-13 | Initial draft | kimhc |
| 0.2 | 2026-02-23 | Framework 변경: Expo → Flutter (대용량 파일 처리, 눈동자 추적 대응) | kimhc |
| 0.3 | 2026-02-23 | 압축 파일 지원 및 Recent 목록 기능 추가 | kimhc |
