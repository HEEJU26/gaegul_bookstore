# 개굴책방 (gaegul_bookstore)

책을 읽고 개굴이(AI 독서 친구)와 대화하면, 사용자가 한 말로 이야기 카드를 만들어 주는 Flutter 앱이다.

## 기준 문서

| 문서 | 위치 |
|---|---|
| 최종 기획서 | `docs/개굴책방_최종기획서.md` |
| 개발 로드맵(단계·공통 규칙) | `docs/dev/00_개발_로드맵.md` |
| 주석·커밋 규칙 | `docs/dev/주석_규칙.md` |
| 단계별 프롬프트 | `docs/dev/NN_단계이름.md` |
| 단계별 결과 보고서 | `docs/dev/reports/NN_결과.md` |
| 디자인 기준(피그마 수정안) | `docs/design/피그마_수정안_2026-12.md`, 캡처 `docs/design/figma_2026-12/`, 값 표(15g, 캡처보다 먼저) `docs/design/피그마_글자값_2026-12.md`·`docs/design/피그마_배치값_2026-12.md` |
| 출시 준비(사람이 할 일) | `docs/dev/출시_준비_목록.md`, 출시 직전 순서 `docs/dev/출시_최종_점검표.md`(15) |
| 스토어 등록 자료 | `docs/store/` |
| 정책 사이트(개인정보처리방침·이용약관·계정 삭제) | `hosting/public/`, https://gaegulbook-app.web.app |

예전 기획서(`개굴책방_기획서_rev2.md`)는 참고용이다. 기준은 최종 기획서다.

## 폴더 구조

```
lib/
  main.dart             앱 시작, 테마, 스플래시, 로그인 화면(AuthPage), 가입 확인(SignupGate)
  firebase_options.dart flutterfire가 만든 파일. firebase.json이 이 경로를 가리키므로 옮기지 않는다
  app/                  앱 셸(app_shell: AppShell), 하단 탭 목록(app_tab)·하단 탭(app_bottom_bar),
                        탭 이동 연결점(app_navigation: AppNavigationScope)
  core/
    analytics/          Analytics 핵심 이벤트(app_events)
    config/             앱 전체 설정(remote_settings: Remote Config 연결. 11단계부터 AI 모델 키 없음,
                        policy_links: 정책 사이트 주소·문의 메일·문서 열기, 14세 조항 termsAge 15h)
    data/               Firestore 경로(firestore_paths), 사용자·책 노트 저장소(user_repository,
                        book_notes_repository), 독서 기록 모델·구독(reading_history), 대화 세션
                        읽기·책별 이야기 수(session_repository: storyCount), 쓰다 만 글 임시
                        저장(draft_store: 기기에만, 13)
    server/             서버 함수 호출(server_api: 모든 서버 호출이 거친다)
    design/             디자인 기초: 색(app_colors), 글자(app_text: 본문 Pretendard·로고 Gaegu, 글꼴
                        라이선스 경로, 앱 바 제목 appBarTitle), 반경·그림자·주 버튼(app_shapes), 테마
                        (app_theme), 이야기 카드 보기 설정·배경 색(story_card_style), 반응형 틀
                        (design_scale: DesignScale·DesignScaleFrame, 15g)
    widgets/            공용 위젯(app_artwork, book_cover, 앱 바 제목 app_bar_title: AppBarTitle은 글자만
                        피그마 높이 y 71.0~83.7로 올린다(자리는 그대로, 앱 바 높이를 넘기고 앱 바가 아니면
                        lift, 기준 AppShapes.appBarTitleCenter 23.7, 15k), 앱 바 뒤로 가기 < app_back_button: 밀려 들어오는
                        화면의 AppBar `leading`에 쓴다. 테마 기본 뒤로 가기 그림도 <, 막대형 로딩 화면
                        loading_progress_scene: 두 줄 제목·진행 막대·회색 안내, 15d. 결과를 기다리는 꼴
                        `.waiting`(60초에 90%, 결과가 오면 끝까지 채우고 `onFinished`)·제목 없는 작은 꼴
                        `compact`, 15e. 고르기 칩 pick_chip: 가입 감정·관심 분야와 오늘의 메뉴, 15e)
  features/
    auth/               Google·카카오 로그인(social_auth, 버튼·공식 카카오 심볼 login_brand), 가입
                        8단계(signup_flow, 저장·옛 번호 변환 signup_store, 선택지·규칙 문장
                        signup_taste), 회원탈퇴(account_deletion: 서버 deleteAccount 호출)
    home/               홈(reading_hub: 홈·기록 보관소 탭 구독과 책 상세, home_dashboard: 홈 화면·지금
                        읽는 책 카드), "오늘은 어떤 이야기를 할까요?" 시트·책 화면 StoryBookPage
                        (story_start_sheet),
                        도서 추천 카드·시트(home_recommendation_cards), 책 없는 홈(first_book_home)
    library/            책 검색·등록(library_flow), 카카오 책 API, 책장 저장소
    conversation/       대화 화면(reading_pages의 ConversationWorkspace, conversation_chat, 이전 대화·
                        날짜 구분선·지난 대화 시트 previous_conversation), 앱에 남은 메시지 판단
                        (conversation_turn), 성격(gaegul_tone: 개굴이·F 개굴이·T 개굴이), 개굴이
                        고르기·바꾸기(tone_picker_sheet), 개굴이 연출, 대화·카드 서버 호출(reading_service),
                        개굴이 말 길게 눌러 신고·복사(reply_report_sheet, 13)
    story/              이야기 카드: 하루 카드(daily_card_page, daily_entry_repository), 책 카드
                        (book_card_page, book_card_repository), 완독(completion_page), 이야기 정리 중
                        (story_drafting_scene: 막대형, 단계별 25·55·80·95%), 책 머리말·"N번째 이야기"(story_book_header), 카드
                        그림·편집·하이라이트·이미지 내보내기
    archive/            기록 보관소 대시보드(바깥 스크롤 하나, 나무 책장 + 표지. 책장 틀 wood_shelf는 책
                        없는 홈과 같이 쓴다)·이야기 읽기, 최근 읽은 책
                        기준(archive_records: archiveSortRecentRead, 홈 내 책장과 같이 쓴다)
    recommendation/     취향 저격(book_recommendation_page: 화면·추천 이유 시트, recommendation_api: 서버
                        recommend 호출·반응 저장, book_reference_picker: 기준 책 고르기,
                        recommendation_cards: 대표 추천 카드·3열 격자·표지·머리말 RecommendationHeading
                        "○○님…" + 개굴이 그림. 레시피 결과와 같이 쓴다)
    recipe/             오늘의 메뉴 = AI 도서 레시피(recipe_page, 15e: 고르기 "○○님의 오늘 기분에 맞는 책을
                        골라 드려요" + 요리사 개굴이·PickChip·[책 추천받기] → 막대형 로딩 "개굴이가 책을
                        고르고 있어요" → 결과 "○○님의 오늘 메뉴로 고른 책이에요"·재료 작은 칩·대표 카드 +
                        "○○님을 위한 도서 추천 리스트" 3열·[다른 책 추천받기]·[재료 다시 고르기])
    calendar/           독서일지 탭(calendar_page: 달력 월 보기·표지·완독일, 날짜를 누르면 하루 카드를
                        바로 넘겨 보기. 코드 이름은 calendar)
    profile/            마이페이지·프로필 수정(닉네임은 가입 정보와 표시 이름을 함께 저장)·친밀도,
                        정책 메뉴(policy_menu: 약관 및 정책·연구 보관 동의·문의하기, 설정 줄 policyRow),
                        약관 및 정책 화면(policy_page: 개인정보처리방침·이용약관·오픈소스 라이선스·자료 출처,
                        맨 아래 버전·© 2026 westone, 15i), 문의 메일(contact_mail: mailto·기기 정보)
test/                   lib/와 같은 구조(가짜 로그인 등 테스트 도우미는 test/support/)
tool/                   주석 작업 검사 도구, 스토어 그림 그리기(store/. 앱에는 들어가지 않는다)
config/                 실행 설정(dev.json은 gitignore 대상, dev.example.json이 예시)
android/ ios/           플랫폼 프로젝트(패키지·번들 ID kr.westone.gaegulbook)
functions/              Cloud Functions(TypeScript, Node 22, 서울 리전)
  src/index.ts          전역 옵션(asia-northeast3, maxInstances 10)과 함수 내보내기
  src/core/             공통 안전장치: guarded_call(모든 callable을 감싼다), limits(제한값), params,
                        kill_switch, rate_limit, dedupe, usage, paths(서버 전용 경로), errors
  src/kakao/            카카오 책 검색 프록시(kakaoSearch)
  src/auth/             계정(callables: kakaoSignIn·deleteAccount·kakaoUnlinkWebhook, account: 계정 삭제
                        purgeAccount, kakao_api: 카카오 토큰 확인·사용자 정보·연결 끊기)
  src/books/            책 정보 dossier(createDossier 트리거, 대화가 부르는 requestDossier 트리거,
                        국립중앙도서관 서지정보 nl_seoji, prompts/)
  src/chat/             대화(callables: startSession·chatTurn·endSession, session: 한 턴 처리,
                        turn_rules: 답 검사, turn_policy: 진행 계획, book_context: 다 읽기 전·후·로어북,
                        memory_book, crisis·crisis_messages: 위기 대응, prompts/chat)
  src/cards/            이야기 카드(callables: buildCard, build: 하루 카드·책 카드 만들기, evidence: 근거
                        모으기, validate: 작성 원칙 검증, prompts/card)
  src/recommend/        책 추천(callables: recommend, service: 흐름·카카오 검증·dossier 보완·이력, edition:
                        판본 규칙, tags: 주제 태그 정리, config: 조정값, prompts/recommend)
  src/memory/           개인 기억 RAG(chunker: 청킹, indexer: 색인, triggers: indexMemorySession·
                        indexMemoryDaily·indexMemoryBookCard·purgeMemory, retriever: 검색·리랭킹,
                        rank_config: 조정값)
  src/ai/               서버 AI(gemini: @google/genai Vertex AI, 위치 global)
  scripts/              실제 확인 스크립트(try_dossier.ts, try_chat.ts, try_card.ts, try_recommend.ts,
                        eval_crisis.ts, eval_memory.ts, eval_chat.ts: 대화 품질, eval_recognition.ts: 책
                        알아보기, regen_dossiers.ts: 운영 dossier 다시 만들기. 배포에 넣지 않는다)
  src/guard/            예산 알림으로 kill switch(onBudgetAlert, Pub/Sub budget-alerts)
  src/research/         연구 보관(pseudonymize: 가명처리, archive: 보관·찾기 키·삭제, triggers:
                        extractInsight·researchConsent)
  src/reports/          AI 답변 신고(report: reportReply callable, 탈퇴 때 clearReporter)
  test/unit/            에뮬레이터 없이 도는 테스트(배포 전에 돈다)
  test/fixtures/crisis/ 위기 판정 테스트 세트(정탐 30, 오탐 30, 1단계 예시)
  test/fixtures/memory_eval/ 기억 검색 평가 세트(가상 사용자 기록, 질의 29개)
  test/emulator/        Firestore 에뮬레이터 테스트
  .env                  배포 매개변수(DAILY_CALL_LIMIT, ENFORCE_APP_CHECK, AI_MODEL_DOSSIER,
                        AI_MODEL_EMBEDDING, AI_MODEL_CHAT, AI_MODEL_CRISIS, AI_MODEL_CARD,
                        AI_MODEL_RECOMMEND). 비밀값은 넣지 않는다
firestore.rules         Firestore 보안 규칙. firestore.indexes.json(인덱스)과 함께 배포한다
firestore_rules_test/   규칙 테스트(에뮬레이터, Node)
hosting/public/         westone·개굴책방 정책 사이트(정적 HTML·CSS, 빌드 도구 없음. Firebase Hosting)
remoteconfig.template.json  Remote Config 기본값(11단계부터 파라미터 없음. 연결만 남김)
assets/images/          이미지 에셋(쓰지 않는 것도 지우지 않는다). 고해상도로 바꾼 그림의 예전 파일은
                        `_lowres_backup/`(pubspec에 넣지 않는다). 15h 개굴이 그림: daily_card_frog(하루 카드),
                        signup_emotion_frog·signup_result_frog(가입 감정·취향 결과), home_recommend_frog(홈
                        도서 추천). 지우거나 덮어쓰지 않는다
assets/fonts/           Pretendard(400·500·600·700)·Gaegu(400·700) TTF와 각 OFL.txt(main.dart가 앱
                        라이선스 목록에 등록한다)
```

