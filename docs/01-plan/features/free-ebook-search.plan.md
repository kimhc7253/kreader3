# Plan: free-ebook-search

> **Summary**: 앱 내에서 무료 전자책을 검색하고 다운로드하는 기능
>
> **Project**: kreader
> **Feature**: free-ebook-search
> **Author**: kimhc
> **Date**: 2026-03-19
> **Status**: Draft

---

## 1. 개요

### 1.1 목적

kreader 앱에서 외부 무료 전자책 소스를 검색하고,
원하는 책을 직접 다운로드하여 라이브러리에 추가하는 기능을 제공한다.
파일 관리자나 외부 앱 없이도 앱 내에서 콘텐츠를 확보할 수 있다.

### 1.2 배경

- 현재 kreader는 기기에 있는 파일만 읽을 수 있음
- 새 콘텐츠를 얻으려면 외부 브라우저 → 다운로드 → 파일 이동의 번거로운 과정 필요
- 합법적 무료 전자책 소스를 앱 내에서 직접 검색/다운로드하면 UX 개선
- 영어 고전(Gutenberg) + 한국어 자료(dlibrary.go.kr)를 우선 지원

---

## 2. 요구사항

### 2.1 핵심 기능 (Must Have)

| ID | 요구사항 | 우선순위 |
|----|----------|----------|
| F-01 | 책 제목 / 저자명으로 전자책 검색 | High |
| F-02 | 검색 결과 목록 표시 (제목, 저자, 언어, 포맷, 소스) | High |
| F-03 | 선택한 책을 앱 내 다운로드 디렉토리에 저장 | High |
| F-04 | 다운로드 진행률 표시 | High |
| F-05 | 다운로드 완료 후 라이브러리에 자동 추가 | High |
| F-06 | 소스 탭 전환 (Gutenberg / 국립디지털도서관) | High |

### 2.2 부가 기능 (Should Have)

| ID | 요구사항 | 우선순위 |
|----|----------|----------|
| F-07 | 언어 필터 (한국어 / 영어 등) | Medium |
| F-08 | 포맷 선택 (TXT / EPUB) | Medium |
| F-09 | 최근 검색어 기록 | Medium |
| F-10 | Standard Ebooks 소스 추가 (OPDS) | Medium |
| F-11 | Feedbooks 소스 추가 (OPDS) | Medium |
| F-12 | 국립중앙도서관 소스 추가 | Medium |

### 2.3 제외 범위 (Out of Scope)

- 유료 전자책 구매
- DRM 처리 (Open Library 대출 방식 제외)
- 저작권이 있는 콘텐츠 스크래핑

---

## 3. 데이터 소스

### Phase 1 (우선 구현)

#### 3.1 Gutenberg (gutendex.com)

- API: `https://gutendex.com/books/` (비공식 REST JSON API, 무료)
- 지원 포맷: TXT, EPUB
- 언어 필터 파라미터 지원
- 인증 불필요

```
GET https://gutendex.com/books/?search={query}&languages={lang}

Response (JSON):
{
  "count": 123,
  "results": [
    {
      "id": 1342,
      "title": "Pride and Prejudice",
      "authors": [{"name": "Austen, Jane"}],
      "languages": ["en"],
      "formats": {
        "application/epub+zip": "https://...",
        "text/plain": "https://..."
      }
    }
  ]
}
```

#### 3.2 국립디지털도서관 (dlibrary.go.kr)

- API: 공공데이터포털 (`data.go.kr`) 연계 API
- 저작권 만료 고전 + 공공저작물 한국어 전자책 제공
- API 키 필요 (공공데이터포털 신청, 무료)
- 지원 포맷: EPUB, PDF

```
GET https://www.dlibrary.go.kr/openApi/rest/ebookService/getEbookList
    ?serviceKey={API_KEY}&keyword={query}&pageNo=1&numOfRows=20

Response (JSON):
{
  "response": {
    "body": {
      "items": [
        {
          "title": "...",
          "author": "...",
          "fileUrl": "https://...",
          "fileType": "epub"
        }
      ],
      "totalCount": 50
    }
  }
}
```

> **참고**: dlibrary.go.kr API 명세는 설계 단계에서 공공데이터포털 통해 정확한 엔드포인트/파라미터 확인 필요.

---

### Phase 2 (후속 구현)

#### 3.3 Standard Ebooks

- 방식: OPDS Atom XML
- URL: `https://standardebooks.org/opds`
- 고품질 EPUB, 영어만, ~800권
- XML 파싱 필요

