import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'friendship_level.dart';
import '../auth/account_deletion.dart';
import 'policy_menu.dart';
import 'profile_photo.dart';
import 'profile_edit_page.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
import '../../core/widgets/app_artwork.dart';
import '../../core/widgets/app_bar_title.dart';

/// 작성: 2026-12-15 00:35 · 박건준
/// 변수: _levelEmphasis, _withdrawRed
/// 목적: 마이페이지에서만 쓰는 글자 모양(피그마 글자값 표 "마이페이지-1", 15g).
///       - _levelEmphasis: 안내 말풍선의 권수·다음 단계 이름(11 semibold 주색)
///       - _withdrawRed: "회원탈퇴" 글씨 `#FF0000`
// 말풍선 강조
const _levelEmphasis = TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary);
const _withdrawRed = Color(0xFFFF0000); // 회원탈퇴

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 19:14 · 박건준
/// 클래스: MyPage
/// 목적: 마이페이지 화면. 친밀도 카드(프로필 사진·닉네임·단계 막대),
///       통계(함께한 날·남긴 이야기·다 읽은 책), 설정(내 정보 수정·정책 메뉴·
///       로그아웃·회원탈퇴)을 보여 준다. 하단 탭은 `AppShell`이 그린다.
class MyPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:34 · 박건준
  /// 함수: MyPage
  /// 목적: 마이페이지를 만든다.
  /// 인자: onLogin — 로그아웃 상태에서 로그인 메뉴를 누르면 부른다
  ///       onLogout — 로그아웃할 때 부른다
  ///       onAllStories — "남긴 이야기" 통계를 누르면 부른다
  ///       onDeleteAccount — 탈퇴 처리 함수. null이면
  ///       `AccountDeletion.deleteCurrentAccount`
  ///       completedBooks — 다 읽은 책 수. 불러오기 전이면 null
  ///       reviewCount — 남긴 이야기 수. 불러오기 전이면 null
  ///       recordsError — 기록 읽기 오류 문구. 없으면 null
  ///       avatarAsset — 프로필 사진이 없을 때 보일 기본 그림 경로
  const MyPage({super.key, required this.onLogin, required this.onLogout,
    required this.onAllStories, this.onDeleteAccount, this.completedBooks,
    this.reviewCount, this.recordsError,
    this.avatarAsset = AppArtwork.profileFrog});
  final VoidCallback onAllStories;
  final Future<void> Function() onLogin, onLogout;
  final Future<void> Function()? onDeleteAccount;
  final int? completedBooks, reviewCount;
  final String? recordsError;
  final String avatarAsset;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 로그인 상태 구독을 가진 `_MyPageState`를 만든다.
  @override
  State<MyPage> createState() => _MyPageState();
}

/// 작성: 기존 개발팀
/// 클래스: _MyPageState
/// 목적: 로그인 사용자 정보를 구독하고 로그아웃·탈퇴 진행 상태를 관리한다.
class _MyPageState extends State<MyPage> {
  /// 사용자 정보 변경(닉네임 수정 포함) 구독
  late final Stream<User?> _users = FirebaseAuth.instance.userChanges();

  /// 로그아웃·탈퇴 처리 중이면 true. 메뉴를 막는다
  bool _busy = false;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _frog
  /// 목적: 기본 프로필 그림. 파일이 없으면 아이콘으로 대신한다.
  /// 인자: size — 그림 크기(논리 픽셀)
  Widget _frog(double size) => Image.asset(widget.avatarAsset, width: size, height: size,
    fit: BoxFit.contain, errorBuilder: (_, _, _) =>
      Icon(Icons.pets_outlined, size: size * .65, color: AppColors.sage));