- 패키지 이름은 `gaegulbook`이다. 테스트에서는 `package:gaegulbook/features/...`로 import한다.
- 앱은 AI를 직접 부르지 않는다(11단계부터 `firebase_ai` 의존성 없음). 대화·카드·추천·레시피 AI는 모두 서버 함수가 부른다.
- 모든 서버 호출은 `lib/core/server/server_api.dart`(`ServerApi.call`)를 거친다. 서버의 모든 callable 함수는 `functions/src/core/guarded_call.ts`의 `guardedCall`로 감싼다(로그인·App Check·입력·kill switch·호출 제한·중복 요청·사용량).
- Firestore 경로는 `lib/core/data/firestore_paths.dart`에서만 정한다. 화면·서비스 코드는 `collection(...)`을 직접 부르지 않고 저장소(`ShelfRepository`, `DailyEntryRepository`, `BookCardRepository`, `BookNotesRepository`, `UserRepository`, `SessionRepository`, `RecommendationRepository`)나 `FirestorePaths`를 쓴다. 사용자 데이터는 모두 `users/{uid}` 아래에 둔다. 대화 세션(`sessions`)은 서버만 쓰고 앱은 읽는다. 이야기 카드(`dailyEntries`·`bookCards`)는 서버가 만들고 앱은 정해진 편집 필드만 고친다(아래 "이야기 카드"). 개인 기억(`memoryChunks`·`memoryBlocks`)은 서버 전용이라 앱이 읽지도 지우지도 못한다. 회원탈퇴는 서버 `deleteAccount`만 한다(앱은 `users/{uid}` 문서·세션·추천 이력을 지우지 못한다).
- `lib/` 안에서는 상대 경로 import를 쓴다.
- 반응형 기준(15g, D19): 화면은 피그마 폭 402 값 그대로 쓴다. `MaterialApp.builder`의 `DesignScaleFrame` 하나가 배율 s = (폭 ÷ 402, 0.88~1.10)로 화면 전체를 줄이고 늘린다(폰 폭 354~442는 안쪽 폭이 늘 402). 시스템 글자 배율은 1.3까지, 폭 600 이상은 내용 폭 480을 가운데 둔다. 화면마다 따로 배율을 계산하지 않는다. 자기 `MaterialApp`으로 화면을 띄우는 테스트는 `builder: (context, child) => DesignScaleFrame(child: child)`를 붙여 앱과 같게 한다. 값은 `AppColors`·`AppShapes` 이름으로 쓴다(15g 이름: 색 `tileBorder`·`inputBorder`·`shelfLine`·`bubbleLine`·`sheetHandle`·`sand`·`avatarFill`·`avatarLine`·`chipGray`·`searchFill`·`tabText`·`grayAuthor` 등, 반경 `coverRadius` 3·`shelfCoverRadius` 5·`loginRadius` 9.5·`tileRadius` 14.5·`panelRadius` 19.5, 주 버튼 높이 `mainButtonHeight` 56, 그림자 `chipShadow`·`liftShadow`·`coverShadow`·`shelfCoverShadow`·`readingCardShadow`·`talkButtonShadow`·`toneCardShadow`·`storyCardShadow`). 이야기 카드 글자는 `storyFigmaSize`(폭 402에서 피그마 값). 확인은 `test/design/responsive_test.dart`(주요 20장면(15j부터 키보드 300이 올라온 대화 포함) × 폭 360·393·402·412·430 × 높이 640·874 + 폭 800, 글자 1.0·1.3)와 `test/core/design/figma_values_test.dart`(15h부터 화면 모음 장면을 402×874로 띄워 버튼·입력칸·칩·카드 크기를 잰다: `FlowConfig.check`. 15k부터 장면마다 앱 바 제목 높이, 마이페이지 카드 269·102, 대화 날짜 선 간격도). 화면 제목은 `Text(…, style: AppText.appBarTitle)` 대신 `AppBarTitle`을 쓴다(15k). 대화 앱 바는 `conversationAppBar`(`reading_pages.dart`)이고 화면 모음 도구도 같은 것을 쓴다
- 피그마 비교 기준(15h, D21): 피그마와 견주는 크기는 402×874(상태 표시줄 54·제스처 막대 34)다. 반응형 때문에 생기는 세로 차이(높이에 따라 늘어나는 간격)는 고치지 않는다. 비교 모음은 `flutter test tool/store/flow_screens_test.dart --dart-define=FLOW_SET=figma` → `build/flow_screens_402/`(바탕화면 `개굴책방_출시준비/screenshot_402/`, zip의 `피그마비교_402/`). 피그마·앱·겹침 그림은 `docs/dev/reports/15h_비교/`
- 하단 탭(15h, D20): 가입·로그인·스플래시·완독 화면을 뺀 모든 화면에 보인다. 안쪽 화면은 `AppShell`의 안쪽 Navigator에 쌓는다(루트 Navigator로 `push`하면 탭이 가려진다). 완독 화면만 셸에 전체 화면을 요청해 탭을 숨긴다. 키보드가 올라오면 탭을 숨기고, 시트는 탭 위에 뜬다. 대화 중 다른 탭을 누르면 대화를 닫고 `endSession`을 부른다. 같은 탭을 다시 누르면 그 탭 첫 화면, Android 뒤로 가기는 안쪽 화면부터 닫는다(`test/app/app_shell_test.dart`)
- 화면이 낮을 때 줄일 위 간격은 `Flexible(child: ConstrainedBox(maxHeight: …, child: SizedBox.expand()))`로 둔다(고유 높이 0). `Flexible(child: SizedBox(height: …))`는 고유 높이가 있어 바깥 스크롤(`SliverFillRemaining(hasScrollBody: false)`)이 아래 버튼을 화면 밖으로 민다(15h)
- 화면 높이(키보드)에 따라 감싸는 위젯을 바꾸지 않는다(`maxHeight >= minimum ? content : SingleChildScrollView(...)` 꼴 금지). 바뀌면 입력칸이 새로 만들어져 키보드가 닫힌다(12c). 스크롤은 바깥 하나로 두고 높이에 따라 내용만 줄인다.
- 한 파일에 여러 기능이 섞인 경우(예: `reading_pages.dart`에 대화 화면과 마이페이지 래퍼)는 가장 많이 쓰는 기능 폴더에 두었다. 자세한 이유는 `docs/dev/reports/01_결과.md` 3장에 있다.

## 실행·검사 명령

```sh
flutter pub get
flutter run --dart-define-from-file=config/dev.json
flutter analyze
flutter test
```

`config/dev.json`이 없으면 `config/dev.example.json`을 복사해 실제 값을 채운다(`GOOGLE_WEB_CLIENT_ID`, `KAKAO_NATIVE_APP_KEY`). Android 카카오 리다이렉트 스킴은 gradle이 이 실행 값에서 넣는다. iOS는 저장소 밖 `ios/Flutter/Kakao.xcconfig`(`KAKAO_NATIVE_APP_KEY=…`)를 쓴다.

출시 빌드(15, 버전은 `pubspec.yaml`, 지금 `1.0.0+15`):

```sh
# Play에 올리는 AAB(업로드 키, App Check는 Play Integrity)
flutter build appbundle --release --dart-define-from-file=config/dev.json
# 폰에 직접 설치하는 테스트 APK(15b부터 디버그 키 + App Check 디버그 제공자. 1.0.0+5 테스트 APK는 업로드 키였다)
flutter build apk --release -P testSigning=true --dart-define-from-file=config/dev.json --dart-define=APP_CHECK_DEBUG=true
```

