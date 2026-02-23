# eBook Reader Planning Document

> **Summary**: Android(+iOS) 크로스플랫폼 eBook/텍스트 파일 리더 앱
>
> **Project**: kreader
> **Version**: 0.1.0
> **Author**: kimhc
> **Date**: 2026-02-13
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
- [ ] 기기 내 파일 탐색 및 선택 (파일 피커)
- [ ] 읽기 진행률 저장 및 이어읽기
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
| FR-01 | 기기에서 .txt, .epub 파일을 선택할 수 있다 | High | Pending |
| FR-02 | .txt 파일을 열어 내용을 화면에 표시한다 | High | Pending |
| FR-03 | .epub 파일을 파싱하여 챕터별로 읽을 수 있다 | High | Pending |
| FR-04 | 서재에서 추가한 책 목록을 확인할 수 있다 | High | Pending |
| FR-05 | 읽기 위치를 자동 저장하고 이어읽기 할 수 있다 | High | Pending |
| FR-06 | 폰트 크기를 조절할 수 있다 | Medium | Pending |
| FR-07 | 배경 테마를 변경할 수 있다 (밝은/어두운/세피아) | Medium | Pending |
| FR-08 | 목차(TOC)를 표시하고 챕터 이동이 가능하다 | Medium | Pending |
| FR-09 | 페이지 넘김 제스처 (스와이프/탭) 지원 | Medium | Pending |
| FR-10 | 검색 기능 (텍스트 내 키워드 검색) | Low | Pending |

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
- [ ] 서재에 책 추가/삭제 동작
- [ ] 읽기 위치 저장/복원 동작
- [ ] 읽기 설정 (폰트 크기, 테마) 동작
- [ ] Android 실기기에서 정상 구동

### 4.2 Quality Criteria

- [ ] TypeScript strict mode 적용
- [ ] 주요 화면 컴포넌트 렌더링 테스트
- [ ] 빌드 성공 (Android APK/AAB)

---

## 5. Risks and Mitigation

| Risk | Impact | Likelihood | Mitigation |
|------|--------|------------|------------|
| EPUB 렌더링 라이브러리 호환성 문제 | High | Medium | 복수 라이브러리 검토 (epubjs-react-native, react-native-readium) |
| 대용량 파일 메모리 이슈 | Medium | Medium | 청크 단위 로딩, 가상 스크롤 적용 |
| 파일 접근 권한 이슈 (Android 13+) | High | High | expo-document-picker 사용으로 Scoped Storage 준수 |
| WebView 기반 EPUB 렌더링 성능 | Medium | Low | React Native New Architecture 활용, 최적화 |
| iOS 확장 시 네이티브 모듈 호환성 | Medium | Low | Expo Managed Workflow 유지, 필요 시 Config Plugin 활용 |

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
| Framework | React Native CLI / Expo | **Expo (SDK 52+)** | 빠른 개발, EAS Build, iOS 확장 용이 |
| Navigation | React Navigation / Expo Router | **Expo Router** | 파일 기반 라우팅, Expo 기본 통합 |
| State Management | Context / Zustand / Redux | **Zustand** | 가볍고 간단, 보일러플레이트 최소 |
| EPUB Rendering | epubjs-react-native / react-native-readium | **@epubjs-react-native/core** | Expo 호환, WebView 기반 안정적 |
| TXT Rendering | 커스텀 뷰 / WebView | **커스텀 네이티브 Text 컴포넌트** | 성능 우수, 스타일링 자유도 |
| File Access | expo-file-system / react-native-fs | **expo-file-system** | Expo 공식, Managed Workflow 호환 |
| File Picker | expo-document-picker / react-native-document-picker | **expo-document-picker** | Expo 공식, Scoped Storage 준수 |
| Local Storage | AsyncStorage / MMKV / SQLite | **expo-sqlite** | 서재 메타데이터, 읽기 위치 등 구조화 데이터 관리 |
| Styling | StyleSheet / NativeWind / Tamagui | **NativeWind (Tailwind)** | 빠른 스타일링, 웹 확장 가능 |
| Testing | Jest / Detox | **Jest + React Native Testing Library** | 단위/컴포넌트 테스트 |
| Language | JavaScript / TypeScript | **TypeScript** | 타입 안전성 |

