# 개굴책방 Firebase 설정 기록

작성: 2026-11-27 · 박건준(Claude 작업)

## 1. 완료한 설정 (westone251113@gmail.com 계정)

| 항목 | 값 |
|---|---|
| 프로젝트 ID | `gaegulbook-app` |
| 프로젝트 이름 | gaegulbook-app |
| Google 애널리틱스 | 새 계정, 위치 대한민국, Google 데이터 공유 전부 끔 |
| Gemini 콘솔 도우미 | 끔 |
| Android 앱 | `kr.westone.gaegulbook` (닉네임 "개굴책방 Android") |
| iOS 앱 | `kr.westone.gaegulbook` (닉네임 "개굴책방 iOS") |
| Authentication | Google 로그인 사용, 공개 이름 "개굴책방", 지원 이메일 westone251113@gmail.com |
| Firestore | Standard 버전, `(default)`, **asia-northeast3(서울)**, 프로덕션 모드(전부 거부 규칙) |
| AI Logic | Gemini Developer API 사용 설정(앱 코드의 `FirebaseAI.googleAI()`와 일치), AI Monitoring 끔 |

- 구성 파일(`google-services.json`, `GoogleService-Info.plist`)은 받지 않았다. 04단계에서 `flutterfire configure --project=gaegulbook-app`으로 만든다.
- 켜진 주요 API: Cloud Firestore, Identity Toolkit, Firebase AI Logic, Gemini API, Remote Config, Installations, FCM.

## 2. 요금제·카카오 (2026-11-27 추가)

| 항목 | 값 |
|---|---|
| 요금제 | **Blaze** (결제 계정 "내 결제 계정" 연결) |
| 예산 알림 | 월 10,000원, 50%·90%·100%에서 메일 (알림만, 자동 차단 아님) |
| 무료 체험 | Google Cloud 크레딧 약 ₩402,977, 90일 |
| 카카오 앱 | Kakao Developers 앱 ID `1669547`, 이름 "개굴책방", 회사 westone, 카테고리 도서/참고자료 |
| 카카오 네이티브 앱 키 | Android 패키지·iOS 번들 ID `kr.westone.gaegulbook` 등록 |
| 카카오 로그인 | 사용 ON, OpenID Connect OFF. 12단계 방식: 앱 SDK 로그인 → 서버 `kakaoSignIn`이 토큰 확인 → Firebase 커스텀 토큰(uid `kakao:{회원번호}`) |
| 카카오 동의항목 | 받지 않는다(닉네임·성별·연령대는 가입 화면에서 직접) |
| 카카오 연결 끊기 알림(웹훅) | `https://asia-northeast3-gaegulbook-app.cloudfunctions.net/kakaoUnlinkWebhook` (12단계 배포, 2026-12-01 Kakao Developers 등록 완료(POST)) |
| 카카오 어드민 키 | Secret Manager `KAKAO_ADMIN_KEY`(12단계, 값은 적지 않는다) |

- 키 값은 이 문서에 적지 않는다. Kakao Developers → 앱 → 플랫폼 키에서 확인한다. REST API 키는 05단계에서 서버 Secret Manager에만 넣는다(앱에 넣지 않음).
- 기존 학생팀 카카오 키는 이제 쓰지 않는다. git 기록에 남은 옛 키는 학생팀 앱에서 폐기 요청.

## 3. 남은 사람 할 일

1. **국립중앙도서관 API 키**: 기획대로 직접 신청.
2. **Play Console·Apple Developer 계정**: App Check와 출시에 필요(D-U-N-S 포함).

## 4. 04단계 이후(앱 쪽)에서 이어서 할 일

- 카카오 **키 해시**(디버그·릴리스) 등록 — PC의 keystore에서 뽑아 Kakao Developers 네이티브 앱 키에 추가.
- 카카오 로그인 동의항목·연결 해제 웹훅 설정 — 12단계 보고서 5장(웹훅 URL은 위 표).
- 커스텀 토큰 서명 권한(`roles/iam.serviceAccountTokenCreator`, 대상 서비스 계정 `27909293589-compute@developer.gserviceaccount.com`): 그 서비스 계정 자신(카카오 로그인용, 2026-12-01 부여)과 `user:westone251113@gmail.com`(운영 점검 스크립트용, 2026-12-02 부여).
- AI Logic "인증된 사용자 모드" 적용 검토 — 로그인 전에 AI를 부르는 화면이 없을 때 켠다.
- Gemini 유료 등급이 필요해지면 Google AI Studio에서 결제 설정 확인.

- `flutterfire configure`로 새 프로젝트 연결, 기존 `gaegul-library` 설정 교체.
- Android 디버그 키 **SHA-1·SHA-256**을 Firebase Android 앱에 등록(Google 로그인과 App Check 디버그에 필요).
- App Check: Android Play Integrity(앱 서명 키 SHA-256 필요), iOS App Attest(Apple 팀 ID 필요) — Play Console·Apple Developer 계정 생성 후 등록.
- Crashlytics·Remote Config: 앱에 SDK 연결 후 콘솔에서 활성화.
- Firestore 보안 규칙·인덱스: 저장소의 `firestore.rules`로 관리하고 배포.

## 5. 참고: 잘못 만든 프로젝트

- `gaegulbook-westone` 프로젝트가 개인 계정(namespace.nada@gmail.com)에 만들어졌다. 사용하지 않는다.
- 지워도 ID는 재사용할 수 없다. 남겨 둘지, 지울지는 대표가 결정한다.

## 6. 05 이후 콘솔 설정 (2026-11-29)

| 항목 | 내용 |
|---|---|
| 예산 → Pub/Sub | 월 1만 원 예산에 토픽 `budget-alerts` 연결(`onBudgetAlert`) |
| Firestore TTL | 컬렉션 그룹 `requests`, 필드 `expireAt`. 12b(2026-12-02): `rateLimits.expireAt` 추가(`firestore.indexes.json`으로 배포, 로그인 전 IP 문서만 이 필드가 있다) |
| kill switch 메일 알림 | 로그 기반 알림 "개굴책방 kill switch 켜짐" (`severity>=ERROR AND jsonPayload.message="kill switch 켜짐"`), 채널 westone251113@gmail.com, 간격 1시간 |
| `system/guard` | 문서 생성, `killed: false` |
| Agent Platform(Vertex AI) API | 사용 설정(06 서버 Gemini·임베딩용) |
| 결제 계정 | 2026-11-30 무료 체험 → 정식 계정 전환(크레딧 ₩402,977·잔여 기간 유지). Vertex AI 403 해결용 |
