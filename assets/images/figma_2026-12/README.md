# 피그마 에셋 (2026-12-09)

Figma "캡스톤아자아자"에서 꺼낸 그림. `@4x`는 피그마 화면 크기의 4배로 내보낸 것, `src_`는 피그마에 올라간 원본 그림(잘라 쓰기 전)이다.
수정안: `docs/design/피그마_수정안_2026-12.md`.

| 파일 | 피그마 위치 | 쓰는 곳 |
|---|---|---|
| `tab_home@4x.png`, `tab_calendar@4x.png`, `tab_records@4x.png` | 마이페이지 화면 하단 탭(기본 상태, 선 아이콘 #A38A6B) | 하단 탭 기본 아이콘. 선택 상태는 같은 그림을 주색으로 칠한다(아래) |
| `tab_home_selected@4x.png` | 메인페이지 하단 탭(홈 선택, 채운 집) | 홈 선택 아이콘(채운 모양, #6D824B). 달력·책 선택 상태는 기본 선 아이콘을 #6D824B로 칠한다 |
| `tab_my_original.png` | 메인페이지 하단 탭 마이페이지(기본, 개구리 얼굴 선) | 마이페이지 탭 기본 |
| `src_tab_my_selected_original.png` | 마이페이지 하단 탭(선택, 채운 개구리 얼굴) 원본 | 마이페이지 탭 선택(여백을 잘라 쓴다) |
| `tone_basic@4x.png`, `tone_soft_f@4x.png`, `tone_fact_t@4x.png` | 이야기 6 개굴이 고르기 카드 | 개굴이·F 개굴이·T 개굴이 카드, 바꾸기 시트, 대화 위 띠 |
| `src_tone_f_t_original.png` | F·T 캐릭터 원본(1536×1024) | 더 큰 크기가 필요할 때 여기서 자른다 |
| `home_card_frog@4x.png` | 메인페이지 읽는 중 카드 위 개구리 | 홈 카드 |
| `profile_frog@4x.png` | 마이페이지 프로필 개구리 | 마이페이지 프로필 |
| `nickname_frog_face@4x.png` | 닉네임 화면 개구리 얼굴 | 닉네임 화면 |
| `splash_frog_logo@4x.png` | 시작 화면 '개굴책방' 위 개구리 두 마리 | 스플래시 로고 그림 |
| `src_splash_illustration_original.png` | 시작 화면 방 그림 원본(1429×1101) | 스플래시 그림(12e "원본 필요" 해결) |
| `src_icon_sheet_original.png` | 작은 아이콘 시트 원본(1536×1024) | 아이콘 6·7 등이 여기서 잘린 것 |

- 말풍선 옆 대표 캐릭터·개굴이 포즈는 `assets/design_source/08_개굴이_포즈16.png`(1254×1254)과 같은 원본이다.
- 아직 없는 것: `frog_reading` 큰 그림, `recipe_result_chef`의 3배 원본(피그마에 없음). `design_source`에서도 더 큰 것을 자를 수 없었다(12f 보고서 4장).

## 12f 반영(2026-12-09)

- `src_*`와 `tab_my_original.png`는 `assets/design_source/figma_2026-12/`로 옮겼다(앱에 넣지 않는다). 위 표의 "쓰는 곳"은 그 원본에서 만든 아래 파일이 맡는다
- 새로 만든 파일
  - `tab_my@4x.png`·`tab_my_selected@4x.png`: 마이페이지 탭 기본·선택(흰 잡티를 지우고 여백을 잘랐다)
  - `splash_illustration@3x.png`: 스플래시 그림(원본을 투명 배경 3배로)
  - `chat_frog@3x.png`: 말풍선 옆 대표 캐릭터(`08_개굴이_포즈16.png`에서 3배 기준으로 자름)
- 바꾼 옛 그림은 `assets/images/_lowres_backup/`에 `*_12e.png`로 남겼다
