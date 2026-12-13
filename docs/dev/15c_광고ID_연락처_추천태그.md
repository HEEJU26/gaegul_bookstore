# 15c 광고 ID 권한 제거 · 연락처·조직 웹사이트 westonehq.com · 추천 태그 + 1.0.0+7

Claude Code에 이 파일 전체를 붙여 넣어 실행합니다. 15b를 마친 뒤 실행한다.

---

## 실행 전에 사람이 할 일

- `westone251113@westonehq.com` 메일 수신을 대표가 확인했다(2026-12-14). 받는 메일은 Cloudflare 이메일 라우팅으로 `westone251113@gmail.com`에 전달되고, 보내는 메일은 예스닉(whoisworks)으로 나간다(SPF에 둘 다 있음).
- Play Console 계정은 아직 없다(D-U-N-S 발급 대기, 추적 번호 11363974). iOS는 하지 않는다.

## 미리 받은 승인(대표, 2026-12-12)

- `firebase deploy --only hosting`(정책 사이트 연락처), `firebase deploy --only functions`(추천 태그), 배포 뒤 `npx tsx scripts/smoke_prod.ts`
- 하지 않는 것: main 병합·push, 비밀값 변경, `ENFORCE_APP_CHECK=true`, kill switch, 결제·예산, Play·카카오 콘솔, Cloudflare DNS(웹사이트 소유 확인은 Play가 요구할 때 Chrome으로 따로 한다)

## 역할과 목표

너는 개굴책방 Android 첫 출시 직전 빌드를 다듬는 개발자다. 아래 세 가지와 광고 ID 권한 제거를 하고 1.0.0+7로 다시 빌드한다.

먼저 읽을 것:
- `CLAUDE.md`, `docs/dev/주석_규칙.md`
- `docs/dev/reports/15b_결과.md`, `docs/dev/출시_최종_점검표.md`, `docs/dev/출시_준비_목록.md`
- `docs/store/등록정보.md`, `docs/store/데이터_보안_답변.md`
- `hosting/public/privacy.html`, `lib/core/config/policy_links.dart`
- `functions/src/recommend/`(service·prompts·config), `lib/features/recommendation/`

## 0. 광고 ID 권한 제거(필수)

- 지금: 1.0.0+6 AAB 매니페스트에 `com.google.android.gms.permission.AD_ID`, `android.permission.ACCESS_ADSERVICES_AD_ID`, `android.permission.ACCESS_ADSERVICES_ATTRIBUTION`이 있다. Firebase Analytics(play-services-measurement)가 넣었다. 앱은 광고가 없어 Play "광고 ID 선언"에서 "사용 안 함"을 고르려면 이 권한이 없어야 한다.
- 고칠 것
  1. `android/app/src/main/AndroidManifest.xml`에 `xmlns:tools`를 두고 세 권한을 `tools:node="remove"`로 뺀다.
  2. `<application>`에 메타데이터 `google_analytics_adid_collection_enabled` = `false`를 넣는다(광고 ID 수집 끔). `google_analytics_default_allow_ad_personalization_signals` = `false`도 넣는다.
  3. Analytics 이벤트 4개(`app_events.dart`)는 그대로 둔다.
- 확인
  - AAB의 `base/manifest/AndroidManifest.xml`(bundletool 또는 `aapt2 dump`)과 테스트 APK(`aapt2 dump permissions`)에 세 권한이 없는지
  - 남은 권한 전체 목록을 보고서에 적는다(INTERNET, ACCESS_NETWORK_STATE, WAKE_LOCK, 사진 저장용 WRITE_EXTERNAL_STORAGE(maxSdk) 등, 각각 어디서 왔는지)
- 문서
  - `docs/store/데이터_보안_답변.md`: "기기 또는 기타 ID" 줄에 "광고 ID 수집 안 함(권한 제거, 15c)"을 적는다. 1장 표에 "광고 ID 선언: 아니요(광고 ID를 쓰지 않음)"를 더한다
  - `docs/dev/출시_최종_점검표.md` 8번에 "앱 콘텐츠 → 광고 ID: 아니요"를 넣는다
  - 개인정보처리방침에 광고 ID 관련 문장이 있으면 맞게 고친다(없으면 그대로)