#### 3.4 Feedbooks

- 방식: OPDS Atom XML
- URL: `https://feedbooks.com/catalog.atom`
- 공공 도메인 + 일부 무료 현대 작품
- XML 파싱 필요

#### 3.5 국립중앙도서관 (nl.go.kr)

- API: 공공데이터포털 연계
- API 키 필요
- 원문 제공 범위 및 다운로드 가능 여부 설계 단계에서 확인 필요

---

## 4. 기술 스택

| 항목 | 선택 | 이유 |
|------|------|------|
| HTTP 클라이언트 | `http` (기존) | 추가 의존성 없음 |
| JSON 파싱 | `dart:convert` (기존) | 추가 의존성 없음 |
| XML 파싱 (Phase 2) | `xml` 패키지 추가 | OPDS 소스 지원 시 |
| 다운로드 | `http` + `dart:io` | 스트림 다운로드로 진행률 추적 |
| 상태 관리 | Riverpod (기존) | 기존 패턴 유지 |
| 저장 위치 | `path_provider` (기존) | 앱 전용 디렉토리 |

---

## 5. UI 구조

### 5.1 진입점

- 홈 화면(라이브러리 탭) 상단 또는 FAB에 "전자책 검색" 버튼 추가

### 5.2 화면 구성

```
[검색 화면]
┌─────────────────────────────────┐
│  전자책 검색                     │
│  ┌─────────────────────────┐   │
│  │ 검색어 입력              │🔍 │
│  └─────────────────────────┘   │
│  [Gutenberg] [국립디지털도서관]  │  ← 소스 탭
│  [언어: 전체 ▼]  [포맷: 전체 ▼] │
│                                 │
│  검색 결과                       │
│  ┌─────────────────────────┐   │
│  │ 책 제목                  │   │
│  │ 저자명  |  언어  |  포맷  │   │
│  │               [다운로드] │   │
│  └─────────────────────────┘   │
│  ...                            │
└─────────────────────────────────┘
```

### 5.3 다운로드 상태

- 다운로드 중: 진행률 표시 (LinearProgressIndicator)
- 완료: "라이브러리에서 열기" 버튼 표시
- 실패: 에러 메시지 + 재시도 버튼

---

## 6. 영향 파일

### Phase 1

| 파일 | 변경 내용 |
|------|-----------|
| `lib/features/search/search_screen.dart` | 신규 — 검색 화면 |
| `lib/features/search/search_provider.dart` | 신규 — 검색 상태 관리 |
| `lib/services/gutenberg_service.dart` | 신규 — Gutenberg API 클라이언트 |
| `lib/services/dlibrary_service.dart` | 신규 — 국립디지털도서관 API 클라이언트 |
| `lib/services/download_service.dart` | 신규 — 파일 다운로드 서비스 |
| `lib/app/router.dart` | 검색 화면 라우트 추가 |
| `lib/features/library/library_screen.dart` | 검색 진입점 버튼 추가 |

### Phase 2 (추가)

| 파일 | 변경 내용 |
|------|-----------|
| `lib/services/opds_service.dart` | 신규 — OPDS XML 파서 + Standard Ebooks / Feedbooks |
| `lib/services/nll_service.dart` | 신규 — 국립중앙도서관 API 클라이언트 |

---

## 7. 제약 및 위험

| 항목 | 내용 |
|------|------|
| 네트워크 의존성 | 오프라인 시 검색/다운로드 불가 |
| gutendex.com 가용성 | 비공식 API이므로 장기 안정성 보장 없음 |
| dlibrary API 명세 | 설계 단계에서 공공데이터포털 통해 실제 응답 구조 확인 필요 |
| API 키 관리 | dlibrary API 키를 앱에 번들링 시 노출 위험 → 환경변수 또는 별도 설정 파일로 관리 |
| 저장 공간 | 대용량 EPUB 다운로드 시 용량 경고 필요 |
| 안드로이드 권한 | `INTERNET` 권한 이미 있음, 앱 전용 디렉토리 사용으로 저장소 권한 불필요 |

---

## 8. 구현 계획

### Phase 1 (우선)
- Gutenberg (gutendex.com) 검색 + 다운로드
- 국립디지털도서관 검색 + 다운로드
- 소스 탭 전환 UI
- 예상 소요: 3~4일

### Phase 2 (후속)
- Standard Ebooks / Feedbooks (OPDS)
- 국립중앙도서관
- 예상 소요: 2~3일

**의존성 추가**: Phase 1 없음 / Phase 2 `xml` 패키지 추가
