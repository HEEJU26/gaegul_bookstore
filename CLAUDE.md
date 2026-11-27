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

예전 기획서(`개굴책방_기획서_v1.md`, `개굴책방_기획서_rev2.md`)와 발표 자료는 참고용이다. 기준은 최종 기획서다.

## 폴더 구조

```
lib/
  main.dart             앱 시작, 테마, 스플래시, 로그인 화면(AuthPage), 가입 확인(SignupGate)
  firebase_options.dart flutterfire가 만든 파일. firebase.json이 이 경로를 가리키므로 옮기지 않는다
  app/                  하단 탭(app_bottom_bar), 화면 이동 범위(library_navigation),
                        이야기 저장 완료 알림 대기열(bookmark_completion)
  core/
    config/             앱 전체 설정 상수(ai_config: Gemini 모델명)
    data/               여러 기능이 함께 쓰는 독서 기록 모델·구독(reading_history)
    design/             이야기 카드 스타일(story_card_style)
    widgets/            공용 위젯(app_artwork, book_cover)
  features/
    auth/               구글 로그인, 가입 절차·취향 저장, 가입 때 책 추천, 회원탈퇴
    home/               홈(reading_hub: 홈·기록 보관소 탭과 책 상세), 추천 카드, 첫 책 안내
    library/            앱 셸(LibraryShell)과 책 검색·등록(library_flow), 카카오 책 API, 책장 저장소
    conversation/       대화 화면(reading_pages의 ReviewWorkspace), 대화 AI·턴 규칙, 성격(gaegul_tone),
                        개굴이 연출, 대화·이야기 서버 호출(reading_service)
    story/              이야기 카드·편집·저장·하이라이트·이미지 내보내기
    archive/            기록 보관소 대시보드·이야기 읽기
    recommendation/     취향 저격 추천
    recipe/             AI 도서 레시피(냄비)
    monthly_story/      이달의 이야기(03단계에서 삭제 예정)
    profile/            마이페이지·프로필 수정·친밀도
    minigame/           개굴 점프 게임과 홈의 게임 띠(pond_strip)
test/                   lib/와 같은 구조
config/                 실행 설정(dev.json은 gitignore 대상, dev.example.json이 예시)
assets/images/          이미지 에셋(쓰지 않는 것도 지우지 않는다)
```

- 패키지 이름은 `gaegul_bookshop`이다. 테스트에서는 `package:gaegul_bookshop/features/...`로 import한다.
- `lib/` 안에서는 상대 경로 import를 쓴다.
- 한 파일에 여러 기능이 섞인 경우(예: `library_flow.dart`에 앱 셸과 책 검색, `reading_pages.dart`에 대화 화면과 마이페이지 래퍼)는 가장 많이 쓰는 기능 폴더에 두었다. 자세한 이유는 `docs/dev/reports/01_결과.md` 3장에 있다.

## 실행·검사 명령

```sh
flutter pub get
flutter run --dart-define-from-file=config/dev.json
flutter analyze
flutter test
```

`config/dev.json`이 없으면 `config/dev.example.json`을 복사해 실제 값을 채운다.

## 공통 규칙

(`docs/dev/00_개발_로드맵.md`의 "공통 규칙"과 같다)

- 작업 전 `CLAUDE.md`, 이 로드맵, `docs/dev/주석_규칙.md`, 기획서 해당 부분을 읽는다.
- 새로 쓰거나 고친 코드에는 주석 규칙을 적용한다. 작성자는 `박건준`, 넘겨받은 코드는 `기존 개발팀`.
- 브랜치: `stage/NN-이름`에서 작업하고 단계 끝에 main으로 합친다.
- 작은 단위로 커밋한다. 커밋 메시지·보고서·테스트 이름 등 기록은 모두 한국어로 쓴다(형식은 주석 규칙 9장).
- 단계 범위 밖의 일은 하지 않고 보고서의 "다음 단계 메모"에 적는다.
- 끝나면 `flutter analyze`, `flutter test`(+ functions 테스트)를 돌리고 `docs/dev/reports/NN_결과.md`를 쓴다.
- 키·비밀값은 저장소에 넣지 않는다.

## 지켜야 할 원칙

- 이야기 카드에는 사용자가 실제로 한 말만 쓴다. 개굴이의 말이나 사용자가 고르지 않은 선택지를 사용자의 생각으로 쓰지 않는다.
- 키·비밀값은 저장소에 넣지 않는다. 실행 값은 `config/dev.json`(gitignore 대상)에 둔다.
- 이미지 에셋은 지우지 않는다. 지금 쓰지 않는 이미지도 보존한다.
- `archive/original` 브랜치는 넘겨받은 원본 보관용이다. 수정하지 않는다.