## 1. 조직 웹사이트를 westonehq.com으로

- 정한 것: Play Console **조직 계정의 웹사이트**는 `https://westonehq.com`(westone 회사 홈페이지, D-U-N-S 신청 메일 도메인과 같다). 앱의 정책 사이트(`gaegulbook-app.web.app`의 개인정보처리방침·계정 삭제 등)는 그대로 둔다.
- 고칠 것(문서만)
  - `출시_최종_점검표.md` 2번: 조직 웹사이트 `https://westonehq.com`. 소유 확인은 Play가 안내하는 방법(Search Console)으로 하고, DNS TXT가 필요하면 Cloudflare(westonehq.com DNS)에 넣는다고 적는다. 홈페이지는 Cloudflare Worker(`westonehq-page`)라 Firebase Hosting에 파일을 넣는 방법은 쓰지 않는다
  - `출시_준비_목록.md` A-2: 결정 반영(조직 웹사이트 westonehq.com, 앱 정책 사이트는 web.app 유지, 정책 사이트에 커스텀 도메인 연결은 출시 뒤 선택)
  - `docs/store/등록정보.md` 앱 정보 표: "웹사이트"(스토어에 보이는 앱 웹사이트)는 `https://gaegulbook-app.web.app` 그대로, "조직 웹사이트(Play 계정)" 줄을 새로 넣어 `https://westonehq.com`
- 정책 사이트 `hosting/public/` 운영자 정보(바닥글·index의 운영자 표)에 회사 홈페이지 `https://westonehq.com` 링크를 더한다.

## 2. 연락처 이메일을 westone251113@westonehq.com으로

- 바꿀 곳(사용자에게 보이는 연락처만)
  - `lib/core/config/policy_links.dart`의 `contactEmail`(문의하기 mailto·주소 복사 창이 쓴다)
  - `hosting/public/`의 모든 페이지(privacy·account-deletion·index·licenses·404 등)의 mailto와 글자
  - `docs/store/등록정보.md`(연락처 이메일, 자세한 설명 끝의 문의 줄), `콘텐츠_등급_답변.md`, `데이터_보안_답변.md`에 있으면
  - `CLAUDE.md` "공유·신고·임시 저장·문의(13)"의 문의하기 주소
- 바꾸지 않을 곳
  - **Firebase·gcloud 계정 `westone251113@gmail.com`**(CLAUDE.md의 `--account`, `firebase login:use` 등). 로그인 계정이라 그대로 둔다
  - 지난 단계 프롬프트·보고서(`docs/dev/NN_*.md`, `reports/`)는 기록이라 고치지 않는다
- 개인정보처리방침: 연락처만 바뀌므로 **시행일과 `consentVersions`·`RESEARCH_CONSENT_VERSION`은 그대로**(다시 동의 받지 않는다). 대신 문서 끝 시행일 옆에 "최종 수정 2026-12-12(연락처 변경)"를 적는다. 이 판단을 보고서에 남긴다
- 테스트: `policy_links` 주소를 보는 테스트가 있으면 고치고, `contact_mail` 테스트(mailto 주소)도 맞춘다
- 배포: `firebase deploy --only hosting …` 뒤 `curl`로 `/privacy`·`/account-deletion`에 새 주소가 보이는지, 옛 gmail 주소가 남지 않았는지(`grep`) 확인한다

## 3. 취향 저격 대표 카드 태그를 책 주제로

