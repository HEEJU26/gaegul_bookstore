# 06 책 정보(dossier)

Claude Code에 이 파일 전체를 붙여 넣어 실행합니다.

---

## 실행 전에 사람이 할 일

- 국립중앙도서관 ISBN 서지정보 API 인증키가 있으면 다음처럼 등록한다.
  1. 키를 텍스트 파일 하나에 저장한다.
  2. Claude Code가 0번 단계에서 물으면 그 파일 경로를 알려 준다.
- 키가 아직 없어도 실행해도 된다. 그때는 총 쪽수를 비워 두고, 키가 생기면 비밀값만 등록하면 된다.

## 역할과 목표

너는 개굴책방(`gaegul_bookstore`)의 책 정보(dossier) 서버를 만드는 개발자다.
이 단계의 목표는 세 가지다.
1. 사용자가 책을 등록하면 서버가 그 책의 공용 정보(`bookDossiers/{isbn}`)를 한 번만 만든다.
   - 내용: 요약, 인물, 주제, 분위기, 줄거리 구간, 스포일러, 확신도, 총 쪽수
2. 총 쪽수는 국립중앙도서관 ISBN 서지정보 API의 `PAGE`에서 가져온다. 책갈피 스포일러 기준에 쓰인다.
3. dossier 임베딩(1536차원)을 저장하고 Firestore 벡터 인덱스를 만든다. 11단계 추천에서 쓴다.

대화·추천에서 dossier를 쓰는 것은 07·11단계에서 한다. 이 단계에서는 앱 화면을 바꾸지 않는다.

먼저 읽을 것:
- `CLAUDE.md`
- `docs/dev/주석_규칙.md` (TypeScript에도 적용)
- `docs/dev/00_개발_로드맵.md`
- `docs/dev/reports/05_결과.md` (6장 "다음 단계 메모")
- `docs/dev/Firebase_설정_기록.md`
- `docs/개굴책방_최종기획서.md` 5장의 "책 정보", "카카오 사용 원칙", "RAG"(dossier 청킹), "안전장치"
- `docs/design/피그마_디자인_분석.md` 7장(책갈피 기술 검토)

## 결정 사항

- 트리거: Firestore `users/{uid}/books/{bookId}` 문서 생성(`onDocumentCreated`, 리전 asia-northeast3)
- dossier 키는 ISBN-13이다. 지금 책 id가 ISBN-13이면 그대로 쓴다.
  - ISBN이 없는 책(`kakao:` id)은 dossier를 만들지 않는다. 기획서의 "제목 기반 모드"로 넘긴다.
- AI 입력: 카카오 원칙("AI 입력 금지")을 지킨다. 카카오 검색 결과에서 온 제목·저자·소개는 AI에 넣지 않는다.
  - 국립중앙도서관 서지정보 키가 있을 때: ISBN + 국립중앙도서관의 제목·저자·출판사
  - 키가 없을 때: ISBN만
  - 어느 쪽이든 Google Search grounding으로 책 내용을 찾는다
  - devtalk 기존 답변으로 확인됨: 카카오 검색 API 응답은 AI 입력 금지(로드맵 미결 사항 참고)
- 서버 AI: `@google/genai`를 Vertex AI 방식으로 쓴다.
  - 인증은 서비스 계정(ADC)이고, Agent Platform(Vertex AI) API는 켜 두었다.
  - 위치는 `global`이다.
  - 모델명은 배포 매개변수(`AI_MODEL_DOSSIER`, `AI_MODEL_EMBEDDING`)로 둔다. 기본값은 다음과 같다.
    - 생성: 앱과 같은 `gemini-3.5-flash-lite`
    - 임베딩: `gemini-embedding-001`
  - Google Search grounding과 구조화 출력(JSON 스키마)을 함께 쓸 수 없는 모델이면 두 번 나눠 부른다(검색 요약 → 구조화).
- 문서 모양 (`bookDossiers/{isbn}`)

