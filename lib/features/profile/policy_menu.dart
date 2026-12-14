import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../core/config/policy_links.dart';
import '../../core/data/user_repository.dart';
import '../../core/design/app_colors.dart';
import '../../core/widgets/app_artwork.dart';
import '../auth/signup_store.dart';
import 'contact_mail.dart';

/// 작성: 2026-12-09 19:14 · 박건준
/// 함수: researchAgreed
/// 목적: 사용자 문서 값에서 지금 버전 연구 보관 동의가 켜져 있는지 본다. 옛
///       버전 동의는 꺼진 것으로 본다(서버도 지금 버전만 보관한다).
/// 인자: data — `users/{uid}` 문서 값(없으면 null)
bool researchAgreed(Map<String, dynamic>? data) {
  final consents = data?['consents'];
  final research = consents is Map ? consents['research'] : null;
  return research is Map && research['agreed'] == true && research['version'] == consentVersions['research'];
}

/// 작성: 2026-12-09 19:14 · 박건준
/// 함수: appVersionLabel
/// 목적: 앱 버전 문구("1.0.0 (5)")를 만든다. 읽지 못하면 빈 글.
Future<String> appVersionLabel() async {
  try {
    // → 외부 API: package_info_plus(앱 버전)
    final info = await PackageInfo.fromPlatform();
    return '${info.version} (${info.buildNumber})';
  } catch (_) {
    return '';
  }
}

/// 작성: 2026-12-09 19:14 · 박건준
/// 수정: 2026-12-09 19:34 · 박건준
/// 클래스: PolicyMenu
/// 목적: 마이페이지 설정의 정책 메뉴. 개인정보처리방침·이용약관(웹 문서),
///       연구 보관 동의 켜고 끄기(로그인했을 때만), 오픈소스 라이선스(앱 이름·
///       버전·westone), 자료 출처(웹 문서), 문의하기(메일, 13단계).
/// 근거: 기획 — 14단계 지시 "마이페이지 설정", 13단계 "문의하기"
class PolicyMenu extends StatefulWidget {
  /// 작성: 2026-12-09 19:14 · 박건준
  /// 수정: 2026-12-09 19:34 · 박건준
  /// 함수: PolicyMenu
  /// 목적: 정책 메뉴를 만든다.
  /// 인자: uid — 로그인 사용자 id. null이면 연구 보관 줄을 숨긴다
  ///       openUrl — 웹 문서를 여는 함수
  ///       watchUser — 사용자 문서 구독(연구 보관 동의 상태)
  ///       saveResearch — 연구 보관 동의 저장
  ///       version — 앱 버전 문구 읽기
  ///       sendMail — 메일 앱 열기(문의하기)
  ///       device — 기기 모델·OS 읽기(문의하기)
  const PolicyMenu({super.key, required this.uid, this.openUrl = PolicyLinks.open, this.watchUser,
    this.saveResearch, this.version = appVersionLabel, this.sendMail = launchMail,
    this.device = deviceSummary});
  final String? uid;
  final UrlOpener openUrl, sendMail;
  final DeviceReader device;
  final Stream<Map<String, dynamic>?> Function(String uid)? watchUser;
  final Future<void> Function(String uid, bool agreed)? saveResearch;
  final Future<String> Function() version;

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 함수: createState
  /// 목적: `_PolicyMenuState`를 만든다.
  @override
  State<PolicyMenu> createState() => _PolicyMenuState();
}

/// 작성: 2026-12-09 19:14 · 박건준
/// 클래스: _PolicyMenuState
/// 목적: 사용자 문서를 구독하고 연구 보관 저장 중 상태를 둔다.
class _PolicyMenuState extends State<PolicyMenu> {
  /// 사용자 문서 구독. 로그인하지 않았으면 null
  late final Stream<Map<String, dynamic>?>? _user = widget.uid == null ? null
    : (widget.watchUser ?? _watch)(widget.uid!);