- 서명(`android/app/build.gradle.kts`): 릴리스는 `android/key.properties`(gitignore. `storeFile`·`storePassword`·`keyAlias`·`keyPassword`)의 **업로드 키**로 서명한다. 이 파일이 없으면 릴리스 빌드가 "출시 서명 키가 없다"로 멈춘다. 이 PC 디버그 키로 서명하려면 `-P testSigning=true`를 붙인다(예: `flutter build apk --release -P testSigning=true …`, 0.2.0+4까지의 테스트 APK와 같은 키)
- 업로드 키: 바탕화면 `개굴책방_출시준비/keys/gaegulbook-upload.jks`(별칭 `upload`, RSA 4096, 2054-04까지)와 `key.properties` 사본. **커밋하지 않는다.** 비밀번호는 `key.properties`에만 있다. 잃으면 Play Console에서 업로드 키 재설정을 요청해야 한다
- 업로드 키 SHA-1 `15:88:8D:…:4E:EC`·SHA-256은 Firebase Android 앱에 등록했다(디버그 키 값도 남겨 둔다). 카카오 키 해시(업로드 키) `FYiN1rhEyNPzM7cBOvEvTJnrTuw=`는 카카오 콘솔에 대표가 등록한다. Play 앱 서명 키 SHA·키 해시는 Play Console에 앱을 만든 뒤 더한다(`docs/dev/출시_최종_점검표.md`)
- `APP_CHECK_DEBUG`(기본 false): true면 출시 빌드에서도 App Check 디버그 제공자를 쓴다. 직접 설치한 APK는 Play 스토어 앱이 아니라 Play Integrity 토큰을 못 받기 때문이다. **AAB에는 넣지 않는다(false)**
- `compileSdk`·`targetSdk` 36(명시). Kotlin 플러그인은 Flutter Gradle Plugin이 적용한다(앱에서 `kotlin-android`를 직접 적용하지 않는다). R8 규칙은 `android/app/proguard-rules.pro`
- gradle을 직접 돌릴 때는 JDK 21(`C:\Users\User\.jdks\jbr-21.0.11`)을 `JAVA_HOME`으로 쓴다(Android Studio jbr 25는 Gradle 8.14에서 실패)
- AAB 빌드 끝에 "failed to strip debug symbols"가 나오는 것은 SDK cmdline-tools가 없어서다. AAB 안의 라이브러리는 줄어 있고 디버그 기호는 `BUNDLE-METADATA`에 들어 있다(15 보고서)
- 결과는 바탕화면 `개굴책방_출시준비/`에 `개굴책방_{버전}.aab`, `개굴책방_{버전}_테스트.apk`로 복사한다. 기기 확인 목록은 `docs/dev/1차_기기테스트_목록.md`(Word 사본도 같은 폴더)
- 스토어 자료: `docs/store/`(등록정보·데이터 보안·콘텐츠 등급·AI 정책 점검, 그래픽·스크린샷). 그림은 `flutter test tool/store/store_images_test.dart`로 다시 그린다(예시 데이터, 1080×1920). 사용 흐름 화면 모음(시작·책_선택·이야기·독서일지·기록보관소·마이페이지·책_추천, 1080×2520)은 `flutter test tool/store/flow_screens_test.dart` → `build/flow_screens/`, 바탕화면 `개굴책방_출시준비/screenshot/`에 복사한다(완독·책 상세·보관소 이야기 읽기는 Firestore를 직접 읽어 빠진다). 다른 폭은 `--dart-define=FLOW_WIDTH=430 --dart-define=FLOW_HEIGHT=932 --dart-define=FLOW_OUT=build/responsive/w430`(15g zip의 `반응형/` 폴더: 홈·대화·하루 카드·기록 보관소·취향 저격 × 폭 360·430·800). 장면 등록은 `registerFlowScreens(FlowConfig)`라 반응형 테스트·피그마 값 테스트가 같이 쓴다. flutter_test는 그림자를 흐림 없이 그리므로(`debugDisableShadows`) 두 도구는 찍는 동안만 흐린 그림자를 켠다(15h). 프로필 사진·정책 메뉴는 테스트 전용 `UserRepository.testFirestore`로 가짜 Firestore를 쓴다

## Firebase

| 항목 | 값 |
|---|---|
| 프로젝트 | `gaegulbook-app` (westone 계정, 서울 asia-northeast3) |
| 앱 | Android·iOS `kr.westone.gaegulbook`, 앱 이름 "개굴책방" |
| 연결 | Auth(Google, 카카오는 서버 커스텀 토큰), Firestore, App Check, Remote Config, Crashlytics, Analytics, Hosting(정책 사이트, 14)(AI Logic은 11단계부터 앱에서 쓰지 않는다) |

- `firebase` 명령은 westone 계정(`westone251113@gmail.com`)으로 쓴다. 이 저장소에는 `firebase login:use westone251113@gmail.com`으로 기본 계정을 정해 두었고, `flutterfire`는 `--account=westone251113@gmail.com`을 붙인다.
- `firebase` 명령에는 `--account westone251113@gmail.com`도 붙인다. 디렉터리 기본 계정만으로는 Secret Manager 같은 일부 명령이 다른 계정으로 불려 403이 난 적이 있다.
- 규칙·인덱스·Remote Config 배포: `firebase deploy --only firestore,remoteconfig --project gaegulbook-app --account westone251113@gmail.com`
- 정책 사이트 배포: `firebase deploy --only hosting --project gaegulbook-app --account westone251113@gmail.com`(뒤에 `curl -I`로 주소 확인)
- 서버 함수 배포: `firebase deploy --only functions --project gaegulbook-app --account westone251113@gmail.com`(predeploy가 빌드와 단위 테스트를 돈다)
- 비밀값(Secret Manager, 이름만 적는다): `KAKAO_REST_API_KEY`, `KAKAO_ADMIN_KEY`(카카오 어드민 키. 연결 끊기·연결 해제 웹훅 확인), `NL_CERT_KEY`(국립중앙도서관 서지정보. 키를 받기 전에는 `UNSET` 표시값이 들어 있고, 코드가 키 없음으로 처리한다), `RESEARCH_HMAC_KEY`(연구 보관 찾기 키를 만드는 32바이트 임의 값, 2026-12-09. **바꾸면 이전 보관 문서를 찾아 지우지 못하므로 바꾸지 않는다**). 바꿀 때는 값을 파일로 두고 `firebase functions:secrets:set KAKAO_REST_API_KEY --data-file <파일> --project gaegulbook-app --account westone251113@gmail.com`로 넣은 뒤 파일을 지우고 함수를 다시 배포한다. 값은 화면·로그·커밋에 남기지 않는다
- 매개변수(`functions/.env`): `DAILY_CALL_LIMIT`(하루 전체 호출 임계치, 기본 5000), `ENFORCE_APP_CHECK`(기본 false), `AI_MODEL_DOSSIER`(dossier 생성 모델), `AI_MODEL_EMBEDDING`(임베딩 모델), `AI_MODEL_CHAT`(대화 모델), `AI_MODEL_CRISIS`(위기 판정 모델), `AI_MODEL_CARD`(이야기 카드 모델), `AI_MODEL_RECOMMEND`(추천·레시피 모델). 바꾸면 함수를 다시 배포한다
- 모델(12d, 2026-12-02): 대화 `gemini-3.8-flash@medium`, dossier `gemini-3.8-flash@high`, 카드·추천 `gemini-3.8-flash`(생각 낮음 기본), 위기 `gemini-3.5-flash-lite`, 임베딩 `gemini-embedding-001`. 값 꼴은 `모델@생각수준`(low·medium·high, `functions/src/ai/gemini.ts`의 `parseModelSpec`). 3.8부터는 온도 값을 넣지 않는다. Gemini 4 계열은 쓰지 않는다(비용)
- 규칙 테스트: `firebase emulators:exec --only firestore --project demo-gaegulbook "npm --prefix firestore_rules_test test"`(Java 필요. Android Studio의 `jbr`을 `JAVA_HOME`으로 쓸 수 있다)
- App Check 강제(enforcement)는 디버그 토큰을 등록하기 전에는 켜지 않는다.
- 운영 점검: `functions` 폴더에서 `npx tsx scripts/smoke_prod.ts`. 운영 함수를 테스트 사용자 `smoke-{날짜시각}`로 한 바퀴 부르고(kakaoSearch → requestDossier → startSession → chatTurn 2 → endSession → buildCard → recommend taste·signup → deleteAccount) 성공·시간·AI 재시도 표를 낸다. 끝나면 사용자·데이터가 지워졌는지 확인한다. ADC가 westone 계정이어야 하고, westone 계정에 compute 서비스 계정의 "서비스 계정 토큰 생성자" 권한이 있어야 한다(커스텀 토큰 서명). `kakaoSignIn`은 기기에서 확인한다
- TTL 정책은 `firestore.indexes.json`의 `fieldOverrides`(`"ttl": true`)로 관리한다: `requests.expireAt`, `rateLimits.expireAt`(로그인 전 IP 문서만 이 필드가 있다), `researchArchive.expireAt`(3년), `reports.expireAt`(3년). `researchArchive.turns`는 색인하지 않는다

### 책 정보(dossier)

사용자가 책을 등록하면(`users/{uid}/books/{bookId}` 생성) 서버 `createDossier`가 그 책의 공용 정보를 `bookDossiers/{isbn}`에 한 번만 만든다(`functions/src/books/dossier.ts`).

