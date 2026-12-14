import 'package:url_launcher/url_launcher.dart';

/// 작성: 2026-12-09 19:14 · 박건준
/// 클래스: UrlOpener
/// 목적: 주소를 여는 함수(테스트에서 가짜로 바꾼다). 열었으면 true.
typedef UrlOpener = Future<bool> Function(Uri uri);

/// 작성: 2026-12-09 19:14 · 박건준
/// 클래스: PolicyLinks
/// 목적: 정책 사이트(Firebase Hosting) 주소를 한곳에 둔다. 가입 약관 "보기"와
///       마이페이지 설정이 쓴다. 도메인을 연결하면 `base`만 바꾼다.
///       - 문서 원본: `hosting/public/`(배포: firebase deploy --only hosting)
/// 근거: 기획 — 최종기획서 7장 "게시 문서", 14단계 지시 "URL은
///       lib/core/config/ 한곳에 상수로"
abstract final class PolicyLinks {
  /// 작성: 2026-12-09 19:14 · 박건준
  /// 변수: base
  /// 목적: 사이트 주소(기본 도메인).
  static const base = 'https://gaegulbook-app.web.app';

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 수정: 2026-12-15 08:27 · 박건준
  /// 변수: home, privacy, terms, termsAge, accountDeletion, licenses
  /// 목적: 문서 주소(홈·개인정보처리방침·이용약관·계정 삭제 안내·자료 출처).
  static final home = Uri.parse(base);
  static final privacy = Uri.parse('$base/privacy');
  static final terms = Uri.parse('$base/terms');
  // 이용약관 제3조 이용 자격(만 14세). 가입 약관의 14세 줄 "보기"(15h)
  static final termsAge = Uri.parse('$base/terms#age');
  static final accountDeletion = Uri.parse('$base/account-deletion');
  static final licenses = Uri.parse('$base/licenses');

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 수정: 2026-12-14 00:45 · 박건준
  /// 변수: contactEmail
  /// 목적: 문의 메일 주소(westone 회사 도메인. 받은 메일은 운영 메일로
  ///       전달된다, 15c).
  static const contactEmail = 'westone251113@westonehq.com';

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 함수: open
  /// 목적: 문서를 앱 안 브라우저 탭(Android Custom Tabs)으로 연다. 안 되면
  ///       기본 브라우저로 연다.
  /// 인자: uri — 열 주소
  /// 반환: 열었으면 true
  static Future<bool> open(Uri uri) async {
    try {
      // → 외부 API: url_launcher(앱 안 브라우저 탭)
      if (await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) return true;
    } catch (_) {
      // 앱 안 탭을 못 쓰는 기기면 아래에서 브라우저로 연다
    }
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
