# 04 새 Firebase 프로젝트·앱 식별 전환

Claude Code에 이 파일 전체를 붙여 넣어 실행합니다.

---

## 실행 전에 사람이 할 일

1. 터미널에서 `firebase login:list`로 확인한다. westone 계정(`westone251113@gmail.com`)이 없으면 `firebase login:add`로 추가한다.
2. `config/dev.json`의 `KAKAO_REST_API_KEY` 값을 새 카카오 앱(앱 ID 1669547)의 REST API 키로 바꾼다.
   - 키는 Kakao Developers → 앱 → 플랫폼 키에서 복사한다.
   - 이 파일은 git에 올라가지 않는다.

## 역할과 목표

너는 개굴책방(`gaegul_bookstore`)을 westone 명의의 새 Firebase 프로젝트와 새 앱 식별자로 옮기는 개발자다.
이 단계의 목표는 다섯 가지다.
1. 앱을 새 Firebase 프로젝트 `gaegulbook-app`에 연결하고, 학생팀 프로젝트 `gaegul-library` 설정을 저장소에서 없앤다.
2. 앱 식별을 바꾼다.
   - 패키지 ID·번들 ID: `kr.westone.gaegulbook`
   - 앱 이름: "개굴책방"
   - iOS 프로젝트를 만든다.
3. App Check·Remote Config·Crashlytics·Analytics를 연결한다.
4. Firestore 보안 규칙·인덱스·Remote Config 기본값을 저장소 파일로 관리하고 배포한다.
5. Firestore 경로를 새 구조(`users/{uid}/...`)로 옮기고, 경로를 한곳에서 정하는 저장소(repository) 계층을 만든다.

먼저 읽을 것:
- `CLAUDE.md`
- `docs/dev/주석_규칙.md` (코드를 쓰거나 고치기 전에 매번)
- `docs/dev/00_개발_로드맵.md`
- `docs/dev/Firebase_설정_기록.md` (콘솔에서 이미 해 둔 설정)
- `docs/dev/reports/03_결과.md` (6장 "다음 단계 메모")
- `docs/개굴책방_최종기획서.md` 5장(Firestore 구조)과 6장(계정)

## 이미 콘솔에서 해 둔 것 (2026-11-27)

| 항목 | 상태 |
|---|---|
| Firebase 프로젝트 | `gaegulbook-app` (westone 계정), Blaze, 월 1만 원 예산 알림 |
| 등록된 앱 | Android `kr.westone.gaegulbook`, iOS `kr.westone.gaegulbook` |
| Authentication | Google 로그인 켜짐. SHA 지문은 아직 없음 |
| Firestore | `(default)`, asia-northeast3(서울), 모든 접근 거부 규칙 |
| AI Logic | Gemini Developer API 켜짐(`FirebaseAI.googleAI()`와 일치). App Check 강제는 아직 끔 |
| 카카오 | 새 앱 ID 1669547. 네이티브 앱 키에 패키지·번들 ID 등록. 키 해시는 아직 없음 |

## 결정 사항

- 학생팀 프로젝트 `gaegul-library`의 데이터는 옮기지 않는다. 새 프로젝트는 빈 데이터로 시작한다(기획서: 기존 프로젝트 폐기).
- pubspec 이름 `gaegul_bookshop`은 `gaegulbook`으로 바꾼다. 테스트·도구의 `package:` import도 함께 바꾼다.
- 플랫폼은 Android·iOS만 연결한다. 웹·Windows·macOS 설정은 `firebase_options.dart`에서 뺀다.
- Firestore 새 경로 (이 단계는 위치만 옮긴다. 컬렉션의 내용·이름 개편은 해당 단계에서 한다):

| 지금 | 04 이후 | 개편 단계 |
|---|---|---|
| `readingUsers/{uid}` | `users/{uid}` | - |
| `readingProfiles/{uid}` | `users/{uid}`의 필드(닉네임·취향 등) | 12 |
| `readingUsers/{uid}/books` | `users/{uid}/books` | - |
| `readingUsers/{uid}/sessions` | `users/{uid}/sessions` | 07 |
| `readingUsers/{uid}/reviews` | `users/{uid}/reviews` | 09(`dailyEntries`·`bookCards`) |
| `readingUsers/{uid}/bookNotes`·`predictions`·`_ids` | `users/{uid}/` 아래 같은 이름 | 07·09 |