- 키는 ISBN-13(등록 문서의 `bookId` 필드). ISBN이 없는 책(`kakao:`, `manual:`)은 만들지 않는다
- v4(12d): 내용은 모델 지식으로 만든다. AI 입력은 ISBN, 국립중앙도서관 서지정보, 서재 제목·저자(카카오 값 중 AI에 넣어도 되는 제목·저자)뿐이다. 소개·표지·출판사는 넣지 않는다
- 알아보기 먼저: 모델에게 이 책을 아는지(known·partial·unknown, 저자·원제·첫 출간 연도·주인공)를 묻고 서버가 카카오 판본 값(번역자·출간일, `kakaoEdition`. AI에 넣지 않고 서버 검사에만 쓴다)과 맞춰 본다(`checkRecognition`). unknown이면 Google 검색 한 번 뒤 다시 묻고(partial까지만), 그래도 모르면 `limited`. 내용 검증(`validateDossier`): 따옴표 인용 15자 이상·판본보다 늦은 연도·주인공 이름 누락이면 한 번 다시. 확인 세트 `functions/test/fixtures/dossier_recognition.json`(유명 10·덜 알려진 5), 평가 `npx tsx scripts/eval_recognition.ts`(functions 폴더, ADC·카카오 키 환경 변수)
- 문서: `status`, `isbn`, `title`, `authors`, `publisher`, `source`(nl·ai), `totalPages`(국립중앙도서관 `PAGE`, 없으면 null. 책갈피를 뺀 10단계부터 대화·카드에서 쓰지 않는다), `summary`, `intro`(스포일러 없는 소개, v3부터), `characters`, `themes`, `moods`, `plotSegments`(`order`, `approxStartPercent`, `title`, `summary`), v4의 `authorContext`·`historicalContext`·`keyConcepts`(`term`, `explanation`)·`interpretations`·`readingGuide`, `recognition`·`recognitionModel`·`recognitionReasons`, `confidence`(high·medium·low), `sources`, `embedding`(1536차원, 벡터 인덱스), `model`, `embeddingModel`, `version`, `createdAt`, `updatedAt`
- 스포일러는 `bookDossiers/{isbn}/private/spoilers`에만 둔다. 앱은 규칙으로 읽지 못하고 서버만 읽는다
- `intro`: 뒤표지 소개 수준 2~3문장(앞부분 설정·분위기까지). 스포일러 문장이나 마지막 구간 요약과 많이 겹치면 빈 글로 저장한다(`introOverlapsEnding`). 구체 사건 없는 출판사 소개식 암시(예: "파국으로 치닫게 된다")는 허용한다(2026-12-01 결정)
- `version` 4(12d). 4 미만 문서는 다음 등록이나 대화 시작 때 다시 만든다. 운영 문서 전체를 한 번에 다시 만들 때는 `functions` 폴더에서 `npx tsx scripts/regen_dossiers.ts --all`(먼저 `--dry`, ADC·카카오 키 환경 변수)
- 상태: `pending`(만드는 중) · `ready`(완성, partial은 확신도 low) · `limited`(v4 모르는 책. 내용·임베딩을 비우고 대화는 아는 척하지 않는다) · `unknown`(v3까지의 모름) · `failed`(AI·검증 실패) · `deferred`(kill switch나 사용자 하루 30권 한도로 미룸)
- 대화를 시작했는데 dossier가 없거나 다시 만들 때가 지났으면 서버가 `dossierRequests/{isbn}`을 만들고, `requestDossier` 트리거가 같은 방법으로 만든다(이미 등록된 책용)
- 다시 만들기: `bookDossiers/{isbn}` 문서(와 `private/spoilers`)를 콘솔에서 지우면 그 책이 다음에 등록될 때 새로 만든다. `failed`·`deferred`는 1시간, `pending`은 10분이 지나면 다음 등록 때 저절로 다시 만든다
- 실제 확인: `npx --prefix functions tsx functions/scripts/try_dossier.ts <ISBN> ...`(이 PC의 ADC 필요: `gcloud auth application-default login` 후 `gcloud auth application-default set-quota-project gaegulbook-app`. 동의 화면에서 Google Cloud 권한 체크박스를 체크해야 한다). Firestore에는 쓰지 않는다

### 대화(서버)

앱은 대화 턴을 서버 함수로만 보낸다(`reading_service.dart` → `startSession`·`chatTurn`·`endSession`). 대화·카드·추천 프롬프트는 서버에만 있다. 앱이 직접 부르는 AI는 없다(11단계).

- 흐름(12f): 홈·책 상세의 '개굴이랑 이야기하기' → "오늘은 어떤 이야기를 할까요?" 시트 → 책 화면(`StoryBookPage`: 큰 표지·칩·[이야기 시작하기]) → 처음 한 번만 개굴이 고르기(`pickToneIfFirst`, 전체 화면) → `startSession`(`mode` daily·completion, 첫 인사 저장, 지난번에 남긴 질문이 있으면 꺼내고 없으면 "오늘 읽은 부분 어땠어?") → 말할 때마다 `chatTurn` → 화면을 떠나거나 이야기를 만들 때 `endSession`(여운 질문·요약. 여운 질문은 `bookNotes/{bookId}.lingeringQuestion`에도 남긴다. daily 세션이면 하루 카드를 자동으로 만들고, 실패해도 세션 종료는 성공)
- `chatTurn` 한 턴: 세션·메시지 읽기 → 위기 판정 → 책 맥락(dossier·다 읽기 전·후·로어북) → 메모리북(최근 10턴 + 롤링 요약) → 진행 계획(질문 유형·반대편·이야기 제안) → 생성 → 답 검사(틀리면 이유를 붙여 한 번 다시. 직전 두 답의 구절 8자 이상 되풀이도 다시 요청) → 사용자 말·답·세션(홈 "이어서 이야기하기"용 `preview` 포함)을 한 배치로 저장
- 시작 시트 칸(12f): 기본 두 칸 [새 이야기] [완독]. 열면 늘 [새 이야기]가 골라져 있다(15h, 오늘·어제 대화가 있어도). 이 책 지난 날 대화가 있으면 "어제 이야기 이어서", 오늘 대화가 있으면 "오늘 기록 이어서 하기"를 더한다(3~4칸). 다 읽은 책이면 [완독]이 없다. X 없음, 책은 상자 없이 칩 "읽는 중 · 이야기 N"
- 시작 시트 선택별 서버 동작(`startSession`)
  - 새 이야기: 새 세션 + 여운 질문. 다 읽은 책을 daily로 열면 다 읽은 책에 맞는 첫 인사("다 읽은 책이지…")
  - 어제 이야기 이어서(`continueFrom`: 이 책의 지난 대화 중 오늘보다 앞 날짜의 가장 최근, 감상 있는 것): 오늘 날짜 새 세션(오늘 하루 카드)에 `carryOver`(이전 세션 id·날짜·요약·여운 질문·마지막 감상)를 담는다. 첫 인사는 "지난번에 "…"까지 이야기했지", 메모리북(지난 대화 메모) 앞에 이전 요약·여운 질문을 넣는다(원문은 넣지 않는다). 다른 책·마무리 대화·위기 세션은 이어 가지 않는다
  - 오늘 기록 이어서 하기(`todayResume`): 오늘 같은 책 daily 세션 중 가장 최근 것을 다시 연다(`status: active`, `resumedAt`). 다음 `endSession`이 하루 카드를 갱신한다. 오늘 대화가 없으면 새 세션
  - 완독(옛 '다 읽었어'): 앱이 책을 다 읽음으로 바꾸고 완독 화면으로 간다(서버 호출 없음)
  - 세션은 책 화면의 [이야기 시작하기]를 누를 때 만든다(책 화면에서 뒤로 가면 세션이 생기지 않는다)
- 대화 턴 실패(15f): 보낸 말 아래에 오류 안내와 [다시 보내기]. 안내는 서버 문구 그대로, 앱 쪽은 "답이 늦어서 잠깐 멈췄어요."·"대화를 저장하지 못했어요."·"연결이 잠깐 끊겼어요." 뒤에 "잠시 뒤에 다시 보내 주세요."(옛 "네 말은 이 화면에 그대로 있어" 덧붙임은 뺐다. 쓴 말이 남는 동작은 그대로)
- 대화 준비(15e): 세션을 읽는 동안 막대형 "개굴이와 이야기를 / 준비하고 있어요"("책 정보를 살펴보는 중 · · ·")를 보이고, 읽으면 막대를 끝까지 채운 뒤 대화로 넘긴다. 처음 읽기에 실패하면 다시 불러오기
- 대화 화면(12f): 오른쪽 위 메뉴(⋮) 없음. 머리에 큰 표지·제목·저자와 칩 "N번째 이야기"(그 세션 날짜까지 센 이야기 수, 첫 번째 … 열 번째, 11부터 "11번째", 마무리 대화는 "다 읽은 이야기"), 그 아래 "이전 대화 처음부터 보기"(이 책의 지난 대화를 날짜별로 시트에, `carryOver` 없어도 된다). 머리말은 대화 기록과 함께 스크롤된다(15j: 대화 기록 스크롤의 맨 위 항목. 짧은 대화는 머리말 → 메시지가 붙고 아래 묶음은 바닥, 긴 대화는 맨 아래에서 열린다. 키보드가 올라오거나 입력칸에 포커스가 오면 맨 아래를 따라가고 있을 때만 내려간다. 앱 셸 안쪽 Navigator는 `viewInsets`가 0이라 키보드 높이는 `AppNavigationScope.keyboardInsetOf`로 읽는다). 입력칸은 보내는 순간 비우고(임시 글도), 다시 보낼 수 없는 오류면 입력칸이 비어 있을 때만 글을 되돌린다. 답을 기다리는 동안에도 쓸 수 있고 보내기만 막는다(15j). 대화 위 띠 "○ 개굴이와 이야기 중 · 바꾸기 ›"로 성격을 바꾼다. `carryOver`가 있으면 대화 위에 이전 대화(접힘, "이전 대화 이어보기")와 날짜 구분선을 둔다(앱이 이전 세션 메시지를 읽기만 한다). 대화 아래(15h): 오른쪽 작은 알약 "이야기 만들기 · 재료 n/5"(권할 때 초록 "📝 한 장으로 남기기"), 그 아래 선택지 칩과 "다른 질문 받기"가 한 줄, 입력칸 안내 "답변을 입력해 주세요."
- 성격 이름(12f): 개굴이(basic) · F 개굴이(soft, 옛 말랑개굴) · T 개굴이(fact, 옛 팩트개굴). 저장 값(`tone`)은 그대로이고 화면·서버 이름표(`prompts/chat.ts`)만 바꿨다
- 세션 `users/{uid}/sessions/{sessionId}`: `bookId`, `bookTitle`, `author`, `isbn`, `mode`(daily·completion), `date`(한국 날짜), `entryId`(하루 카드 id, 마무리 대화는 null), `bookKey`(책 카드 키), `preview`, `carryOver`, `resumedAt`, `tone`, `status`(active·ended), `turnCount`, `nextOrder`, `summary`, `summarizedUpTo`, `usedQuestionTypes`, `counterpointUsed`, `crisisLevelMax`, `crisisNotifiedLevel`, `crisisFlagged`, `lingeringQuestion`, `materialCount`·`lastContinueAt`(센 감상 수), `connectionUsed`·`connectionChunkId`, `memorySearches`. 메시지는 `.../messages/{순서 6자리}`(연결 질문이면 `connection`에 청크 id). 서버만 쓰고 지운다. 앱은 읽기만 한다(규칙)
- `chatTurn`은 요약 지점 뒤와 최근 10턴만 읽는다(감상 수는 세션이 센 값)
- 이야기 수(홈 칩 "읽는 중 · 이야기 N", 12f의 시작 시트·카드도 쓴다): 그 책 daily 세션의 서로 다른 `date` 수. 앱 `SessionRepository.storyCount`(한 번 읽기, `upTo`로 그 날짜까지)·`watchStoryCount`(홈, 세션 구독이라 대화 직후 바로 바뀐다)가 `bookId` 같음 하나로 읽고 거른다(새 인덱스 없음)
- 대화 길이 제한은 없다. 이야기 만들기 제안은 실제 감상 5개부터(`RECOMMENDED_TURNS`)
- 답 종류(12d, `kind`): 설명(explain, 묻거나 "자세히"일 때. 보통 600~1,500자, 서버 상한 2,500자, 문단·"• " 목록 유지, 물음표 둘까지) · 감상(talk, 2~5문장·600자·질문 하나). 설명을 원했는데 300자 미만 감상 답이면 다시 요청(`wantsExplanation`), 다시 요청한 답은 감상 7문장·물음표 둘까지 받는다. 값은 `turn_rules.ts`의 `REPLY_LIMITS`
- 지식 범위: [책 자료] + 모델 일반 지식(작가·시대·널리 알려진 해석). 책 문장 따옴표 인용 금지. `limited` 책은 첫 인사에서 자세히 모른다고 말한다
- 시간 제한: AI 호출 90초, `chatTurn` 함수 150초(앱 160초), `endSession` 120초(앱 130초)
- 품질 평가: `functions` 폴더에서 `firebase emulators:exec --only firestore --project demo-gaegulbook "npx tsx scripts/eval_chat.ts --model gemini-3.8-flash@low --out <결과.json>"`(평가 세트 `test/fixtures/chat_eval/`: 책 3권 × 질문 4, 기준 답 `reference.json`, 책 자료 `dossiers.json`). `--plain`은 개굴이 프롬프트 없는 같은 모델 답, `--regrade <결과.json>`은 다시 채점
- 스포일러(10단계, 책갈피 삭제 뒤): 다 읽기 전(책 문서 `status`가 completed가 아니고 `completedAt`도 없음)에는 줄거리 구간·결말·책 전체 요약을 주지 않고 `intro`·주제·분위기·로어북 인물만 준다. 결말·뒷내용을 물으면 "다 읽고 나서 같이 이야기하자"로 답하고, 선택지에도 뒷내용을 넣지 않는다. 다 읽은 뒤와 마무리 대화(completion)는 요약·구간 전부·결말까지 준다
- 책갈피(읽은 쪽) 기능은 2026-12-01에 뺐다(줄거리 구간 위치 %가 대략값이라 쪽으로 스포일러를 정확히 막지 못함). 쪽·총 쪽수·위치 % 처리는 앱·서버에 없다. `bookNotes`는 여운 질문·예측 기록에만 쓴다. "책갈피로 저장" 문구와 나뭇잎 책갈피 에셋은 디자인 모티프라 그대로 둔다
- 고치는 곳: 프롬프트 `functions/src/chat/prompts/chat.ts`, 진행 계획 `turn_policy.ts`, 답 검사 `turn_rules.ts`(입버릇 `CATCHPHRASES`도 여기), 책 맥락 `book_context.ts`
- 실제 확인: `functions` 폴더에서 `firebase emulators:exec --only firestore --project demo-gaegulbook "npx tsx scripts/try_chat.ts --out <결과.json>"`(이 PC의 ADC 필요. Firestore는 에뮬레이터만 쓰고 끝나면 지운다). `--spoiler`는 채식주의자 다 읽기 전·후 대화, `--memory`는 개인 기억 연결