| 필드 | 내용 |
|---|---|
| `status` | `pending` · `ready` · `unknown`(책을 모름) · `failed` · `deferred`(한도 초과로 미룸) |
| `isbn`, `title`, `authors`, `publisher` | 국립중앙도서관 값(없으면 AI가 찾은 값, `source`에 표시) |
| `totalPages` | 숫자 또는 null. `PAGE` 문자열에서 숫자만(예: "320 p." → 320) |
| `summary` | 스포일러 없는 소개 3~5문장 |
| `characters` | 이름·역할·한 줄 설명(스포일러 없는 범위) |
| `themes`, `moods` | 짧은 낱말 목록 |
| `plotSegments` | 순서대로 `{order, approxStartPercent, title, summary}` 5~10개 |
| `spoilers` | 결말·반전 등. `plotSegments`와 분리 |
| `confidence` | `high`(잘 앎) · `medium`(조금 앎) · `low`(모름) |
| `sources` | grounding 출처 URL 목록(최대 5개) |
| `embedding` | 1536차원 벡터(`요약 + 주제 + 분위기` 한 덩어리, `RETRIEVAL_DOCUMENT`) |
| `model`, `version`, `createdAt`, `updatedAt` | 만든 모델·스키마 버전·시각 |

- 중복 방지: 트랜잭션으로 `bookDossiers/{isbn}`가 없을 때만 `pending`으로 만든 뒤 처리한다.
  - 이미 `ready`·`unknown`이면 아무것도 하지 않는다.
  - `failed`·`deferred`는 1시간 뒤에 다시 만들 수 있다.
  - `pending`이 10분을 넘으면 새로 시작한다.
- 안전장치
  - kill switch가 켜져 있으면 `deferred`로 두고 끝낸다.
  - 일일 사용량에 `createDossier`로 센다.
  - 사용자별 하루 새 dossier 생성 한도는 30권(`limits.ts`)이다. 넘으면 `deferred`.
  - 재시도는 끄고, 실패는 `failed`로 남긴다.
  - `maxInstances`는 5다.
- 국립중앙도서관 API: `https://www.nl.go.kr/seoji/SearchApi.do?cert_key=…&result_style=json&page_no=1&page_size=1&isbn=…`
  - 비밀값 `NL_CERT_KEY`(Secret Manager)
  - 시간 제한 8초
  - 키가 없거나 실패하면 `totalPages: null`로 두고 나머지는 계속한다
- 확신도가 `low`이면 `status: unknown`으로 두고, 줄거리·스포일러는 비운다(지어내지 않게).
- 규칙: `bookDossiers`는 로그인 사용자 읽기, 쓰기는 서버만(04에서 준비됨).
  - 앱이 읽을 때 `spoilers`가 함께 내려가지 않게 한다. 스포일러는 하위 문서 `bookDossiers/{isbn}/private/spoilers`에 두고, 규칙으로 앱 읽기를 막는다. 서버만 읽는다.

## 하지 말 것

- 카카오 응답 내용을 AI 입력이나 dossier에 넣지 않는다.
- 키 값을 출력·커밋하지 않는다.
- 앱 화면, 대화·추천 코드는 바꾸지 않는다.
- main과 `archive/original`은 건드리지 않고, 병합·리베이스·push하지 않는다.

## 작업 순서

각 묶음마다 `npm --prefix functions test`, `flutter analyze`, `flutter test`, `dart run tool/check_comment_rules.dart`를 돌리고 커밋한다.

### 0. 준비
1. `develop` 브랜치인지, 작업 트리가 깨끗한지 확인한다. 이 프롬프트·로드맵 변경만 있으면 `문서: 06 프롬프트`로 먼저 커밋한다.
2. 사용자에게 국립중앙도서관 인증키 파일이 있는지 묻는다.
   - 있으면 `firebase functions:secrets:set NL_CERT_KEY --data-file <파일> --account westone251113@gmail.com`로 등록한다. 값은 출력하지 않는다.
   - 없으면 키 없이 진행하고 보고서에 적는다.
   - 함수가 비밀값을 참조하면 배포 때 값이 있어야 한다. 키가 없으면 빈 값 대신 "미설정" 표시값을 넣어 두고, 코드에서 그 값을 키 없음으로 처리한다.

### 1. 외부 호출 모듈
1. `functions/src/books/nl_seoji.ts`: ISBN으로 국립중앙도서관 서지정보를 조회한다(제목·저자·출판사·`PAGE`→`totalPages`).
   - 실제 응답 예시를 하나 받아 `test/fixtures/`에 저장한다. 키가 있을 때만 한다. 개인정보는 없다.
2. `functions/src/ai/gemini.ts`: Vertex AI 클라이언트 하나와 생성·임베딩 함수.
   - 시간 제한, 오류 변환, 토큰 사용량 로그(숫자만)
