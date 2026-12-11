# 작성: 2026-12-02 00:18 · 박건준
# 목적: 릴리스 빌드 코드 축소(R8)에서 지킬 클래스.
#       - 카카오 Flutter SDK v2는 HTTP를 Dart에서 하고, 안드로이드 쪽은 로그인
#         화면(액티비티)과 Pigeon 메시지만 있다. 액티비티는 매니페스트로 지켜지지만
#         리플렉션으로 찾는 일이 생겨도 깨지지 않게 플러그인 패키지를 통째로 둔다
# 근거: 기획 — 12b 결정 "코드 축소(R8)로 카카오 SDK·Firebase가 깨지지 않는지".
#       Firebase 플러그인은 자체 consumer 규칙을 넣는다
-keep class com.kakao.sdk.flutter.** { *; }
-dontwarn com.kakao.sdk.flutter.**