### 6.3 Clean Architecture Approach

```
Selected Level: Dynamic

Folder Structure Preview:
┌─────────────────────────────────────────────────────┐
│  kreader/                                           │
│  ├── app/                    # Expo Router pages    │
│  │   ├── (tabs)/             # 탭 네비게이션        │
│  │   │   ├── index.tsx       # 서재 (홈)            │
│  │   │   └── settings.tsx    # 설정                 │
│  │   ├── reader/                                    │
│  │   │   └── [id].tsx        # 리더 화면            │
│  │   └── _layout.tsx         # 루트 레이아웃        │
│  ├── src/                                           │
│  │   ├── components/         # 공통 UI 컴포넌트     │
│  │   │   ├── BookCard.tsx                           │
│  │   │   ├── ReaderView.tsx                         │
│  │   │   └── ...                                    │
│  │   ├── features/           # 기능별 모듈          │
│  │   │   ├── library/        # 서재 기능            │
│  │   │   ├── reader/         # 리더 기능            │
│  │   │   │   ├── TxtReader.tsx                      │
│  │   │   │   ├── EpubReader.tsx                     │
│  │   │   │   └── hooks/                             │
│  │   │   └── settings/       # 설정 기능            │
│  │   ├── services/           # 비즈니스 로직        │
│  │   │   ├── fileService.ts  # 파일 I/O             │
│  │   │   ├── bookParser.ts   # 파일 파싱            │
│  │   │   └── storageService.ts # 로컬 DB            │
│  │   ├── stores/             # Zustand stores       │
│  │   │   ├── useLibraryStore.ts                     │
│  │   │   └── useReaderStore.ts                      │
│  │   └── types/              # TypeScript 타입      │
│  │       └── book.ts                                │
│  ├── assets/                 # 정적 자원            │
│  ├── app.json                # Expo 설정            │
│  ├── package.json                                   │
│  └── tsconfig.json                                  │
└─────────────────────────────────────────────────────┘
```

---

## 7. Convention Prerequisites

### 7.1 Existing Project Conventions

- [ ] `CLAUDE.md` has coding conventions section
- [ ] ESLint configuration
- [ ] Prettier configuration
- [ ] TypeScript configuration (`tsconfig.json`)

> 신규 프로젝트이므로 Expo 초기화 시 기본 설정 생성 예정.

### 7.2 Conventions to Define/Verify

| Category | Current State | To Define | Priority |
|----------|---------------|-----------|:--------:|
| **Naming** | missing | PascalCase (컴포넌트), camelCase (함수/변수) | High |
| **Folder structure** | missing | Feature-based 모듈 구조 (위 6.3 참조) | High |
| **Import order** | missing | React > 외부 라이브러리 > 내부 모듈 > 타입 | Medium |
| **Error handling** | missing | try-catch + 사용자 친화적 에러 메시지 | Medium |

### 7.3 Environment Variables Needed

| Variable | Purpose | Scope |
|----------|---------|-------|
| (없음) | 오프라인 앱이므로 환경 변수 불필요 | - |

> 서버 연동 없음. 모든 데이터는 로컬에 저장.

---

## 8. Next Steps

1. [ ] Design 문서 작성 (`/pdca design ebook-reader`)
2. [ ] Expo 프로젝트 초기화
3. [ ] 핵심 기능 구현 시작

---

## Version History

| Version | Date | Changes | Author |
|---------|------|---------|--------|
| 0.1 | 2026-02-13 | Initial draft | kimhc |