- 보안 규칙 기본: `users/{uid}/**`는 본인만 읽고 쓴다. `bookDossiers/**`는 로그인 사용자 읽기만(쓰기는 서버). 그 밖은 모두 거부.
- 서버 코드는 저장소에 없다. 앱은 지금 서버 함수를 부르지 않는다. 03 보고서 6장의 "서버의 `free`·`mirror` 처리"는 해당 없음으로 정리한다. 서버는 05에서 새로 만든다.

## 하지 말 것

- 키·비밀값을 저장소에 넣지 않는다(`config/dev.json`, keystore, 서비스 계정 파일).
  - `google-services.json`·`GoogleService-Info.plist`·`firebase_options.dart`는 공개 설정값이라 커밋한다.
- App Check 강제(enforcement)는 켜지 않는다. 디버그 토큰 등록 전에 켜면 앱이 막힌다.
- 콘솔에서 Firebase 프로젝트 설정(요금제·결제·앱 삭제)을 바꾸지 않는다. CLI로 바꾸는 것은 SHA 등록과 규칙·인덱스·Remote Config 배포까지다.
- 화면 디자인은 바꾸지 않는다.
- main과 `archive/original`은 건드리지 않고, 병합·리베이스·push하지 않는다.

## 작업 순서

각 묶음이 끝날 때마다 `flutter analyze`, `flutter test`, `dart run tool/check_comment_rules.dart`를 돌리고 커밋한다.

### 0. 준비
1. `develop` 브랜치인지 확인한다.
2. `git status`를 본다. `docs/dev/`(이 프롬프트·로드맵·`Firebase_설정_기록.md`) 변경만 있으면 `문서: 04 프롬프트와 Firebase 설정 기록`으로 먼저 커밋한다. 그 밖의 변경이 있으면 건드리지 말고 사용자에게 알린다.
3. `firebase login:list`로 westone 계정이 있는지 확인한다.
   - 없으면 멈추고 사용자에게 `firebase login:add`를 요청한다.
   - 있으면 이 저장소의 Firebase 명령에 `--account westone251113@gmail.com`을 붙이거나 `firebase login:use`로 고른다.
4. `flutterfire` CLI가 없으면 `dart pub global activate flutterfire_cli`로 설치한다.

### 1. 앱 식별 전환
1. pubspec `name`을 `gaegulbook`으로 바꾸고, import를 모두 고친다.
2. Android 식별을 바꾼다.
   - `namespace`·`applicationId`를 `kr.westone.gaegulbook`으로 바꾼다.
   - `MainActivity`를 `kotlin/kr/westone/gaegulbook/`로 옮기고 package 선언을 고친다.
   - `android:label`을 "개굴책방"으로 한다.
   - 옛 `com/example/frogbookstore` 폴더는 지운다.
3. iOS 프로젝트를 만든다.
   - 명령: `flutter create --platforms=ios --org kr.westone --project-name gaegulbook .`
   - 기존 파일을 덮어쓰지 않았는지 `git status`로 확인한다.
   - 번들 ID는 `kr.westone.gaegulbook`, 표시 이름(`CFBundleDisplayName`)은 "개굴책방"으로 한다.
4. `MaterialApp.title`을 '개굴책방'으로 한다.
5. 커밋: `설정: 앱 식별을 kr.westone.gaegulbook으로 전환`

### 2. 서명 지문 등록
1. 디버그 keystore(`%USERPROFILE%\.android\debug.keystore`)의 SHA-1·SHA-256을 `keytool`로 읽는다. 없으면 디버그 빌드를 한 번 해서 만든다.
2. 두 지문을 Firebase Android 앱에 등록한다: `firebase apps:android:sha:create <앱 ID> <지문> --project gaegulbook-app`.
3. 카카오 키 해시를 계산해 보고서에 적는다.
   - 계산: SHA-1 바이트를 base64로 바꾼 값.
   - 카카오 콘솔 등록은 사람이 한다.
4. 지문 값은 공개돼도 되는 값이지만 저장소 파일에는 적지 않고 보고서에만 적는다.