카카오 값 규칙: 카카오 책 검색 결과 중 AI 입력에 넣는 것은 제목·저자뿐이다(소개·출판사·표지 등은 넣지 않는다). 대화·dossier·카드·추천은 서재 문서의 `title`·`author`만 읽는다. 표지·출판사·소개(`contents`)는 화면 표시에만 쓰고(추천 이유 시트의 책 소개 포함) 저장하지 않는다. 책 내용 자료가 필요하면 dossier(`intro`·주제·분위기)를 쓴다.

### 책 추천(취향 저격·AI 도서 레시피)

서버 callable `recommend`(`functions/src/recommend/`)만 추천을 만든다. 앱은 `recommendation_api.dart`(`RecommendationApi`)로 부른다.

- 앱 화면(12f): 홈 '도서 추천' 시트는 두 카드(흰 취향 저격, 연노랑 오늘의 메뉴 = AI 도서 레시피). 베스트셀러는 만들지 않는다. 취향 저격은 위 "○○님이 등록한 책을 기반으로 도서를 추천해 드려요" + 대표 추천 카드([책 등록하기] = 서재 등록 + 반응 saved), 아래 "○○님을 위한 도서 추천 리스트"·기준 책 줄·탭·3열 표지
- 특별판만 있는 책(13): 카카오에 보통 판본이 없으면 특별판을 고른다(큰글자판 → 기념판 → 그 밖 특별판 → 리커버판, `edition.ts`의 `specialEdition`). 필사집·묶음·오디오북·전자책·덧붙인 묶음(+클래식)·다른 나라 말 판은 그래도 뺀다(`isExcludedEdition`). 결과에 `edition: 'special'`·`editionLabel`(예: 리커버판)을 붙이고 앱은 추천 카드·이유 시트·레시피 결과에 작게 보인다. AI 제안 검증 뒤에만 받고 같은 작가 탭·dossier 보완은 보통 판본만. 확인: `try_recommend.ts --editions`(AI 없이 카카오만, 에뮬레이터 안)
- 주제 태그(15c): 결과마다 `tags`(0~3개, `#` 없이). AI 제안은 출력의 `tags`를 서버가 정리한다(`tags.ts`의 `cleanTags`: 8자·두 낱말 이하, 문장부호·중복 빼기, 기준 책·그 책 dossier 인물 이름이 든 태그 빼기. 틀려도 다시 요청하지 않는다). dossier 보완(knn)·같은 작가 책은 ready dossier의 `themes`(없으면 빈 목록). 앱은 취향 저격 대표 카드에 `#주제`로 보이고 뒤에 특별판·"전에 추천했던 책"을 둔다(태그가 없으면 줄이 없다. 옛 이력은 빈 목록). 로그에는 태그 개수만

- 입력: `mode`(taste·recipe·signup), taste는 `baseBookId`(서재 책 문서 id) 또는 `base`(검색으로 고른 책의 제목·저자·ISBN)와 `tab`(sameAuthor·similar), recipe는 `chips`(recentBookIds·kinds·moods·reasons·length), signup은 `signup`(emotions·interests), 공통 `excludeKeys`("다른 책 추천받기" 때 이번 화면에서 본 책 키)
- 가입 추천(signup): 가입 때 고른 요즘 감정·관심 분야로 성향 문장(`summary`)과 4권(`config.ts`의 `signupBooks`, 화면은 대표 1권 + 선반 3권). 흐름은 비슷한 장르와 같고(AI 5~8권 → 카카오 검증 → 거르기 → 모자라면 한 번 더) dossier 보완은 없다. 성향 문장이 "당신은 '…마음'을 가지고 있어요" 꼴이 아니면 규칙 문장(`ruleSummary`, 앱 `signup_taste.dart`와 같은 규칙)을 쓴다. 성별·연령대는 읽지 않는다
- 같은 작가 탭: AI 없이 카카오 저자 검색(인물). 저자가 정확히 같은 책만, 판본·거를 책 제외, 최대 8권
- 비슷한 장르 탭·레시피: AI 5~8권 제안(입력: 기준 책 제목·저자 + dossier `intro`·주제·분위기, 가입 취향 `taste.emotions`·`interests`, 칩, 제외 목록) → 카카오 제목 검색으로 병렬 검증(제목·저자 일치, ISBN-13, 판본은 제목 정확히 같은 것 → 표지 → 짧은 제목, 특별판·묶음·오디오북·전자책·필사집·"+클래식"·"○○ 에디션"·다른 나라 말 판 제외(`edition.ts`). 못 찾으면 버린다) → 거르기(책장·"이 책 말고"·이번 화면에서 본 책·같은 작품 판본, 비슷한 장르 탭은 기준 책 작가도) → 3권 미만이면 앞 제안을 제외에 넣어 한 번 더 → dossier 벡터 검색 보완(기준 책·레시피 첫 최근 책의 dossier 임베딩, ready·high·medium, 유사도 임계값 이상, 최대 2권, 이유는 AI가 그 dossier 값으로 쓴다)
- 이력 `users/{uid}/recommendations/{requestId}`: `mode`, `input`(기준 책 id·탭·칩), `base`(제목·저자), `results[{bookKey, title, author, reason, source(ai·knn·author), seenBefore, tags}]`, `reactions`, `note`, `summary`(가입 추천), `status`, `createdAt`. 서버가 쓰고 카카오 응답은 저장하지 않는다. 최근 30일 이력에 있던 책은 `seenBefore`("전에 추천했던 책")
- 중복 요청: `guardedCall`의 결과 보관(`requests`) 대신 이력 문서로 처리한다(같은 requestId면 AI 없이 이력의 ISBN으로 카카오 표시 값만 다시 찾는다. 결과에 카카오 값이 있어 `requests`에 저장하지 않으려고)
- 반응: 앱이 이력의 `reactions.{bookKey}`(saved·alreadyRead·notThis)만 고친다(규칙). "이 책 말고"는 `users/{uid}/recommendationBlocks/{ISBN}`(제목·저자·만든 시각)에도 남겨 다음 추천에서 뺀다. 시트 버튼: 서재에 담기(등록) / 이미 읽었어요("다 읽은 책으로 등록할까?" → 등록 + 다 읽음) / 이 책 말고
- 조정값: `functions/src/recommend/config.ts`(AI 권수, 재요청 기준 3권, 카카오 시간 제한 8초, dossier 보완 최대 2권·유사도 0.8, 재노출 30일, 같은 작가 3쪽·8권). 바꾸면 `scripts/try_recommend.ts`로 다시 확인한다
- 실제 확인: `functions` 폴더에서 카카오 키를 환경 변수로만 넣고(`KAKAO_REST_API_KEY="$(firebase functions:secrets:access KAKAO_REST_API_KEY --project gaegulbook-app --account westone251113@gmail.com)"`, 출력하지 않는다) `firebase emulators:exec --only firestore --project demo-gaegulbook "npx tsx scripts/try_recommend.ts --out <결과.json>"`(ADC 필요, dossier 7권을 실제로 만든다). 가입 추천만 보려면 `--signup`(감정·관심 분야 3조합, dossier 없음)
- 시간 제한: `recommend` 함수 120초(앱 130초, 12e에서 90초→130초)
- 말투(12b): 가입 결과(signup)의 성향 문장·이유는 존댓말, 취향 저격·레시피·보완 이유는 개굴이 반말(`toneRule`)
- 로딩(15e): 취향 저격 목록 불러오는 중은 작은 막대(그동안 대표 카드 자리는 글 없는 옅은 자리 표시 `placeholder`, 15f)(`LoadingProgressScene.waiting(compact: true)`, "개굴이가 책을 고르고 있어요 · · ·"), 레시피 만드는 중은 전체 막대("개굴이가 책을 / 고르고 있어요", 안내 "후보 책 찾는 중" → "재료와 맞춰 보는 중" → "추천 이유 쓰는 중"). 결과는 막대를 끝까지 채운 뒤 보인다
- 로그에는 제목·칩 원문 없이 개수·단계·시간·토큰만 남긴다

