import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'friendship_level.dart';
import '../auth/account_deletion.dart';
import 'profile_photo.dart';
import 'profile_edit_page.dart';

const _paper = Color(0xFFF8F5EE);
const _ink = Color(0xFF493D2D);
const _green = Color(0xFF566B3F);
const _line = Color(0xFFE5DCCB);
const _muted = Color(0xFF927F64);
const _sage = Color(0xFF96A77B);
const _danger = Color(0xFFE34B40);

class MyBookStory {
  const MyBookStory({required this.title, this.coverUrl, this.onTap});
  final String title;
  final String? coverUrl;
  final VoidCallback? onTap;
}

/// 하단 메뉴는 기존 LibraryShell이 담당합니다.
class MyPage extends StatefulWidget {
  const MyPage({super.key, required this.onBack, required this.onLogin,
    required this.onLogout, required this.onAllStories, this.onRecommendations,
    this.onDeleteAccount, this.friendship, this.stories = const [],
    this.readingMinutes, this.completedBooks, this.reviewCount,
    this.storiesLoading = false, this.recommendationsLoading = false,
    this.recordsError, this.avatarAsset = 'assets/images/frog_reading.png'});
  final VoidCallback onBack, onAllStories;
  final VoidCallback? onRecommendations;
  final Future<void> Function() onLogin, onLogout;
  // 기존에 계정+데이터 삭제 처리가 연결된 경우에만 전달합니다.
  final Future<void> Function()? onDeleteAccount;
  final double? friendship;
  final List<MyBookStory> stories;
  final int? readingMinutes, completedBooks, reviewCount;
  final bool storiesLoading, recommendationsLoading;
  final String? recordsError;
  final String avatarAsset;
  @override
  State<MyPage> createState() => _MyPageState();
}

class _MyPageState extends State<MyPage> {
  late final Stream<User?> _users = FirebaseAuth.instance.userChanges();
  bool _busy = false;

  Widget _frog(double size) => Image.asset(widget.avatarAsset, width: size, height: size,
    fit: BoxFit.contain, errorBuilder: (_, _, _) =>
      Icon(Icons.pets_outlined, size: size * .65, color: _sage));

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editName(User user) async {
    if (_busy) return;
    final saved = await Navigator.push<bool>(context, MaterialPageRoute<bool>(
      builder: (_) => ProfileEditPage(user: user, avatarAsset: widget.avatarAsset)));
    if (saved == true && mounted) _message('프로필을 수정했어요.');
  }