### 3. Firebase 연결
1. 실행: `flutterfire configure --project=gaegulbook-app --platforms=android,ios --android-package-name=kr.westone.gaegulbook --ios-bundle-id=kr.westone.gaegulbook --yes`
   - 2번에서 SHA를 등록한 뒤에 해야 `google-services.json`에 Google 로그인용 OAuth 클라이언트가 들어간다.
2. Windows에서 iOS Xcode 프로젝트 연결이 실패하면 처리가 다음과 같다.
   - `firebase_options.dart`에 iOS 값이 들어갔고 `ios/Runner/GoogleService-Info.plist`가 생겼는지 확인한다.
   - 남은 Xcode 연결은 보고서에 "Mac에서 할 일"로 적는다.
3. `firebase.json`·`.firebaserc`에서 `gaegul-library`와 학생팀 앱 ID를 모두 없앤다. `grep -rn "gaegul-library\|288236133235" .`(build 폴더 제외) 결과가 0줄이어야 한다.
4. Google 로그인 웹 클라이언트 ID를 연결한다.
   - 값은 `google-services.json`의 `client_type: 3` 값이다.
   - 이 값을 `config/dev.example.json`에 `GOOGLE_WEB_CLIENT_ID` 항목으로 추가하고, `config/dev.json`에도 넣는다.
   - 공개 값이지만 기존 방식(`--dart-define-from-file`)을 따른다.
5. 커밋: `설정: 새 Firebase 프로젝트 gaegulbook-app 연결`

### 4. App Check·Remote Config·Crashlytics·Analytics
1. App Check 설정을 바꾼다.
   - `androidProvider`(지원 중단) → `providerAndroid`. 디버그는 `AndroidDebugProvider`, 출시는 `AndroidPlayIntegrityProvider`.
   - iOS도 같이 설정한다. 디버그는 debug provider, 출시는 App Attest(필요하면 DeviceCheck를 대신 사용).
   - 디버그 실행 때 출력되는 디버그 토큰을 콘솔에 등록하는 방법을 보고서에 적는다.
2. Remote Config를 연결한다.
   - `firebase_remote_config`를 추가한다.
   - `lib/core/config/ai_config.dart`의 모델명을 Remote Config 값(`ai_model_chat` 등, 지금 쓰는 모델 수만큼)으로 읽는다. 앱 안의 기본값은 지금 값 그대로 둔다.
   - 시작 때 가져오기는 화면을 막지 않는다. 짧은 시간 제한을 두고, 실패하면 기본값을 쓴다.
   - 템플릿 파일 `remoteconfig.template.json`을 만들고 `firebase.json`에 연결한다.
3. Crashlytics를 연결한다.
   - `firebase_crashlytics`와 Gradle 플러그인을 추가한다.
   - Flutter 오류(`FlutterError.onError`)와 비동기 오류(`PlatformDispatcher.instance.onError`)를 기록한다.
   - 디버그 빌드에서는 수집을 끈다.
4. Analytics를 연결한다.
   - `firebase_analytics`를 추가한다.
   - 이벤트 4개를 한 파일(`lib/core/analytics/app_events.dart`)에서 정의한다: 가입 완료, 오늘의 이야기 시작, 대화 턴, 카드 생성.
   - 이미 있는 흐름에 연결할 수 있는 곳만 연결한다. 연결 못 한 이벤트는 보고서에 단계와 함께 적는다.
5. 커밋을 기능마다 나눈다: `설정: App Check provider 정리`, `기능: Remote Config로 AI 모델명 관리`, `설정: Crashlytics 연결`, `기능: Analytics 핵심 이벤트`

### 5. Firestore 경로와 저장소 계층
1. `lib/core/data/firestore_paths.dart`에 경로를 한곳에서 정한다(위 결정 표).
2. 화면·서비스 코드가 `FirebaseFirestore.instance.collection(...)`을 직접 쓰지 않게 바꾼다.
   - 컬렉션마다 저장소 클래스를 둔다. 이미 있는 `shelf_repository`·`review_repository`를 이어서 쓰고, `ReadingApi`의 경로 함수는 저장소로 옮긴다.
   - `grep -rn "collection(" lib`의 결과는 `firestore_paths.dart`와 저장소 파일만 남아야 한다.