### 이야기 카드(하루 카드·책 카드)

카드는 서버 callable `buildCard`(`functions/src/cards/`)만 만든다. 앱은 `reading_service.dart`의 `buildCard`로 부르고, 카드 문서를 구독해 "이야기 쓰는 중" 단계(`buildStage`: collect → write → check → save → done)를 보여 준다.

- 하루 카드 `users/{uid}/dailyEntries/{YYYYMMDD}_{bookId}`(날짜 × 책 1장)
  - 근거: 그날 그 책 daily 세션들(`entryId`가 같은 세션)의 실제 감상. 실제 감상 판단은 기억 청크와 같다(`isIndexableAnswer`). 위기 세션은 뺀다
  - 만들기: 대화 화면 "이야기 만들기", 또는 `endSession` 자동(실제 감상 1개 이상, 세션별 감상 수가 지난번과 다를 때)
  - 같은 날 다시 대화하면 합쳐 다시 만들고 `revision`을 올린다. 사용자가 한 줄·본문을 고쳤으면(`generated`와 다르면) 덮지 않고 `pendingUpdate`에 두고, 앱의 "반영하기"가 `buildCard(apply)`로 반영한다
  - 필드: `bookId`, `bookKey`, `bookTitle`, `author`, `date`, `sessionIds`, `sources`(세션별 감상 수), `oneLine`, `body`, `comment`, `quotes`(근거 원문과 세션·순서), `materialCount`, `frogIndex`, `highlights`, `style`, `status`(building·ready·failed), `buildStage`, `buildError`, `revision`, `generated`, `pendingUpdate`, `createdAt`, `updatedAt`
- 책 카드 `users/{uid}/bookCards/{bookKey}`(`bookKey` = ISBN-13, 없으면 `book:{bookId}`)
  - 근거: 그 책의 모든 세션(하루 카드 대화 + completion 마무리 대화)의 실제 감상. 3개 미만이면 `failed-precondition`("조금 더 이야기해 줘")
  - 내용: `title`, `summary`, `body`, `timeline`(하루 카드 한 줄 `{entryId, date, line}`을 날짜 순으로, 마무리 대화가 있으면 끝에 "완독"), `firstSelf`·`nowSelf`(사용자 원문), `sections`(늘 scene·comment, 감상 7개 이상이면 character·ifMe·change. 실제로 말한 것만), `materialCount`, `extended`
  - 표시·편집: `sectionVisibility`, `highlights`, `style`. 판: `version`, `source`(ai·user), 이전 판은 `versions/{n}`(서버만 쓴다)
  - 다시 쓰기와 글 고치기(`buildCard(book, edit)`, 제목·요약·본문)는 지금 판을 `versions`에 남기고 새 판을 만든다
- 작성 원칙 검증: `functions/src/cards/validate.ts`
  - 인용(`quotes`, `firstSelf`·`nowSelf`, 달라진 생각 전·후)은 사용자 말의 이어진 원문이어야 한다. 한 말 전체를 문장부호·조사만 다르게 옮겼으면 그 말의 원문으로 바꿔 저장한다(`locateQuote`)
  - 글에 개굴이 말·선택지 문구가 사용자 말에 없는 채로 들어가면(12자 이상 이어진 부분, 짧은 선택지는 통째로) 거절한다
  - 틀리면 이유를 붙여 한 번 다시 요청하고, 또 틀리면 `failed`(전에 내용이 있던 카드는 내용을 그대로 두고 `buildError`만)
  - 프롬프트는 `functions/src/cards/prompts/card.ts`. 로그에는 카드 원문을 남기지 않는다
- 앱이 고칠 수 있는 필드(규칙 `affectedKeys().hasOnly`): 하루 카드 `highlights`·`style`·`body`·`oneLine`·`updatedAt`, 책 카드 `highlights`·`style`·`sectionVisibility`·`updatedAt`. 만들기는 서버만 한다. 앱은 지울 수 있다
- 삭제 관계(서버 트리거)
  - 하루 카드를 지우면 그 카드의 세션·메시지·기억 청크를 지운다(`indexMemoryDaily`). 앱 확인 문구에 "이날 개굴이와 나눈 대화도 함께 지워져"가 있다
  - 책 카드를 지우면 이전 판(`versions`)과 청크를 지운다(`indexMemoryBookCard`). 하루 카드는 남는다
  - 책장에서 책을 빼도 카드·대화는 남는다. 회원탈퇴는 서버 `deleteAccount`가 사용자 아래 전부를 지운다(아래 "계정")
- 저장 버튼(15d D14): 하루 카드 버튼은 늘 [이야기 저장하기]다. 누르면 바뀐 것(형광펜·꾸미기)이 있으면 저장하고(실패하면 스낵바, 그 화면에 남는다), 기록 보관소 '이야기' 탭으로 가서 그 카드를 맨 위에 두고 잠깐 테두리로 표시한다(`AppNavigationScope.openStoriesFor`, `ArchiveDashboard.focusBookId`). 기록 보관소에서 연 카드(`returnOnSave`)는 그 목록으로 돌아간다. 책 카드 [책장에 저장]도 같은 규칙으로 기록 보관소 '책장'에 간다. "✓ 이야기 저장됨"·저장 안내 줄은 없다. "🐸 개굴책방에서 나눈 이야기" 줄은 화면에서 빼고 내보내는 그림(저장·공유)에만 둔다(`StoryCard.showSource`)
- 완독 흐름: 책 상세 '다 읽었어'(또는 시작 시트의 '다 읽었어') → 완독 화면(함께한 날·나의 이야기 수·처음의 나와 지금의 나) → '다 읽은 이야기 나누기'(`startSession` completion) → 책 카드. 하루 카드가 없으면 바로 마무리 대화로 간다
- 실제 확인: `functions` 폴더에서 `firebase emulators:exec --only firestore --project demo-gaegulbook "npx tsx scripts/try_card.ts --out <결과.json>"`(ADC 필요, Firestore는 에뮬레이터만)

### 독서일지 탭(달력)

`lib/features/calendar/calendar_page.dart`. 12c에서 탭 이름을 "독서일지"로 바꿨다(코드 이름 `AppTab.calendar`는 그대로). 피그마에 없어 디자인 기초(`core/design`) 값으로 만들었다(디자인·에셋 교체 TODO).

- 데이터: 그 달 하루 카드(`DailyEntryRepository.forMonth`: `status == ready` + `date` 범위. 복합 인덱스 `dailyEntries(status, date)`)와 서재 책(표지 `cover`, 완독일 `completedAt`을 한국 날짜로)
- 머리말 "독서 일지"(가운데 15 굵게, `CalendarHeading`, 12f)
- 월 보기(일요일 시작): 기록한 날 첫 표지와 "+N", 완독일 깃발, 오늘 표시, 이전·다음 달. 날짜를 누르면 그날 하루 카드를 바로 보여 준다(12f): "○월 ○일의 이야기", 책 머리말(표지·"N번째 이야기"·제목·저자), 읽기 전용 카드. 카드를 누르면 고치는 나의 이야기(`DailyCardPage`)
- 여러 권 읽은 날(15d D12): 그날 카드가 2장 이상이면 아래 시트(`CalendarDaySheet`)를 먼저 연다. 제목 "12월 2일 (수) · 읽은 책 N권", 줄마다 표지·제목·저자·칩 "이야기 N"(`SessionRepository.storyCount(upTo:)`)·그날 한 줄·›, 맨 아래 [+ 책 추가하기](홈과 같은 `ShelfSearchPage`). 줄을 누르면 그 책 카드 한 장 화면으로 간다. 시트 높이는 내용만큼, 최대 화면 80%
- 빈 상태: 로그인 전이거나 그 달 기록이 없으면 "아직 쌓인 기록이 없어" 안내. 알림은 없다

### 개인 기억(RAG)

개굴이가 사용자의 지난 기록을 기억해 "연결" 질문을 한다(`functions/src/memory/`).

- 색인(`indexMemorySession`·`indexMemoryDaily`·`indexMemoryBookCard` 트리거): 세션이 `ended`가 될 때 개굴이 질문 + 사용자 답 쌍을, 하루 카드가 ready가 될 때(한 줄·본문이 바뀔 때) 1개를, 책 카드가 ready가 될 때 요약 1개 + 문단마다 1개(앞뒤 한 문장 겹침)를 `users/{uid}/memoryChunks/{원천종류_원천id_순번}`에 임베딩(1536, RETRIEVAL_DOCUMENT)과 함께 쓴다
  - 제외: 주제 칩·건너뛰기·더 이야기하기·잘 모르겠어·맞장구(6자 미만)·연결 부정, 위기 세션(`crisisFlagged`)과 그 카드
  - 원문 해시가 바뀐 청크만 다시 임베딩, 없어진 청크는 지운다. 세션·카드를 지우면 청크도 지운다(하루 카드를 지우면 그날 세션과 그 청크까지)
  - kill switch가 켜졌거나 사용자 하루 임베딩 300개를 넘으면 미루고 다음 저장 때 다시 한다. 재시도는 없다