3. 테스트: 쪽수 문자열 파싱(예: "320 p.", "xii, 280p", "1책", 빈 값), 응답 오류 처리. 외부 호출은 가짜로 바꾼다.
4. 커밋: `서버: 국립중앙도서관 서지정보·Gemini 호출 모듈`

### 2. dossier 생성
1. `functions/src/books/dossier.ts`
   - 프롬프트는 서버 파일에 둔다(`functions/src/books/prompts/dossier.ts`)
   - 지어내지 말 것, 모르면 확신도 low, 스포일러는 `spoilers`에만, 줄거리 구간은 대략 위치 % 순서대로
2. `createDossier` 트리거를 만든다.
   - 순서: ISBN 확인 → 중복 방지 트랜잭션 → kill switch·한도 → 서지정보 → AI → 검증 → 임베딩 → 저장
3. AI 응답을 스키마로 검증하고, 통과하지 못하면 `failed`로 둔다.
   - 검사 항목: 필수 필드, 구간 순서, 퍼센트 범위 0~100, 글자 수 상한
4. 에뮬레이터 테스트(AI·서지정보는 가짜)
   - 첫 등록에 `ready`
   - 두 사용자가 같은 책을 동시에 등록해도 한 번만 처리
   - ISBN 없는 책 건너뜀
   - kill switch에 `deferred`
   - 사용자 한도 초과에 `deferred`
   - 확신도 low에 `unknown`
   - 스포일러가 `private/spoilers`에만 저장됨
5. 커밋: `서버: 책 등록 시 dossier 생성`

### 3. 벡터 인덱스·규칙
1. `firestore.indexes.json`에 `bookDossiers.embedding` 벡터 인덱스(1536, COSINE)를 추가한다.
2. 규칙에 `bookDossiers/{isbn}/private/**`의 읽기·쓰기 거부를 추가하고 규칙 테스트를 더한다.
3. 커밋: `서버: dossier 벡터 인덱스와 스포일러 규칙`

### 4. 배포·실제 확인
1. 실행: `firebase deploy --only functions,firestore --project gaegulbook-app --account westone251113@gmail.com`
2. 실제 확인 스크립트 `functions/scripts/try_dossier.ts`를 만든다.
   - 사용자 문서 없이 ISBN 하나로 dossier 생성 함수를 직접 부른다.
   - 결과를 화면에 요약한다.
3. 잘 알려진 한국 책 5권, 덜 알려진 책 3권, 외국 번역서 2권으로 돌린다. 다음을 표로 보고서에 남긴다.
   - 상태·확신도·쪽수·구간 수
   - 내가 보기에 틀린 내용이 있었는지
   - ISBN 목록은 네가 정하되 실제 ISBN인지 국립중앙도서관 API나 검색으로 확인한다.
4. 커밋: `서버: 06 함수 배포`

### 5. 문서
1. `CLAUDE.md`에 다음을 적는다: dossier 구조, 상태 값, 다시 만드는 방법(문서를 지우면 다음 등록 때 새로 만든다), 비밀값 목록 갱신.
2. 로드맵 06 상태를 "완료"로 바꾼다.
3. 커밋: `문서: 06 반영`

## 완료 기준

- [ ] 책 등록 → `bookDossiers/{isbn}` 생성(한 번만), 상태 값 처리
- [ ] 국립중앙도서관 쪽수(키 있을 때), 키 없을 때도 동작
- [ ] 카카오 데이터가 AI 입력에 없음(코드에서 확인 가능)
- [ ] 스포일러 분리 저장, 앱 읽기 차단 규칙 테스트
- [ ] 임베딩 1536차원과 벡터 인덱스
- [ ] functions·규칙·앱 테스트 통과
- [ ] 실제 10권 확인 표
- [ ] 보고서 작성

## 보고서

`docs/dev/reports/06_결과.md`에 다음을 쓴다.
1. 함수·모듈 구조와 처리 순서
2. dossier 문서 모양(실제 예시 1개, 스포일러 내용은 가린다)
3. 실제 10권 확인 표와 품질 메모(틀린 내용, 확신도 판단이 맞았는지)
4. 비용 추정(1권당 토큰 수와 대략 금액)
5. 사람이 할 일(국립중앙도서관 키 승인 후 등록 등)
6. 다음 단계(07) 메모

마지막에 위 내용을 요약해서 알려 줘. 병합과 push는 하지 않는다.
