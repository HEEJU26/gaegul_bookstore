# Mac에서 할 작업 목록

> Windows에서 할 수 없는 iOS 작업을 여기에 모은다. Mac을 쓸 수 있을 때 한 번에 처리한다(늦어도 15 출시 빌드 전).
> 각 단계 보고서에 Mac 작업이 나오면 이 문서에 추가하고, 끝낸 항목은 체크한다.

## 준비물

- Mac + Xcode 최신 안정판, CocoaPods
- Flutter(개발 PC와 같은 버전), Firebase CLI(westone 계정 로그인), `flutterfire` CLI
- Apple Developer 조직 계정(westone) — 팀 ID 확인

## 작업

| # | 출처 | 할 일 | 완료 |
|---|---|---|---|
| 1 | 04 보고서 6-3 | `flutterfire configure --project=gaegulbook-app --account=westone251113@gmail.com --platforms=android,ios --ios-bundle-id=kr.westone.gaegulbook --yes` 다시 실행. `GoogleService-Info.plist`를 Runner 타깃 리소스에 넣고 Crashlytics dSYM 업로드 스크립트 추가 | [ ] |
| 2 | 04 보고서 6-3 | 첫 iOS 빌드로 `ios/Podfile` 생성 → `platform :ios, '15.0'` 이상 → `pod install` | [ ] |
| 3 | 04 보고서 6-3 | Xcode → Runner → Signing & Capabilities: 팀 선택, App Attest 추가, 번들 ID `kr.westone.gaegulbook` 확인 | [ ] |
| 4 | 04 보고서 6-3 | 시뮬레이터·기기에서 Google 로그인 확인(`Info.plist`의 URL 스킴은 넣어 둠) | [ ] |
| 5 | 04 보고서 6-2 | iOS 디버그 실행 → Xcode 콘솔의 App Check 디버그 토큰을 Firebase 콘솔에 등록 | [ ] |
| 6 | 04 보고서 6-2 | Firebase App Check에 iOS App Attest·DeviceCheck 등록(Apple 팀 ID 필요) | [ ] |
| 7 | 09 보고서 6-1 | 이야기 카드 "이미지로 저장" → 사진 권한 창 문구(`Info.plist`의 `NSPhotoLibraryAddUsageDescription`·`NSPhotoLibraryUsageDescription`, 넣어 둠) 확인, 사진첩 "개굴책방" 앨범에 저장되는지 확인 | [ ] |

## 나중 단계에서 추가될 예정

- 12: Apple 로그인(Sign in with Apple capability, Firebase Apple 제공업체 설정)
- 12: 카카오 로그인 iOS 설정(URL 스킴 `kakao{네이티브 앱 키}`, `LSApplicationQueriesSchemes`)
- 15: 배포 인증서·프로비저닝 프로필, App Store Connect 앱 등록, TestFlight 업로드
