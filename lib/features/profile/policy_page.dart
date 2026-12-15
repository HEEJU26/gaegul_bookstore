import 'package:flutter/material.dart';
import '../../core/config/policy_links.dart';
import '../../core/design/app_colors.dart';
import '../../core/widgets/app_artwork.dart';
import '../../core/widgets/app_back_button.dart';
import '../../core/widgets/app_bar_title.dart';
import 'policy_menu.dart';

/// 작성: 2026-12-15 09:46 · 박건준
/// 클래스: PolicyPage
/// 목적: "약관 및 정책" 화면. 개인정보처리방침·이용약관·자료 출처(웹 문서)와
///       오픈소스 라이선스(앱 이름·버전·westone)를 고르고, 맨 아래에 앱 버전과
///       저작권 글을 둔다. 마이페이지 탭 안에서 밀려 들어와 하단 탭이 보인다.
/// 근거: 기획 — 15i 대표 결정(2026-12-15) "정책 네 줄을 한 줄로 묶기"
class PolicyPage extends StatefulWidget {
  /// 작성: 2026-12-15 09:46 · 박건준
  /// 함수: PolicyPage
  /// 목적: 약관 및 정책 화면을 만든다.
  /// 인자: openUrl — 웹 문서를 여는 함수
  ///       version — 앱 버전 문구 읽기
  const PolicyPage({super.key, this.openUrl = PolicyLinks.open, this.version = appVersionLabel});
  final UrlOpener openUrl;
  final Future<String> Function() version;

  /// 작성: 2026-12-15 09:46 · 박건준
  /// 함수: createState
  /// 목적: `_PolicyPageState`를 만든다.
  @override
  State<PolicyPage> createState() => _PolicyPageState();
}

/// 작성: 2026-12-15 09:46 · 박건준
/// 클래스: _PolicyPageState
/// 목적: 앱 버전 문구를 한 번 읽어 두고 문서·라이선스 화면을 연다.
class _PolicyPageState extends State<PolicyPage> {
  /// 앱 버전 문구(맨 아래 글과 라이선스 화면에 쓴다)
  late final Future<String> _version = widget.version();

  /// 작성: 2026-12-15 09:46 · 박건준
  /// 함수: _open
  /// 목적: 웹 문서를 연다. 열지 못하면 주소를 안내한다(14단계 문구 그대로).
  /// 인자: uri — 문서 주소
  Future<void> _open(Uri uri) async {
    // → 로직 이동: PolicyLinks.open()
    if (!await widget.openUrl(uri) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('문서를 열지 못했어요. $uri 에서 볼 수 있어요.')));
    }
  }

  /// 작성: 2026-12-15 09:46 · 박건준
  /// 함수: _licenses
  /// 목적: 오픈소스 라이선스 화면(앱 이름·버전·westone)을 연다. 글꼴 OFL은
  ///       `main.dart`가 등록해 이 목록에 함께 나온다.
  Future<void> _licenses() async {
    final version = await _version;
    if (!mounted) return;
    showLicensePage(context: context, applicationName: '개굴책방', applicationVersion: version,
      applicationIcon: Padding(padding: const EdgeInsets.all(12), child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.asset(AppArtwork.appIcon, width: 56, height: 56, excludeFromSemantics: true))),
      applicationLegalese: '© 2026 westone(웨스톤) · 대표 박건준');
  }

  /// 작성: 2026-12-15 09:46 · 박건준
  /// 수정: 2026-12-15 16:10 · 박건준
  /// 함수: build
  /// 목적: 앱 바(<·제목), 네 줄(마이페이지 설정 줄과 같은 모양·간격), 맨 아래
  ///       버전·저작권 글(11 `#898989`)을 그린다.
  @override
  Widget build(BuildContext context) {
    const divider = Divider(height: 1, color: AppColors.settingLine);
    const footStyle = TextStyle(fontSize: 11, color: AppColors.skip);
    return Scaffold(backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, elevation: 0,
        centerTitle: true, leading: appBackButton(context),
        title: const AppBarTitle('약관 및 정책')),
      body: Column(children: [
        Expanded(child: ListView(primary: false, padding: const EdgeInsets.fromLTRB(26.5, 8, 26.5, 28), children: [
          policyRow('개인정보처리방침', Icons.privacy_tip_outlined, () => _open(PolicyLinks.privacy),
            key: const ValueKey('policy-privacy')),
          divider,
          policyRow('이용약관', Icons.description_outlined, () => _open(PolicyLinks.terms),
            key: const ValueKey('policy-terms')),
          divider,
          policyRow('오픈소스 라이선스', Icons.article_outlined, _licenses, key: const ValueKey('policy-licenses')),
          divider,
          policyRow('자료 출처', Icons.menu_book_outlined, () => _open(PolicyLinks.licenses),
            key: const ValueKey('policy-sources')),
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), child: FutureBuilder<String>(future: _version,
          builder: (context, snapshot) => Column(mainAxisSize: MainAxisSize.min, children: [
            Text(snapshot.data?.isNotEmpty == true ? '버전 ${snapshot.data}' : '버전',
              key: const ValueKey('policy-version'), textAlign: TextAlign.center, style: footStyle),
            const SizedBox(height: 4),
            const Text('© 2026 westone', textAlign: TextAlign.center, style: footStyle),
          ]))),
      ]));
  }
}