3. `readingProfiles/{uid}`의 필드는 `users/{uid}` 문서로 합친다. 필드 이름이 겹치면 멈추지 말고 보고서에 적은 뒤 앞에 `profile` 묶음을 둔다.
4. 탈퇴(`account_deletion.dart`)는 `users/{uid}`와 그 아래 하위 컬렉션 전부를 지우도록 맞춘다.
5. 다른 사용자의 문서를 읽는 코드가 있으면 보고서에 적는다. 규칙은 본인만 허용으로 둔다.
6. 저장소 테스트를 추가한다(`fake_cloud_firestore`가 이미 있으면 사용, 없으면 추가해도 된다).
7. 커밋: `정리: Firestore 경로를 users 아래로 옮기고 저장소 계층으로 모음`

### 6. 규칙·인덱스 배포
1. `firestore.rules`와 `firestore.indexes.json`을 저장소에 만든다. 인덱스는 코드의 복합 쿼리에서 필요한 것만 넣는다.
2. `firebase.json`에 `firestore`(규칙·인덱스·database `(default)`) 항목을 추가한다.
3. 규칙 테스트를 할 수 있으면 에뮬레이터(`firebase emulators:exec`)로 다음을 확인한다.
   - 본인 읽기·쓰기 허용
   - 남의 문서 거부
   - `bookDossiers` 쓰기 거부
   - 에뮬레이터를 쓸 수 없으면(Java 없음 등) 보고서에 적는다.
4. 배포: `firebase deploy --only firestore,remoteconfig --project gaegulbook-app`
5. 커밋: `서버: Firestore 규칙·인덱스·Remote Config 기본값 배포`

### 7. 확인
1. `flutter build apk --debug --dart-define-from-file=config/dev.json`로 빌드한다.
2. 기기나 에뮬레이터를 쓸 수 있으면 다음을 확인한다. 쓸 수 없으면 사람이 확인할 목록으로 보고서에 남긴다.
   - Google 로그인
   - 책 검색(새 카카오 키)
   - 책 등록 → Firestore `users/{uid}/books`에 문서가 생기는지
   - AI 대화 한 턴
   - App Check 디버그 토큰 출력

### 8. 문서
1. `CLAUDE.md`·`README.md`를 고친다.
   - 프로젝트 ID, 패키지 ID, 실행 명령(`--dart-define-from-file`)
   - `firebase` 명령은 westone 계정으로 쓴다는 점
   - 경로 규칙("Firestore 경로는 `firestore_paths.dart`에서만")
2. 로드맵 04 상태를 "완료"로 바꾼다.
3. 커밋: `문서: 04 반영`

## 완료 기준

- [ ] `gaegul-library`·`com.example.frogbookstore`·`gaegul_bookshop` 저장소 내 0줄 (build·.dart_tool 제외)
- [ ] Android·iOS가 `gaegulbook-app`에 연결, 앱 이름 "개굴책방"
- [ ] App Check provider 새 방식, Remote Config·Crashlytics·Analytics 연결
- [ ] Firestore 경로 `users/{uid}/...`, 직접 `collection(` 호출은 경로·저장소 파일에만
- [ ] 규칙·인덱스·Remote Config 템플릿 저장소 관리 및 배포
- [ ] `flutter analyze` 오류 0, `flutter test` 전부 통과, `check_comment_rules` 통과
- [ ] 디버그 APK 빌드 성공
- [ ] 보고서 작성

## 보고서

`docs/dev/reports/04_결과.md`에 다음을 쓴다.
1. 바뀐 식별자 표(이전 → 이후: 패키지, 번들 ID, pubspec 이름, 앱 이름, Firebase 프로젝트·앱 ID)
2. 등록한 SHA-1·SHA-256과 카카오 키 해시(사람이 카카오 콘솔에 넣을 값)
3. Firestore 경로 이전 표와 저장소 클래스 목록, 필드 충돌·남의 문서 읽기 여부
4. 배포한 규칙 요약과 테스트 결과
5. Remote Config 키 목록과 기본값, Analytics 이벤트 연결 현황
6. 사람이 할 일
   - 카카오 키 해시 등록
   - App Check 디버그 토큰 등록
   - Mac에서 할 iOS 작업
   - 기기 확인 목록
7. 다음 단계(05) 메모

마지막에 위 내용을 요약해서 알려 줘. 병합과 push는 하지 않는다.