  /// 작성: 기존 개발팀
  /// 함수: _message
  /// 목적: 화면 아래 짧은 안내를 띄운다.
  /// 인자: message — 안내 문구
  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// 작성: 기존 개발팀
  /// 함수: _editName
  /// 목적: 내 정보 수정 화면을 열고, 저장하고 돌아오면 안내를 띄운다.
  /// 인자: user — 로그인 사용자
  Future<void> _editName(User user) async {
    if (_busy) return;
    // → 로직 이동: ProfileEditPage()
    final saved = await Navigator.push<bool>(context, MaterialPageRoute<bool>(
      builder: (_) => ProfileEditPage(user: user, avatarAsset: widget.avatarAsset)));
    if (saved == true && mounted) _message('프로필을 수정했어요.');
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: _accountAction
  /// 목적: 로그아웃 또는 회원탈퇴를 확인 창을 거쳐 실행한다. 탈퇴는 끝날
  ///       때까지 닫을 수 없는 진행 창을 띄운다. 탈퇴는 서버가 하고, 끝나면
  ///       로그아웃되어 로그인 화면으로 돌아간다.
  /// 인자: delete — 탈퇴면 true, 로그아웃이면 false
  /// 반환: 없음. 결과는 화면 아래 안내로 알린다
  Future<void> _accountAction({required bool delete}) async {
    if (_busy) return;
    final action = delete
      ? (widget.onDeleteAccount ?? AccountDeletion.deleteCurrentAccount) : widget.onLogout;
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.background, title: Text(delete ? '회원 탈퇴' : '로그아웃'),
      content: Text(delete ? '등록한 책, 이야기 카드, 개굴이와 나눈 대화, 취향 정보를 모두 삭제하고 탈퇴할까요?\n\n삭제 후에는 복구할 수 없어요. 구글·카카오 계정 자체는 삭제되지 않고, 카카오로 가입했다면 개굴책방과의 연결이 끊겨요.\n본인 확인을 위해 다시 로그인할 수 있어요.'
        : '개굴책방에서 로그아웃할까요?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
        TextButton(onPressed: () => Navigator.pop(ctx, true),
          child: Text(delete ? '탈퇴하기' : '로그아웃',
            style: TextStyle(color: delete ? AppColors.danger : AppColors.ink))),
      ],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context, rootNavigator: true);
    final progress = delete ? DialogRoute<void>(context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(canPop: false,
        child: AlertDialog(content: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(color: AppColors.primary), SizedBox(height: 20),
          Text('본인 확인 및 탈퇴 처리 중이에요.\n앱을 닫지 말고 기다려 주세요.', textAlign: TextAlign.center),
        ])))) : null;
    if (progress != null) navigator.push<void>(progress);
    try {
      // → 로직 이동: AccountDeletion.deleteCurrentAccount() 또는 SocialAuth.signOut()
      await action();
      _message(delete ? '탈퇴가 완료되었어요.' : '로그아웃했어요.');
    } on AccountDeletionException catch (e) {
      _message(e.message);
    } on FirebaseAuthException catch (e) {
      _message(e.code == 'requires-recent-login' ? '다시 로그인한 뒤에 해 주세요.'
        : '처리하지 못했어요. 잠시 뒤에 다시 해 주세요.');
    } catch (_) {
      _message('처리하지 못했어요. 연결을 확인해 주세요.');
    } finally {
      if (progress != null && navigator.mounted && progress.isActive) {
        navigator.removeRoute(progress);
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _daysTogether
  /// 목적: 가입한 날부터 오늘까지 며칠째인지 센다(가입한 날이 1일째).
  /// 인자: user — 로그인 사용자. null이면 null
  /// 반환: 1 이상의 날 수. 가입 시각을 모르면 null
  int? _daysTogether(User? user) {
    final joined = user?.metadata.creationTime?.toLocal();
    if (joined == null) return null;
    final now = DateTime.now();
    // 달력 날짜로 비교해 자정을 넘기면 하루가 늘어난다.
    // 날짜만 UTC로 만들어 다른 기기의 서머타임 차이를 피한다.
    final days = DateTime.utc(now.year, now.month, now.day)
      .difference(DateTime.utc(joined.year, joined.month, joined.day)).inDays + 1;
    return days < 1 ? 1 : days;
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 16:14 · 박건준
  /// 함수: _relationshipCard
  /// 목적: 친밀도 카드(프로필 사진, 단계 이름, 닉네임 수정 단추, 단계 막대,
  ///       다음 단계까지 남은 권수 안내)를 그린다. 세로 값은 피그마
  ///       마이페이지-1(카드 위 125.5 기준): 사진 가운데 60, 점 줄 가운데
  ///       132.5, 단계 이름 기준선 162.3, 안내 상자 187.5~252.5(첫 줄 기준선
  ///       상자 위에서 29), 카드 높이 269(15k).
  /// 인자: user — 로그인 사용자. null이면 로그인 안내
  ///       name — 보여 줄 닉네임
  Widget _relationshipCard(User? user, String name) {
    final count = user == null ? null : widget.completedBooks;
    final ready = count != null;
    final level = FriendshipLevel.fromCount(count ?? 0);
    final label = user == null ? '첫 만남'
      : ready ? level.label
      : widget.recordsError != null ? '기록 확인 중' : '불러오는 중…';
    // 카드 349×269 r19.5, 테두리 `#BAB1A2`, 사진 동그라미 지름 61 `#E8DFCC`·
    // 테두리 `#7E6B64`, 안내 상자 309×65 r20 `#EBEFDE`(피그마 배치값 표
    // "마이페이지-1", 15g)
    return Container(padding: const EdgeInsets.fromLTRB(19.5, 22.5, 19.5, 15.5),
      decoration: BoxDecoration(color: AppColors.surface,
        borderRadius: AppShapes.panelRadius, border: Border.all(color: AppColors.shelfLine)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // 위: 프로필 사진과 단계 이름·닉네임
        Row(children: [
          Container(width: 61, height: 61, margin: const EdgeInsets.only(left: 3), padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.avatarFill,
              border: Border.all(color: AppColors.avatarLine)),
            child: ProfilePhoto(uid: user?.uid, size: 45,
              fallback: _frog(42))),
          const SizedBox(width: 19),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('개굴이와 나는', style: TextStyle(fontSize: 9, color: AppColors.grayLight)),
            const SizedBox(height: 6),
            Semantics(liveRegion: true, child: Text(label, key: const ValueKey('friendship-label'),
              style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600,
                color: AppColors.primary))),
            // 닉네임을 누르면 내 정보 수정으로 간다. 기준선이 단계 이름 아래
            // 25(피그마)라 누르는 자리는 위 7.2·아래 9.8로 둔다(15k)
            Semantics(button: user != null, label: user == null ? name : '닉네임 수정',
              child: InkWell(onTap: user == null || _busy ? null : () => _editName(user),
                borderRadius: BorderRadius.circular(6),
                child: Padding(padding: const EdgeInsets.only(top: 7.2, bottom: 9.8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.black))),
                    if (user != null) ...[
                      const SizedBox(width: 5), const Icon(Icons.edit_outlined, size: 14, color: AppColors.muted),
                    ],
                  ])))),
          ])),
        ]),
        const SizedBox(height: 22),
        _relationshipTrack(level, ready: ready || user == null),
        const SizedBox(height: 21.7),
        // 아래: 다음 단계 안내 말풍선
        Container(width: double.infinity, constraints: const BoxConstraints(minHeight: 65),
          // 309×65, 첫 줄 기준선이 상자 위에서 29(피그마 y 313·342)
          margin: const EdgeInsets.symmetric(horizontal: .5),
          padding: const EdgeInsets.fromLTRB(25.5, 16.6, 25.5, 11.4),
          decoration: BoxDecoration(color: AppColors.resultCard, borderRadius: BorderRadius.circular(20)),
          child: Text.rich(TextSpan(children: user == null
            ? const [TextSpan(text: '로그인하고 개굴이와 첫 독서를 시작해 봐!')]
            : !ready ? [TextSpan(text: widget.recordsError != null
                ? '책 기록을 불러오지 못했어요. 연결을 확인하고 다시 열어 주세요.'
                : '개굴이와 함께 읽은 책을 확인하고 있어.')]
            : level.nextThreshold == null
              ? const [TextSpan(text: '우리는 이제 베프!\n', style: _levelEmphasis),
                  TextSpan(text: '앞으로도 개굴이와 많은 이야기를 나눠 줘.')]
              : [const TextSpan(text: '책 '),
                  TextSpan(text: '${level.nextThreshold! - level.count}권', style: _levelEmphasis),
                  const TextSpan(text: ' 더 읽으면 '),
                  TextSpan(text: level.nextLabel!, style: _levelEmphasis),
                  // 첫 문장 뒤에서 줄을 바꾼다(피그마, 15k)
                  TextSpan(text: '${level.nextLabel == '절친' ? '이' : '가'} 돼!\n개굴이가 너를 더 잘 알게 될 거야.')]),
            style: const TextStyle(fontSize: 11, height: 1.55, color: AppColors.black))),
      ]));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 16:14 · 박건준
  /// 함수: _relationshipTrack
  /// 목적: 다섯 단계를 점과 막대로 그리고 지금 단계를 크게 표시한다. 글자가
  ///       커서 좁으면 가로로 스크롤한다. 점은 지름 18 `#E6E0D0`, 지금 단계는
  ///       24 주색, 막대 4 `#E6E0D0`(피그마 배치값 표 "마이페이지-1", 15g).
  /// 인자: level — 지금 친밀도 단계
  ///       ready — 책 수를 불러왔으면 true(아니면 단계를 표시하지 않는다)
  Widget _relationshipTrack(FriendshipLevel level, {required bool ready}) {
    // 단계 이름은 피그마 그대로 붙여 쓴다("친한사이", 15h)
    const labels = ['첫 만남', '알아가는', '친한사이', '절친', '베프'];
    return LayoutBuilder(builder: (context, bounds) {
      final width = math.max(bounds.maxWidth, MediaQuery.textScalerOf(context).scale(10) * 26);
      final cell = width / 5;
      final track = width - cell;
      final index = ready ? level.level - 1 : -1;
      return SingleChildScrollView(scrollDirection: Axis.horizontal,
        child: SizedBox(width: width, child: Column(children: [
          // 위: 단계 점과 진행 막대
          SizedBox(height: 30, child: Stack(alignment: Alignment.center, children: [
            Positioned(left: cell / 2, right: cell / 2, top: 13,
              child: Container(height: 4, color: AppColors.sand)),
            if (ready) Positioned(left: cell / 2, top: 13,
              child: AnimatedContainer(duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero : const Duration(milliseconds: 350),
                height: 4, width: track * level.position, color: AppColors.sage)),
            for (var i = 0; i < labels.length; i++)
              Positioned(left: cell / 2 + i * track / 4 - 14, top: 1,
                child: SizedBox(width: 28, height: 28, child: Center(child:
                  AnimatedContainer(duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero : const Duration(milliseconds: 250),
                    width: index == i ? 24 : 18, height: index == i ? 24 : 18,
                    decoration: BoxDecoration(shape: BoxShape.circle,
                      color: index == i ? AppColors.primary : index > i ? AppColors.sage : AppColors.sand))))),
          ])),
          // 단계 이름 기준선이 점 가운데 아래 29.8(피그마 258·287.8, 15k)
          const SizedBox(height: 5.3),
          // 아래: 단계 이름. 길게 누르면 필요한 권수를 보여 준다
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < labels.length; i++) Expanded(child: Tooltip(
              message: '${FriendshipLevel.names[i]} · ${FriendshipLevel.thresholds[i]}권부터',
              child: Semantics(label: '${FriendshipLevel.names[i]}, 완독 ${FriendshipLevel.thresholds[i]}권부터',
                selected: index == i, child: Text(labels[i], textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 9, height: 1.4,
                    fontWeight: index == i ? FontWeight.w600 : FontWeight.w500,
                    color: index == i ? AppColors.primary : AppColors.grayLight))))),
          ]),
        ])));
    });
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 16:14 · 박건준
  /// 함수: _stat
  /// 목적: 통계 한 칸(숫자·단위·이름)을 그린다.
  /// 인자: value — 숫자. 모르면 "—"
  ///       unit — 단위(일·장·권)
  ///       label — 칸 이름
  ///       onTap — 누르면 할 일. 없으면 눌리지 않는다
  Widget _stat(int? value, String unit, String label, {VoidCallback? onTap}) {
    final content = Padding(padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text.rich(TextSpan(children: [TextSpan(text: value == null ? '—' : '$value',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          if (value != null) TextSpan(text: unit, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))]),
          textAlign: TextAlign.center, style: const TextStyle(color: AppColors.black)),
        // 숫자·이름 기준선 사이 27.3(피그마 468.3·495.6, 15k)
        const SizedBox(height: 9),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: AppColors.black)),
      ]));
    return onTap == null ? content : InkWell(onTap: onTap,
      borderRadius: BorderRadius.circular(10), child: content);
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 16:35 · 박건준
  /// 함수: _stats
  /// 목적: 통계 세 칸을 가로로 그린다. 좁거나 글자가 크면 세로로 쌓는다.
  ///       349×102 r19.5, 테두리 `#BAB1A2`, 칸 사이 선 `#D8C8AF`(피그마 배치값
  ///       표 "마이페이지-1", 15g). 숫자 기준선은 카드 위에서 51.8, 이름
  ///       기준선 79.1, 칸 사이 선 31.5~71.5·x 147.5·259.5(15k).
  /// 인자: user — 로그인 사용자. null이면 숫자를 비운다
  Widget _stats(User? user) => Container(constraints: const BoxConstraints(minHeight: 102),
    // 테두리 1이 안쪽 여백에 더해진다(위 28.4·아래 17.6)
    padding: const EdgeInsets.fromLTRB(6, 27.4, 6, 16.6),
    decoration: BoxDecoration(color: AppColors.surface,
      borderRadius: AppShapes.panelRadius, border: Border.all(color: AppColors.shelfLine)),
    child: LayoutBuilder(builder: (context, bounds) {
      final items = [
        _stat(_daysTogether(user), '일', '함께한 날'),
        _stat(user == null ? null : widget.reviewCount, '장', '남긴 이야기',
          onTap: user == null ? null : widget.onAllStories),
        _stat(user == null ? null : widget.completedBooks, '권', '다 읽은 책'),
      ];
      if (bounds.maxWidth < 240 || MediaQuery.textScalerOf(context).scale(12) > 18) {
        return Column(children: [for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const Divider(color: AppColors.line, height: 20), items[i],
        ]]);
      }
      return Row(children: [for (var i = 0; i < items.length; i++) ...[
        // 선은 숫자 줄 높이(카드 위 51.5)로 4.9 올리고, 피그마 x 147.5·259.5에
        // 맞게 3 오른쪽으로 옮긴다(칸 글 위치는 그대로, 15k)
        if (i > 0) Transform.translate(offset: const Offset(3, -4.9),
          child: Container(width: 1, height: 40, color: const Color(0xFFD8C8AF))),
        Expanded(child: items[i]),
      ]]);
    }));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 09:46 · 박건준
  /// 함수: _setting
  /// 목적: 설정 메뉴 한 줄을 그린다. 줄 높이는 정책 메뉴 줄과 같은
  ///       `settingRowHeight`(구분선과 합쳐 피그마 줄 간격 58).
  /// 인자: title — 메뉴 이름
  ///       icon — 앞 아이콘
  ///       action — 누르면 할 일. null이면 눌리지 않는다
  ///       danger — 탈퇴처럼 위험한 동작이면 true(빨간색)
  ///       arrow — 다른 화면으로 가면 true(뒤에 화살표)
  Widget _setting(String title, IconData icon, VoidCallback? action, {bool danger = false, bool arrow = false}) =>
    ListTile(contentPadding: EdgeInsets.zero, minLeadingWidth: 18, horizontalTitleGap: 10,
      minTileHeight: settingRowHeight,
      leading: Icon(icon, size: 19, color: danger ? AppColors.danger : AppColors.black),
      title: Text(title, style: TextStyle(fontSize: 12, color: danger ? _withdrawRed : AppColors.black)),
      trailing: arrow ? const Icon(Icons.chevron_right, size: 16, color: AppColors.muted) : null,
      onTap: action);

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 16:14 · 박건준
  /// 함수: build
  /// 목적: 사용자 정보를 구독해 제목, 친밀도 카드, 통계, 설정 메뉴를 그린다.
  ///       정책 메뉴(`PolicyMenu`)는 로그인하지 않아도 보인다. 바탕은
  ///       Material로 칠해 설정 줄을 누를 때 물결이 보이게 한다(15g).
  @override
  Widget build(BuildContext context) => Material(color: AppColors.background, child: SafeArea(bottom: false,
    child: StreamBuilder<User?>(stream: _users, initialData: FirebaseAuth.instance.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;
        final storedName = user?.displayName?.trim() ?? '';
        final name = user == null ? '방문자' : storedName.isEmpty ? '독서 친구' : storedName;
        return Column(children: [
          // 제목 칸 64는 그대로 두고 글자만 피그마 높이로 올린다(15k)
          const SizedBox(height: 64, child: Center(child: AppBarTitle('마이페이지', toolbarHeight: 64))),
          Expanded(child: ListView(primary: false,
            padding: const EdgeInsets.fromLTRB(26.5, 8, 26.5, 28), children: [
              _relationshipCard(user, name),
              const SizedBox(height: 22),
              _stats(user),
              // "설정" 기준선은 통계 카드 아래 53.1, 첫 구분선은 그 아래 69.9
              // (피그마 518.5·571.6·641.5, 15k)
              const SizedBox(height: 42.4),
              const Text('설정', style: TextStyle(fontSize: 10, color: AppColors.black)),
              const SizedBox(height: 9.6),
              // 설정 메뉴: 로그아웃 상태면 로그인, 로그인 상태면 수정·정책·로그아웃·탈퇴
              if (user == null) ...[
                _setting('로그인', Icons.login, widget.onLogin),
                const Divider(height: 1, color: AppColors.settingLine),
                const PolicyMenu(uid: null),
              ] else ...[
                _setting('내 정보 수정', Icons.edit_outlined, _busy ? null : () => _editName(user), arrow: true),
                const Divider(height: 1, color: AppColors.settingLine),
                // → 로직 이동: PolicyMenu()
                PolicyMenu(key: ValueKey('policy-${user.uid}'), uid: user.uid),
                const Divider(height: 1, color: AppColors.settingLine),
                _setting('로그아웃', Icons.logout, _busy ? null : () => _accountAction(delete: false)),
                const Divider(height: 1, color: AppColors.settingLine),
                _setting('회원탈퇴', Icons.person_remove_outlined, _busy ? null : () => _accountAction(delete: true), danger: true),
              ],
              if (_busy) const Padding(padding: EdgeInsets.only(top: 12),
                child: Center(child: SizedBox(width: 20, height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary)))),
            ])),
        ]);
      },
    ),
  ));
}