  /// 연구 보관 동의를 저장하는 중이면 true
  bool _saving = false;

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 함수: _watch
  /// 목적: 실제 사용자 문서를 구독한다.
  /// 인자: uid — 사용자 id
  static Stream<Map<String, dynamic>?> _watch(String uid) =>
    UserRepository().watch(uid).map((DocumentSnapshot<Map<String, dynamic>> s) => s.data());

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 함수: _message
  /// 목적: 화면 아래 짧은 안내를 띄운다.
  /// 인자: text — 안내 문구
  void _message(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 함수: _open
  /// 목적: 웹 문서를 연다. 열지 못하면 주소를 안내한다.
  /// 인자: uri — 문서 주소
  Future<void> _open(Uri uri) async {
    // → 로직 이동: PolicyLinks.open()
    if (!await widget.openUrl(uri)) _message('문서를 열지 못했어요. $uri 에서 볼 수 있어요.');
  }

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 함수: _toggleResearch
  /// 목적: 연구 보관 동의를 확인 창을 거쳐 켜거나 끈다. 끄면 서버가 보관된
  ///       대화를 지운다.
  /// 인자: agree — 켜려면 true
  Future<void> _toggleResearch(bool agree) async {
    final uid = widget.uid;
    if (uid == null || _saving) return;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.background,
      title: Text(agree ? '연구 보관에 동의할까요?' : '연구 보관 동의를 철회할까요?'),
      content: Text(agree
        ? '앞으로 끝난 대화를 이름·연락처·주소 같은 정보를 지운 상태로 따로 보관해 독서 대화 연구에 써요. '
          '위기 대응이 있었던 대화는 보관하지 않고, 3년 뒤 지워져요.'
        : '철회하면 지금까지 보관된 연구용 대화가 모두 지워지고, 앞으로는 보관하지 않아요. '
          '앱 기능은 그대로 쓸 수 있어요.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
        TextButton(key: const ValueKey('research-confirm'), onPressed: () => Navigator.pop(ctx, true),
          child: Text(agree ? '동의하기' : '철회하기')),
      ],
    ));
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      // → 로직 이동: UserRepository.saveResearchConsent()
      await (widget.saveResearch ?? (id, value) => UserRepository().saveResearchConsent(id, agreed: value,
          version: consentVersions['research']!))(uid, agree);
      _message(agree ? '연구 보관에 동의했어요.' : '동의를 철회했어요. 보관된 대화는 곧 지워져요.');
    } catch (_) {
      _message('저장하지 못했어요. 연결을 확인하고 다시 해 주세요.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 함수: _licenses
  /// 목적: 오픈소스 라이선스 화면(앱 이름·버전·westone)을 연다. 글꼴 OFL은
  ///       `main.dart`가 등록해 이 목록에 함께 나온다.
  Future<void> _licenses() async {
    final version = await widget.version();
    if (!mounted) return;
    showLicensePage(context: context, applicationName: '개굴책방', applicationVersion: version,
      applicationIcon: Padding(padding: const EdgeInsets.all(12), child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.asset(AppArtwork.appIcon, width: 56, height: 56, excludeFromSemantics: true))),
      applicationLegalese: '© 2026 westone(웨스톤) · 대표 박건준');
  }

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 수정: 2026-12-15 00:35 · 박건준
  /// 함수: _row
  /// 목적: 메뉴 한 줄을 그린다(마이페이지 설정 줄과 같은 모양).
  /// 인자: title — 메뉴 이름
  ///       icon — 앞 아이콘
  ///       onTap — 누를 때
  ///       trailing — 오른쪽 위젯. 없으면 화살표
  Widget _row(String title, IconData icon, VoidCallback? onTap, {Widget? trailing, Key? key}) => ListTile(
    key: key, contentPadding: EdgeInsets.zero, minLeadingWidth: 18, horizontalTitleGap: 10,
    leading: Icon(icon, size: 19, color: AppColors.black),
    title: Text(title, style: const TextStyle(fontSize: 12, color: AppColors.black)),
    trailing: trailing ?? const Icon(Icons.chevron_right, size: 16, color: AppColors.muted),
    onTap: onTap);

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 수정: 2026-12-09 19:34 · 박건준
  /// 함수: build
  /// 목적: 정책 메뉴 줄들을 그린다.
  @override
  Widget build(BuildContext context) {
    const divider = Divider(height: 1, color: Color(0xFFF0EBE1));
    return Column(children: [
      _row('개인정보처리방침', Icons.privacy_tip_outlined, () => _open(PolicyLinks.privacy),
        key: const ValueKey('policy-privacy')),
      divider,
      _row('이용약관', Icons.description_outlined, () => _open(PolicyLinks.terms), key: const ValueKey('policy-terms')),
      if (_user != null) ...[
        divider,
        StreamBuilder<Map<String, dynamic>?>(stream: _user, builder: (context, snapshot) {
          final on = researchAgreed(snapshot.data);
          final ready = snapshot.hasData || snapshot.connectionState == ConnectionState.active;
          return _row('연구 보관 동의', Icons.science_outlined,
            !ready || _saving ? null : () => _toggleResearch(!on),
            key: const ValueKey('policy-research'),
            trailing: Switch(key: const ValueKey('policy-research-switch'), value: on,
              activeTrackColor: AppColors.primary,
              onChanged: !ready || _saving ? null : (value) => _toggleResearch(value)));
        }),
      ],
      divider,
      _row('오픈소스 라이선스', Icons.article_outlined, _licenses, key: const ValueKey('policy-licenses')),
      divider,
      _row('자료 출처', Icons.menu_book_outlined, () => _open(PolicyLinks.licenses), key: const ValueKey('policy-sources')),
      divider,
      // → 로직 이동: openContactMail()
      _row('문의하기', Icons.mail_outline, () => openContactMail(context, version: widget.version,
        device: widget.device, send: widget.sendMail), key: const ValueKey('policy-contact')),
    ]);
  }
}