- 지금: `book_recommendation_page.dart` 대표 추천 카드 태그가 `'#${_kind.label}'`라 "#비슷한 장르"·"#같은 작가"처럼 탭 이름이 나온다. 피그마(캡처 21)는 "#희망 #성장 #성찰"처럼 그 책의 주제다.
- 고칠 것
  - 서버 `recommend` 결과 책마다 `tags`(짧은 주제어 0~3개, 한 단어 또는 두 단어, `#` 없이)를 붙인다
    - AI 제안(비슷한 장르·레시피·가입 추천): 출력 스키마에 `tags`를 더하고 프롬프트에 "그 책의 주제·분위기를 나타내는 낱말 2~3개. 줄거리 사건·결말·인물 이름은 넣지 마"를 넣는다. 서버가 길이(각 8자 이하)·개수(최대 3)·중복·`#`·문장부호를 정리하고, 틀린 것은 버린다(태그 때문에 다시 요청하지 않는다)
    - dossier 보완(knn): 그 dossier `themes` 앞 3개
    - 같은 작가 탭(AI 없음): 그 책 dossier가 ready면 `themes` 앞 3개, 없으면 빈 목록
  - 이력 `results[]`에도 `tags`를 저장한다(중복 요청 때 같은 값). 로그에는 태그 원문을 남기지 않는다(개수만)
  - 앱: 결과 모델에 `tags`(없으면 빈 목록, 옛 이력 호환). 대표 카드는 `tags`를 `#주제`로 보여 주고, 비었으면 태그 줄 없이 둔다. 특별판·"전에 추천했던 책" 태그는 그대로 뒤에 둔다. 레시피 결과·이유 시트에 태그 자리가 있으면 같은 값을 쓴다(새 자리는 만들지 않는다)
  - 스포일러: 태그는 다 읽기 전 책에도 보이므로 주제어만. 검증에서 dossier 인물 이름과 같은 태그는 버린다(기준 책·추천 책 dossier가 있을 때)
- 테스트: 서버 단위 테스트(태그 정리·버리기·knn·같은 작가), 앱 위젯 테스트(태그 있음·없음·옛 이력)
- 확인: `try_recommend.ts`로 비슷한 장르·레시피 한 번씩 돌려 태그가 붙는지 본다(키는 화면에 내지 않는다)

## 4. 빌드·배포

1. 서버: `npm --prefix functions test`, 규칙 테스트 → `firebase deploy --only functions …` → smoke 성공
2. 앱: 버전 1.0.0+7(`pubspec.yaml`). `flutter analyze` 0건, `flutter test` 전부, 주석 검사(`check_comment_rules`)
3. 화면 모음(`flow_screens_test.dart`)·스토어 그림을 다시 그린다. 책_추천 2장이 "#주제" 태그로 바뀌었는지 본다. 바탕화면 `개굴책방_출시준비/screenshot/`에 덮어쓴다
4. AAB(업로드 키)와 테스트 APK(`-P testSigning=true`, `APP_CHECK_DEBUG=true`)를 만들어 바탕화면 `개굴책방_출시준비/`에 `개굴책방_1.0.0+7.aab`, `개굴책방_1.0.0+7_테스트.apk`로 복사한다. 이전 파일은 지우지 않는다
5. 점검표·기기 테스트 목록·Word 사본을 1.0.0+7로 고치고 폰에서 볼 것(문의하기 받는 주소, 정책 사이트 연락처, 추천 태그)을 더한다

## 5. 커밋·보고서

- `develop`에 작은 단위로 커밋한다(권한, 연락처, 정책 사이트, 추천 태그 서버, 추천 태그 앱, 빌드, 문서). main 병합·push는 하지 않는다.
- 보고서 `docs/dev/reports/15c_결과.md`: 0~3 결과, 남은 권한 목록, 바꾼 주소 목록(바꾸지 않은 곳과 이유), 배포·smoke, 검사, 빌드 파일, 다음 단계 메모
- 로드맵 표에 15c 행(완료)을 더한다.

## 하지 않는 것

- Firebase 로그인 계정 변경, 정책 문서 시행일·동의 버전 올리기
- 정책 사이트 커스텀 도메인 연결, Cloudflare·Search Console·Play Console 작업
- 홈 "이야기 N" 숫자 맞추기(대표 결정 2026-12-10)
- 이미지 에셋 삭제, `archive/original` 브랜치 수정, iOS
