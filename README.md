# 개굴책방

책을 읽고 개굴이(AI 독서 친구)와 대화하면, 내가 한 말로 이야기 카드를 만들어 주는 Flutter 앱입니다.

- 기획: [`docs/개굴책방_최종기획서.md`](docs/개굴책방_최종기획서.md)
- 개발 로드맵: [`docs/dev/00_개발_로드맵.md`](docs/dev/00_개발_로드맵.md)

## 준비물

- Flutter 3.32 이상(Dart 3.8 이상). 현재 Flutter 3.44.4로 확인했습니다.
- Android 기기 또는 에뮬레이터. iOS는 Mac(Xcode)이 필요합니다.
- Firebase 프로젝트 `gaegulbook-app`, 앱 ID `kr.westone.gaegulbook`(Android·iOS). 설정 파일 `lib/firebase_options.dart`, `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`는 공개 설정값이라 저장소에 포함합니다.
- Firebase CLI는 westone 계정으로 씁니다(`firebase login:use westone251113@gmail.com`).

## 설정 파일

실행에 필요한 값은 `--dart-define-from-file`로 넣습니다. 실제 값이 들어간 `config/dev.json`은 git에 올리지 않습니다(`config/.gitignore`).

1. 예시 파일을 복사합니다.

   ```sh
   cp config/dev.example.json config/dev.json
   ```

2. `config/dev.json`에 실제 값을 채웁니다.

   | 키 | 필수 | 설명 |
   |---|---|---|
   | `GOOGLE_WEB_CLIENT_ID` | 예 | 구글 로그인 웹 클라이언트 ID(`google-services.json`의 `client_type: 3`). 예시 파일에 실제 값이 있습니다 |
   | `BOOK_REASON_AI_MODEL` | 아니오 | 취향 저격 추천 이유를 쓰는 Gemini 모델. 비우면 Remote Config `ai_model_recommendation`, 그것도 없으면 `lib/core/config/ai_config.dart`의 기본 모델을 씁니다 |
   | `GAEGUL_CHAT_DEMO` | 아니오 | `true`면 이야기 만들기 버튼의 재료 표시를 5개에서 3개 기준으로 바꿉니다. 이야기 만들기 제안 시점은 서버가 정하므로(실제 감상 5개) 07단계부터는 표시만 바뀝니다 |

키를 새로 받거나 바꿀 때는 `config/dev.json`만 고치고, `config/dev.example.json`에는 비밀이 아닌 값과 자리표시자만 둡니다.
카카오 REST API 키는 앱에 넣지 않습니다. 서버(Secret Manager `KAKAO_REST_API_KEY`)에만 있고, 앱은 서버 함수 `kakaoSearch`로 책을 검색합니다.

## 실행과 검사

```sh
flutter pub get
flutter run --dart-define-from-file=config/dev.json
flutter analyze
flutter test
```

## 서버(Cloud Functions)

`functions/`는 TypeScript(Node 22), 서울 리전(`asia-northeast3`)입니다.

```sh
npm --prefix functions install
npm --prefix functions test       # 타입 검사 + Firestore 에뮬레이터 테스트(Java 필요)
```

- 앱의 모든 서버 호출은 `lib/core/server/server_api.dart`를 거칩니다.
- 서버의 모든 callable 함수는 `functions/src/core/guarded_call.ts`의 `guardedCall`로 감쌉니다.
- 서버 전체 멈춤(kill switch) 방법은 `CLAUDE.md`의 "kill switch"에 있습니다.
- 책을 등록하면 서버가 책 정보(dossier)를 `bookDossiers/{isbn}`에 만듭니다. 구조와 다시 만드는 방법은 `CLAUDE.md`의 "책 정보(dossier)"에 있습니다.
- 개굴이 대화는 서버 함수(`startSession`·`chatTurn`·`endSession`)가 처리하고 `users/{uid}/sessions`에 저장합니다. 흐름·위기 대응은 `CLAUDE.md`의 "대화(서버)"·"위기 대응"에 있습니다.
- 개굴이가 지난 기록과 이어 묻는 "연결" 질문은 서버가 본인 기록만 색인·검색해서 만듭니다. 구조와 조정 방법은 `CLAUDE.md`의 "개인 기억(RAG)"에 있습니다.

## Firebase 배포

```sh
firebase deploy --only firestore,remoteconfig --project gaegulbook-app --account westone251113@gmail.com
firebase deploy --only functions --project gaegulbook-app --account westone251113@gmail.com
```

- 규칙 `firestore.rules`, 인덱스 `firestore.indexes.json`, Remote Config 기본값 `remoteconfig.template.json`을 배포합니다.
- Firestore 경로는 `lib/core/data/firestore_paths.dart`에서만 정합니다(사용자 데이터는 `users/{uid}` 아래).

## 폴더 구조

```
lib/
  main.dart        앱 시작, 스플래시, 로그인, 가입 확인
  app/             앱 셸, 하단 탭, 화면 이동
  core/            공용 설정·데이터 모델·디자인·위젯
  features/        기능별 화면과 로직
    auth/ home/ library/ conversation/ story/ archive/
    recommendation/ recipe/ calendar/ profile/
test/              lib/와 같은 구조
config/            실행 설정(dev.example.json)
functions/         Cloud Functions(TypeScript)
assets/images/     이미지 에셋
docs/              기획서, 개발 로드맵, 단계별 보고서
```

폴더별 역할은 [`CLAUDE.md`](CLAUDE.md)에 자세히 적혀 있습니다.

## 브랜치

- `develop`: 작업 브랜치입니다. 03단계부터 모든 단계를 이 브랜치 하나에서 이어서 합니다. main에는 병합하지 않고, 모든 단계가 끝난 뒤 사용자가 push합니다.
- `stage/01-cleanup`, `stage/02-comments`: 01·02단계 기록용 브랜치입니다.
- `main`: 넘겨받은 원본 커밋 그대로입니다.
- `archive/original`: 넘겨받은 원본 보관용입니다. 수정하지 않습니다.

## 주석 검사

코드 주석은 [`docs/dev/주석_규칙.md`](docs/dev/주석_규칙.md)를 따릅니다. 검사 도구는 `tool/`에 있습니다.

```sh
dart run tool/check_comment_only_diff.dart   # git에 올린 변경이 주석·공백만 바꿨는지
dart run tool/check_comment_rules.dart       # 주석 형식과 라벨 블록 누락
```
