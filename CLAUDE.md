# kreader 개발 규칙

## 앱 설치

앱을 빌드 후 설치할 때는 **반드시 `adb install -r`** 을 사용한다.
`flutter install`은 기존 앱을 삭제 후 재설치하여 DB(읽기 기록, 위치, 설정)가 초기화되므로 사용 금지.

빌드는 release로 빌드해서 설치한다.

```bash
flutter build apk --release
adb -s <DEVICE_ID> install -r build/app/outputs/flutter-apk/app-release.apk
```

현재 기기 ID: `R3CX306A9WE` (SM S926N)

## UI 디자인

UI 디자인 작업은 **반드시 Pencil MCP**를 사용한다.
디자인 파일 경로: `ui.pen` (프로젝트 루트)