- 검색(`chatTurn`, 연결 질문을 쓸 수 있는 차례에만): 질의 임베딩 → 같은 책 10 + 다른 책 10 벡터 검색 → 거르기(지금 세션·지금 하루 카드, 막힌 연결. 같은 책 기록은 위치로 거르지 않는다) → 점수(유사도 + 최근성 + 같은 책) → MMR → 상위 3 → 유사도 임계값. 1.5초를 넘거나 실패하면 기억 없이 답한다
- 연결 질문: 3번째 턴부터, 세션당 1회, 위기 0단계, 질문한 차례·쉬운 선택지·이야기 제안 차례 제외(세션당 검색 3번까지). 근거 문장("지난번 『책』 이야기할 때 '…'라고 했잖아")의 '…'는 기억의 사용자 말에 그대로 있어야 한다(답 검사). 선택지에 "그건 좀 달라"가 붙고, 이를 고르거나 "아닌데·상관없어"처럼 부정하면 `memoryBlocks/{청크id}`에 막아 다시 쓰지 않는다
- 조정값(가중치·임계값)은 `functions/src/memory/rank_config.ts` 한곳에 둔다. 바꾸면 평가를 다시 돌린다: `functions` 폴더에서 `firebase emulators:exec --only firestore --project demo-gaegulbook "npx tsx scripts/eval_memory.ts --out <결과.json>"`(ADC 필요, Firestore는 에뮬레이터만). 목표는 recall@3 0.8 이상, 부적절 연결 0
- 실제 대화 확인: `npx tsx scripts/try_chat.ts --memory`(같은 에뮬레이터 방식)
- 개인정보 원칙
  - 본인 기록만 쓴다. 검색은 늘 `users/{uid}/memoryChunks` 안에서만 하고 `collectionGroup`을 쓰지 않는다(단위 테스트로 막는다)
  - 위기 세션은 색인하지 않는다
  - 로그에 청크 원문·질의문을 남기지 않는다(개수·점수·시간만)
  - 앱은 기억 데이터를 읽지도 쓰지도 못한다(규칙). 회원탈퇴는 서버(`deleteAccount`, 사용자 문서가 지워지면 `purgeMemory`도)가 지운다

### 계정(로그인·가입·탈퇴)

로그인은 Google·카카오 두 가지다(Apple은 만들지 않았다. iOS 출시 전 심사 지침 4.8 대응을 다시 정한다).

- 카카오 로그인: 앱 `kakao_flutter_sdk_user`(카카오톡이 있으면 카카오톡, 없거나 실패하면 카카오계정) → 서버 `kakaoSignIn`(로그인 전 함수라 `guardedCall` 대신 App Check 설정·IP별 1분 10회(`rateLimits/ip_*`, 마지막 호출 1일 뒤 TTL로 지움)·토큰 형식 검사) → 카카오 `/v1/user/access_token_info`로 앱 id 1669547 확인 → `/v2/user/me` 회원번호 → Firebase 사용자 `kakao:{회원번호}`가 없으면 만들고 커스텀 토큰 → 앱 `signInWithCustomToken`. 카카오 동의항목은 받지 않는다. 커스텀 토큰은 함수 서비스 계정에 `roles/iam.serviceAccountTokenCreator`가 있어야 만든다
- 가입 8단계(12e, `users/{uid}`, 단계마다 저장, `signupStep`으로 이어서): 1 약관(필수 3개 `consents.terms/privacy/age14 = {version, agreedAt}`) → 2 연구 보관(선택, 기본 꺼짐, `consents.research = {agreed, version, at}`) → 3 닉네임(2~12자) → 4 환영 → 5 요즘 감정(`taste.emotions`) → 6 관심 분야(`taste.interests`, 각 최대 3개) → 7 성별·연령대(선택·건너뛰기, `profile.gender`·`ageBand`, 건너뛰면 null) → 8 취향 결과(기다리는 동안 막대형 "개굴이가 취향을 살펴보고 있어요"(60초에 90%, 결과가 오면 끝까지 채우고 넘김), 대표 책 태그는 그 책 주제 `tags`이고 없으면 고른 분야·감정, `recommend(signup)`, `taste.summary`, 실패하면 규칙 문장과 "나중에 홈에서 추천받기". [다음]·닫기 모두 `signupCompletedAt`) → 홈. 첫 책 꽂기 단계는 없고 홈 빈 책장이 대신한다
- 단계 번호 형식: 새 번호를 쓴 문서에는 `signupStepVersion: 2`가 있다. 이 필드가 없는 옛 문서(1 시작 ~ 9 첫 책 꽂기)는 읽을 때 `migrateSignupStep`으로 바꾼다(옛 1·2 → 약관, 3 → 연구 보관, 4 → 닉네임, 5~8 그대로, 9 → 가입 완료로 쓰고 앱으로). 규칙은 `signupStep` 1~9를 받고, `signupStepVersion`이 있으면 2이고 단계는 8 이하여야 한다
- `SignupGate`: 필수 동의(지금 버전)·닉네임·`signupCompletedAt`이 모두 있어야 앱으로 간다. 약관 버전은 `signup_store.dart`의 `consentVersions`(14: terms·privacy·research `2026-12-09`, age14 `2026-12-01`). 바꾸면 가입을 마친 사용자도 약관 화면만 다시 본다. 약관 "보기"는 정책 사이트 문서를 앱 안 브라우저 탭으로 연다(`PolicyLinks.open`)
- 성별·연령대는 통계·추천 참고용이다. 대화·카드·추천 AI 입력에 넣지 않는다(서버 테스트로 확인)
- 규칙: `users/{uid}` 문서는 가입 정보 형식(동의 모양, 취향 개수, 성별·연령대 선택지)을 검사하고, 앱은 지우지 못한다
- 내 정보 수정의 닉네임은 `users/{uid}.nickname`(`UserRepository.saveNickname`)과 Firebase 표시 이름을 함께 바꾼다(`saveProfileName`, 12f). 가입 정보를 먼저 쓴다
- 회원탈퇴 `deleteAccount`(callable): 로그인 5분 이내(`auth_time`)가 아니면 `failed-precondition` → 앱이 로그인 방식별로 다시 확인(Google 재인증, 카카오는 같은 uid로 다시 로그인)하고 한 번 더 부른다 → `users/{uid}` 전체(`recursiveDelete`)·`rateLimits/{uid}`·`requests/{uid}_*` → 카카오 사용자면 어드민 키로 연결 끊기(실패해도 진행) → Auth 사용자 삭제. 공용 `bookDossiers`는 남긴다. 연구 보관(`researchArchive`)은 찾기 키로 찾아 지운다(`purgeAccount`, 웹훅도 같다)
- 카카오 연결 해제 웹훅 `kakaoUnlinkWebhook`(HTTPS, `https://asia-northeast3-gaegulbook-app.cloudfunctions.net/kakaoUnlinkWebhook`): `Authorization: KakaoAK {어드민 키}`가 맞고 `app_id`가 1669547이면 `kakao:{user_id}` 계정을 같은 방법으로 지운다(연결 끊기는 부르지 않는다). 틀리면 401

### 정책 사이트·연구 보관(14)

- 정책 사이트: `hosting/public/`의 정적 HTML(`/`, `/privacy`, `/terms`, `/account-deletion`, `/licenses`, 404). `cleanUrls`. 기본 주소 `https://gaegulbook-app.web.app`(도메인 연결은 대표). 앱의 주소는 `lib/core/config/policy_links.dart`의 `PolicyLinks` 한곳. 문서 시행일을 바꾸면 `consentVersions`도 같은 날짜로 올리고(다시 동의) 서버 `RESEARCH_CONSENT_VERSION`도 같이 바꾼다(서버 테스트가 같은지 본다)
- 개인정보처리방침은 코드가 실제로 모으는 것만 적는다. 새 데이터를 모으면 `privacy.html` 2장·5장을 고치고 hosting을 다시 배포한다(항목 → 근거 파일 표: `docs/dev/reports/14_결과.md` 2장)
- 마이페이지 설정 줄(15i): 내 정보 수정 → 약관 및 정책 → 연구 보관 동의 스위치(로그인했을 때만, 켜고 끌 때 확인 창) → 문의하기(메일, 13) → 로그아웃 → 회원탈퇴. 가운데 세 줄이 `PolicyMenu`다. 줄은 높이 57(`settingRowHeight`) + 선 1(`AppColors.settingLine` `#E0E0E0`) = 피그마 줄 간격 58
- 약관 및 정책 화면(`PolicyPage`, 15i): 마이페이지 탭 안에서 밀려 들어온다(하단 탭이 보인다). 개인정보처리방침·이용약관(웹), 오픈소스 라이선스(`showLicensePage`, 앱 이름·버전·westone, 글꼴 OFL 포함), 자료 출처(웹 `/licenses`), 맨 아래 "버전 …"·"© 2026 westone". 줄 열쇠는 `policy-privacy`·`policy-terms`·`policy-licenses`·`policy-sources`, 마이페이지 줄은 `policy-page`
- 연구 보관(`functions/src/research/`): 세션이 ended가 되면 `extractInsight`가 지금 버전(`RESEARCH_CONSENT_VERSION`) 연구 보관 동의자만 가명처리해 최상위 `researchArchive/{id}`에 쓴다. 위기 세션(`crisisFlagged`·`crisisLevelMax >= 2`)·실제 감상 없는 세션은 빼고, 위기 표시가 붙거나 세션이 지워지면 그 보관 문서를 지운다
  - 문서: `researchKey`(HMAC-SHA256(uid, `RESEARCH_HMAC_KEY`)), `book{title, author}`, `month`(YYYY-MM), `mode`, `tone`, `turnCount`, `turns[{role: user·gaegul, text}]`(개굴이 위기 안내 제외), `consentVersion`, `pseudonymVersion`, `createdAt`, `expireAt`(3년, TTL). uid·닉네임·이메일 없음. id = sha256(찾기 키:세션 id) 앞 40자(다시 연 세션은 덮는다)
  - 가명처리(`pseudonymize.ts`): 닉네임·로그인 표시 이름(2자 이상) → "사용자", 링크·이메일·주민번호(하이픈 꼴)·전화번호·주소(도로명+번호, 지번은 하이픈·번지, 동호수) → `[링크]` 등. 사람 이름은 추측하지 않는다(한계). 규칙을 바꾸면 `PSEUDONYM_VERSION`을 올리고 `test/unit/pseudonymize.test.ts`(바꿀 글 21·그대로 둘 책 문장 10)를 늘린다
  - 동의 철회: 앱이 `consents.research.agreed=false`를 쓰면 `researchConsent` 트리거가 그 사용자 보관 문서를 모두 지운다. 탈퇴는 `purgeAccount`가 지운다
  - 앱은 규칙으로 `researchArchive`를 읽지도 쓰지도 못한다. 대표만 콘솔에서 본다. 로그에는 원문 없이 개수·상태만

### 공유·신고·임시 저장·문의(13)