  Future<void> _accountAction({required bool delete}) async {
    if (_busy) return;
    final action = delete
      ? (widget.onDeleteAccount ?? AccountDeletion.deleteCurrentAccount) : widget.onLogout;
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: _paper, title: Text(delete ? '회원 탈퇴' : '로그아웃'),
      content: Text(delete ? '등록한 책, 독후감·대화·형광펜 표시, 취향 정보를 삭제하고 탈퇴할까요?\n\n삭제 후에는 복구할 수 없어요. 구글 계정 자체는 삭제되지 않아요.\n다른 기기에서는 앱을 닫아 주세요.'
        : '개굴책방에서 로그아웃할까요?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
        TextButton(onPressed: () => Navigator.pop(ctx, true),
          child: Text(delete ? '탈퇴하기' : '로그아웃',
            style: TextStyle(color: delete ? _danger : _ink))),
      ],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context, rootNavigator: true);
    final progress = delete ? DialogRoute<void>(context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(canPop: false,
        child: AlertDialog(content: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(color: _sage), SizedBox(height: 20),
          Text('본인 확인 및 탈퇴 처리 중이에요.\n앱을 닫지 말고 기다려 주세요.', textAlign: TextAlign.center),
        ])))) : null;
    if (progress != null) navigator.push<void>(progress);
    try {
      await action();
      _message(delete ? '탈퇴가 완료되었어요.' : '로그아웃했어요.');
    } on AccountDeletionException catch (e) {
      _message(e.message);
    } on FirebaseAuthException catch (e) {
      _message(e.code == 'requires-recent-login' ? '다시 로그인한 후 시도해 주세요.'
        : '처리하지 못했어요. 잠시 후 다시 시도해 주세요.');
    } catch (_) {
      _message('처리하지 못했어요. 연결을 확인해 주세요.');
    } finally {
      if (progress != null && navigator.mounted && progress.isActive) {
        navigator.removeRoute(progress);
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  int? _daysTogether(User? user) {
    final joined = user?.metadata.creationTime?.toLocal();
    if (joined == null) return null;
    final now = DateTime.now();
    // Compare calendar dates, so crossing midnight counts as a new day.
    // UTC date-only values avoid daylight-saving offsets on other devices.
    final days = DateTime.utc(now.year, now.month, now.day)
      .difference(DateTime.utc(joined.year, joined.month, joined.day)).inDays + 1;
    return days < 1 ? 1 : days;
  }

  Widget _relationshipCard(User? user, String name) {
    final count = user == null ? null : widget.completedBooks;
    final ready = count != null;
    final level = FriendshipLevel.fromCount(count ?? 0);
    final label = user == null ? '첫 만남'
      : ready ? level.label
      : widget.recordsError != null ? '기록 확인 중' : '불러오는 중…';
    return Container(padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
      decoration: BoxDecoration(color: const Color(0xFFFFFEFA),
        borderRadius: BorderRadius.circular(24), border: Border.all(color: _line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 72, height: 72, padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFEAEAD8),
              border: Border.all(color: const Color(0xFFC6C6AA), width: 1.2)),
            child: ProfilePhoto(uid: user?.uid, size: 56, photoUrl: user?.photoURL,
              fallback: _frog(56))),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('개굴이와 나는', style: TextStyle(fontSize: 12, color: _muted)),
            const SizedBox(height: 6),
            Semantics(liveRegion: true, child: Text(label, key: const ValueKey('friendship-label'),
              style: const TextStyle(fontSize: 24, height: 1.2, color: _green))),
            const SizedBox(height: 3),
            Semantics(button: user != null, label: user == null ? name : '닉네임 수정',
              child: InkWell(onTap: user == null || _busy ? null : () => _editName(user),
                borderRadius: BorderRadius.circular(6),
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _ink))),
                    if (user != null) ...[
                      const SizedBox(width: 5), const Icon(Icons.edit_outlined, size: 14, color: _muted),
                    ],
                  ])))),
          ])),
        ]),
        const SizedBox(height: 14),
        _relationshipTrack(level, ready: ready || user == null),
        const SizedBox(height: 13),
        Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: const Color(0xFFEEF3E7), borderRadius: BorderRadius.circular(12)),
          child: Text.rich(TextSpan(children: user == null
            ? const [TextSpan(text: '로그인하고 개굴이와 첫 독서를 시작해 봐!')]
            : !ready ? [TextSpan(text: widget.recordsError != null
                ? '책 기록을 불러오지 못했어. 연결을 확인하고 다시 열어 줘.'
                : '개굴이와 함께 읽은 책을 확인하고 있어.')]
            : level.nextThreshold == null
              ? const [TextSpan(text: '우리는 이제 베프! ', style: TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: '앞으로도 개굴이와 많은 이야기를 나눠 줘.')]
              : [const TextSpan(text: '책 '),
                  TextSpan(text: '${level.nextThreshold! - level.count}권', style: const TextStyle(fontWeight: FontWeight.w700)),
                  const TextSpan(text: ' 더 읽으면 '),
                  TextSpan(text: level.nextLabel!, style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: '${level.nextLabel == '절친' ? '이' : '가'} 돼! 개굴이가 너를 더 잘 알게 될 거야.')]),
            style: const TextStyle(fontSize: 12, height: 1.55, color: _green))),
      ]));
  }

  Widget _relationshipTrack(FriendshipLevel level, {required bool ready}) {
    const labels = ['첫 만남', '알아가는', '친한 사이', '절친', '베프'];
    return LayoutBuilder(builder: (context, bounds) {
      final width = math.max(bounds.maxWidth, MediaQuery.textScalerOf(context).scale(10) * 26);
      final cell = width / 5;
      final track = width - cell;
      final index = ready ? level.level - 1 : -1;
      return SingleChildScrollView(scrollDirection: Axis.horizontal,
        child: SizedBox(width: width, child: Column(children: [
          SizedBox(height: 30, child: Stack(alignment: Alignment.center, children: [
            Positioned(left: cell / 2, right: cell / 2, top: 13,
              child: Container(height: 4, color: const Color(0xFFE5E0CF))),
            if (ready) Positioned(left: cell / 2, top: 13,
              child: AnimatedContainer(duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero : const Duration(milliseconds: 350),
                height: 4, width: track * level.position, color: _sage)),
            for (var i = 0; i < labels.length; i++)
              Positioned(left: cell / 2 + i * track / 4 - 14, top: 1,
                child: SizedBox(width: 28, height: 28, child: Center(child:
                  AnimatedContainer(duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero : const Duration(milliseconds: 250),
                    width: index == i ? 28 : 15, height: index == i ? 28 : 15,
                    decoration: BoxDecoration(shape: BoxShape.circle,
                      color: index == i ? _green : index > i ? _sage : const Color(0xFFE5E0CF),
                      border: index == i ? Border.all(color: const Color(0xFFE1E8D6), width: 4) : null))))),
          ])),
          const SizedBox(height: 4),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < labels.length; i++) Expanded(child: Tooltip(
              message: '${FriendshipLevel.names[i]} · ${FriendshipLevel.thresholds[i]}권부터',
              child: Semantics(label: '${FriendshipLevel.names[i]}, 완독 ${FriendshipLevel.thresholds[i]}권부터',
                selected: index == i, child: Text(labels[i], textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, height: 1.4,
                    fontWeight: index == i ? FontWeight.w700 : FontWeight.normal,
                    color: index == i ? _green : _muted))))),
          ]),
        ])));
    });
  }

  Widget _stat(int? value, String unit, String label, {VoidCallback? onTap}) {
    final content = Padding(padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text.rich(TextSpan(children: [TextSpan(text: value == null ? '—' : '$value',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          if (value != null) TextSpan(text: unit, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))]),
          textAlign: TextAlign.center, style: const TextStyle(color: _ink)),
        const SizedBox(height: 4),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: _muted)),
      ]));
    return onTap == null ? content : InkWell(onTap: onTap,
      borderRadius: BorderRadius.circular(10), child: content);
  }

  Widget _stats(User? user) => Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 15),
    decoration: BoxDecoration(color: const Color(0xFFFFFEFA),
      borderRadius: BorderRadius.circular(20), border: Border.all(color: _line)),
    child: LayoutBuilder(builder: (context, bounds) {
      final items = [
        _stat(_daysTogether(user), '일', '함께한 날'),
        _stat(user == null ? null : widget.reviewCount, '장', '남긴 이야기',
          onTap: user == null ? null : widget.onAllStories),
        _stat(user == null ? null : widget.completedBooks, '권', '다 읽은 책'),
      ];
      if (bounds.maxWidth < 240 || MediaQuery.textScalerOf(context).scale(12) > 18) {
        return Column(children: [for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const Divider(color: _line, height: 20), items[i],
        ]]);
      }
      return Row(children: [for (var i = 0; i < items.length; i++) ...[
        if (i > 0) Container(width: 1, height: 40, color: const Color(0xFFF0EBE1)),
        Expanded(child: items[i]),
      ]]);
    }));

  Widget _setting(String title, IconData icon, VoidCallback? action, {bool danger = false, bool arrow = false}) =>
    ListTile(contentPadding: EdgeInsets.zero, minLeadingWidth: 18, horizontalTitleGap: 10,
      leading: Icon(icon, size: 19, color: danger ? _danger : _ink),
      title: Text(title, style: TextStyle(fontSize: 13, color: danger ? _danger : _ink)),
      trailing: arrow ? const Icon(Icons.chevron_right, size: 16, color: _muted) : null,
      onTap: action);

  @override
  Widget build(BuildContext context) => ColoredBox(color: _paper, child: SafeArea(bottom: false,
    child: StreamBuilder<User?>(stream: _users, initialData: FirebaseAuth.instance.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;
        final storedName = user?.displayName?.trim() ?? '';
        final name = user == null ? '방문자' : storedName.isEmpty ? '독서 친구' : storedName;
        return Column(children: [
          const SizedBox(height: 64, child: Center(child: Text('마이페이지',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink)))),
          Expanded(child: ListView(primary: false,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28), children: [
              _relationshipCard(user, name),
              const SizedBox(height: 12),
              _stats(user),
              const SizedBox(height: 20),
              const Text('설정', style: TextStyle(fontSize: 12, color: _muted)),
              const SizedBox(height: 4),
              if (user == null) _setting('로그인', Icons.login, widget.onLogin)
              else ...[
                _setting('내 정보 수정', Icons.edit_outlined, _busy ? null : () => _editName(user), arrow: true),
                const Divider(height: 1, color: Color(0xFFF0EBE1)),
                _setting('로그아웃', Icons.logout, _busy ? null : () => _accountAction(delete: false)),
                const Divider(height: 1, color: Color(0xFFF0EBE1)),
                _setting('회원탈퇴', Icons.person_remove_outlined, _busy ? null : () => _accountAction(delete: true), danger: true),
              ],
              if (_busy) const Padding(padding: EdgeInsets.only(top: 12),
                child: Center(child: SizedBox(width: 20, height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: _sage)))),
            ])),
        ]);
      },
    ),
  ));
}