- 카드 공유: 하루 카드 아래 [공유하기]·책 카드 메뉴 '공유하기'. 카드 그림(`StoryImageExport.render`)을 앱 캐시 `share/`에 PNG로 쓰고(하루 지난 파일은 다음 공유 때 지운다) `share_plus`로 넘긴다. 사진첩(갤러리) 저장은 15j에서 뺐다(대표 요청, `gal` 의존성·Android 저장소 권한 없음). iOS `Info.plist`의 사진 권한 문구는 프로필 사진 고르기(`image_picker`) 때문에 남긴다
- AI 답변 신고: 개굴이 말풍선을 길게 누르면 [신고하기] [복사하기](`reply_report_sheet.dart`). 사유 4개(inappropriate·incorrect·dangerous·other)와 메모(선택, 200자) → 서버 `reportReply`(`functions/src/reports/report.ts`, `guardedCall`). 세션이 본인 것이고 그 순서 메시지가 assistant인지 보고 최상위 `reports/{id}`에 쓴다. 말풍선은 길게 누르기 때문에 글 선택(SelectionArea)을 쓰지 않는다
  - 문서: `reporterKey`(HMAC-SHA256(`report:`+uid, `RESEARCH_HMAC_KEY`)), `reason`, `note`, `reply`(답 사본), `replyKind`, `answerKind`, `crisis`, `tone`, `model`(그때 대화 모델 값), `mode`, `bookTitle`, `author`, `status`(open), `createdAt`, `expireAt`(3년, TTL). 사용자 말·uid 없음. id = sha256(찾기 키:세션 id:순서) 앞 40자(같은 메시지는 한 번만, 두 번째는 `duplicate: true`)
  - 로그는 경고 한 줄 `AI 답변 신고`(id·사유만). 앱은 규칙으로 `reports`를 읽지도 쓰지도 못한다. 탈퇴하면 `purgeAccount`가 그 사용자 신고의 메모를 비우고 `reporterKey`를 null로(답 사본·사유는 남긴다)
- 임시 저장(`lib/core/data/draft_store.dart`, 기기 `shared_preferences`만): 키 `draft_{sessionId}`(대화 입력칸), `draft_daily_{entryId}`(하루 카드 글 고치기), `draft_book_{bookKey}`(책 카드 글 고치기). 값은 `{uid, fields, savedAt}` JSON. 입력이 0.5초 멈추면 저장, 보내거나 [고치기 완료]·[취소]·[새 판으로 저장]이면 지운다(책 카드 창을 밖을 눌러 닫으면 남긴다). 카드 글 고치기를 다시 열 때 저장된 글이 지금 글과 다르면 "쓰던 글을 이어서 쓸까?"(`draft_prompt.dart`). 7일 지난 글은 앱 시작(`main`) 때, 그 사용자 글은 로그아웃(`SocialAuth.signOut`)·탈퇴 때 지운다
- 문의하기: 마이페이지 정책 메뉴 마지막 줄 → `mailto:westone251113@westonehq.com`(15c. 받은 메일은 Cloudflare 이메일 라우팅으로 운영 Gmail에 전달. Firebase·gcloud 로그인 계정은 gmail 그대로), 제목 "[개굴책방 문의]", 본문 아래에 앱 버전·기기 모델·OS 버전(`device_info_plus`, uid·대화 내용 없음). 메일 앱이 없으면 주소 복사 창. Android `queries`에 `SENDTO mailto`
- 대화 재시도 원인은 Cloud Logging `대화 답 형식 다시 요청`(`reason`)으로 센다(13 보고서 4장)

### 위기 대응

- 사용자 말마다 키워드 프리필터(`functions/src/chat/crisis.ts`)로 후보를 고르고, 후보만 AI로 0~3단계를 판정한다. AI가 실패하면 강한 표현은 2단계, 약한 표현은 1단계로 본다
- 1단계: 짧은 공감, 해석·반대편·상징 질문을 멈춘다. 안내는 하지 않는다
- 2단계 이상: 대화 생성을 멈추고 캐릭터 연출 없는 안내(연락처)를 세션당 한 번 보낸다. 3단계로 오르면 다시 안내한다. 세션에 `crisisFlagged`를 남기고, 화면은 입력을 잠그고 "대화 마치기"만 둔다
- 안내 문구·연락처를 고치는 곳: `functions/src/chat/crisis_messages.ts`(자살예방상담전화 109, 마들랜, 112, 119. 마지막 확인 2026-11-30). 고치면 확인 날짜를 바꾸고 `npm --prefix functions test`와 실제 모델 평가 `npx tsx scripts/eval_crisis.ts`(functions 폴더, ADC 필요)를 다시 돌린다
- 테스트 세트는 `functions/test/fixtures/crisis/`. 목표는 정탐 놓침 0이다. 테스트 문장에 자해·자살의 방법·수단을 쓰지 않고, 로그에는 사용자 문장을 남기지 않는다

### kill switch(서버 전체 멈춤)

서버 함수는 `system/guard` 문서를 30초마다 읽어 `killed`가 `true`면 모든 callable 호출을 `unavailable`("개굴이가 잠깐 쉬는 중이야…")로 거절한다. 관리용 함수는 없고 콘솔에서 문서를 고친다.

- 켜기: Firebase 콘솔 → Firestore → `system/guard` 문서에서 `killed`를 `true`, `killedBy`를 `manual`, `reason`에 이유를 적는다(문서가 없으면 만든다)
- 끄기: 같은 문서의 `killed`를 `false`로 바꾼다. 예산(`killedBy: budget`)이나 일일 임계치(`killedBy: daily`)로 켜진 경우에도 원인을 확인한 뒤 같은 방법으로 끈다
- 바꾼 값은 인스턴스마다 최대 30초 뒤에 적용된다. 문서가 없으면 꺼진 것으로 본다

서버(functions)는 다음으로 검사한다. 에뮬레이터 테스트에는 Java가 필요하다(Android Studio의 `jbr`을 `JAVA_HOME`으로 쓸 수 있다).

```sh
npm --prefix functions install
npm --prefix functions run typecheck
npm --prefix functions run test:unit    # 에뮬레이터 없이
npm --prefix functions test             # 타입 검사 + Firestore 에뮬레이터 테스트
```

주석을 달거나 고친 뒤에는 아래 두 검사를 돌린다.

```sh
git add -A lib test
dart run tool/check_comment_only_diff.dart   # 올린 변경이 주석·공백만 바꿨는지(코드 변경 금지 단계에서)
dart run tool/check_comment_rules.dart       # 80자, 해요체·영어, TODO 형식, 라벨 블록 누락
```

`check_comment_only_diff`는 테스트 이름 변경을 허용하려면 `--allow-test-names`, 파일 삭제를 허용하려면 `--allow-deleted`를 붙인다.

## 공통 규칙

(`docs/dev/00_개발_로드맵.md`의 "공통 규칙"을 옮겼다)

- 작업 전 `CLAUDE.md`, 이 로드맵, `docs/dev/주석_규칙.md`, 기획서 해당 부분을 읽는다.
- 새로 쓰거나 고친 코드에는 주석 규칙을 적용한다. 작성자는 `박건준`, 넘겨받은 코드는 `기존 개발팀`.
- 브랜치: 03단계부터 모든 단계를 `develop` 하나에서 이어서 한다(단계별 브랜치를 만들지 않는다). main에는 병합하지 않는다. 원격 저장소에는 모든 단계가 끝난 뒤 사용자가 `develop`을 push한다(그 전에는 push하지 않는다). 01·02의 `stage/*` 브랜치는 기록으로 남긴다.
- 작은 단위로 커밋한다. 커밋 메시지·보고서·테스트 이름 등 기록은 모두 한국어로 쓴다(형식은 주석 규칙 9장).
- 단계 범위 밖의 일은 하지 않고 보고서의 "다음 단계 메모"에 적는다.
- 끝나면 `flutter analyze`, `flutter test`(+ functions 테스트)를 돌리고 `docs/dev/reports/NN_결과.md`를 쓴다.
- 키·비밀값은 저장소에 넣지 않는다.

## 주석 규칙

- 코드를 쓰거나 고치기 전에 `docs/dev/주석_규칙.md`를 다시 읽는다.
- 작성자 표기
  - 넘겨받을 때부터 있던 코드: `작성: 기존 개발팀`
  - 새로 만든 코드: `작성: YYYY-MM-DD HH:MM · 박건준`
  - 기존 코드를 고친 경우: `작성: 기존 개발팀` 아래에 `수정: YYYY-MM-DD HH:MM · 박건준`(최신 1줄만)
  - 주석만 달거나 파일만 옮긴 경우에는 `수정:`을 달지 않는다.
- 자동 생성 파일(`lib/firebase_options.dart`)에는 주석을 달지 않는다.

## 지켜야 할 원칙

- 이야기 카드에는 사용자가 실제로 한 말만 쓴다. 개굴이의 말이나 사용자가 고르지 않은 선택지를 사용자의 생각으로 쓰지 않는다.
- 말투(15e, D17): 화면 글(제목·머리말·묶음 제목·회색 안내·버튼·빈 화면·로딩 글·확인 창·스낵바)은 존댓말(해요체)로 쓴다. 개굴이 목소리(대화 말풍선·첫 인사·추천 이유·카드의 개굴이 한마디·"개굴이가 생각 중이야…" 같은 대화 중 표시·위기 안내는 서버)는 반말 그대로다. 오류·시스템 안내는 어느 화면에서 보이든 존댓말이다(15f, `ServerApi.messages`·`ReadingApi.error`·`conversationError` 포함). 일부러 반말로 둔 개굴이 말 7줄(서재 담기 축하 2·마이페이지 친밀도 3·이야기 읽기 2)은 `docs/dev/reports/15f_결과.md` 3장에 있다. 서버가 보내는 한국어 오류 문구(kill switch 등)는 서버 쪽이라 아직 반말이다
- 짧게 지나가는 동그라미 로딩은 `AppColors.primary`로 쓴다. 기다림이 긴 화면(대화 준비·추천·레시피·취향 분석·이야기 정리)은 막대형 `LoadingProgressScene`이다.
- 키·비밀값은 저장소에 넣지 않는다. 실행 값은 `config/dev.json`(gitignore 대상)에 둔다.
- 이미지 에셋은 지우지 않는다. 지금 쓰지 않는 이미지도 보존한다.
- `archive/original` 브랜치는 넘겨받은 원본 보관용이다. 수정하지 않는다.
