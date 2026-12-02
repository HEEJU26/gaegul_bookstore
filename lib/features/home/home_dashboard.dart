import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
import '../../core/widgets/book_cover.dart';
import '../archive/archive_book_style.dart';
import '../archive/archive_records.dart';

/// 작성: 2026-12-02 01:16 · 박건준
/// 함수: _s
/// 목적: 문서 필드가 문자열이면 돌려준다.
/// 인자: d — 문서 필드
///       k — 필드 이름
String _s(Map<String, dynamic> d, String k) => d[k] is String ? d[k] as String : '';

/// 작성: 2026-12-02 01:16 · 박건준
/// 클래스: HomeDashboard
/// 목적: 서재에 책이 있을 때의 홈. 위에서 아래로
///       1. 날짜·인사말·프로필
///       2. 지금 읽는 책 카드(개굴이랑 이야기하기)
///       3. 내 책장: 최근 읽은 책 3권 표지 + "전체 보기 ›"(빈 칸은 "+ 책 꽂기")
///       4. 도서 추천 버튼(누르면 큰 아래 시트)
///       기준 화면(360×740, 글자 배율 1.0)에서는 스크롤 없이 다 보인다. 더 작거나
///       글자가 크면 홈 전체가 바깥 스크롤 하나로 움직인다(트리 모양은 같다).
/// 근거: 기획 — 12c 결정 "홈(스크롤 없이 한 화면)"
class HomeDashboard extends StatelessWidget {
  /// 작성: 2026-12-02 01:16 · 박건준
  /// 함수: HomeDashboard
  /// 목적: 홈을 만든다.
  /// 인자: name — 닉네임(비면 "독서 친구")
  ///       today — 오늘 날짜
  ///       current — 지금 읽는 책
  ///       books — 서재 책 전체
  ///       talks — 책별 마지막 대화 시각(`archiveLastTalks`)
  ///       avatar — 프로필 사진 자리
  ///       onProfile — 프로필을 누르면 부른다
  ///       onTalk — "개굴이랑 이야기하기"
  ///       onRegister — 책 등록("책 등록"·"+ 책 꽂기")
  ///       onBook — 표지를 누르면 책 문서 id로 부른다
  ///       onArchive — "전체 보기 ›"(기록 보관소)
  ///       onRecommend — 도서 추천 버튼
  const HomeDashboard({super.key, required this.name, required this.today, required this.current,
    required this.books, required this.talks, required this.avatar, required this.onProfile,
    required this.onTalk, required this.onRegister, required this.onBook, required this.onArchive,
    required this.onRecommend});
  final String name;
  final DateTime today;
  final QueryDocumentSnapshot<Map<String, dynamic>> current;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> books;
  final Map<String, DateTime> talks;
  final Widget avatar;
  final VoidCallback onProfile, onTalk, onRegister, onArchive, onRecommend;
  final ValueChanged<String> onBook;

  /// 작성: 2026-12-02 01:16 · 박건준
  /// 함수: build
  /// 목적: 네 덩어리를 세로로 놓고, 화면보다 길면 바깥 스크롤 하나로 감싼다.
  @override
  Widget build(BuildContext context) {
    final nickname = name.trim().isEmpty ? '독서 친구' : name.trim();
    final recent = archiveSortRecentRead(books, id: (b) => b.id, data: (b) => b.data(), talks: talks).take(3).toList();
    return LayoutBuilder(builder: (context, bounds) => SingleChildScrollView(
      key: const ValueKey('home-scroll'),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: ConstrainedBox(constraints: BoxConstraints(minHeight: math.max(0.0, bounds.maxHeight - 28)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // 1. 날짜·인사말과 프로필 사진(누르면 마이페이지)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${today.month}월 ${today.day}일 · 개굴책방',
                style: const TextStyle(fontSize: 10, height: 1.4, color: AppColors.ink)),
              const SizedBox(height: 4),
              Text('$nickname님,\n오늘은 어떤 이야기를 나눌까?',
                style: const TextStyle(fontSize: 19, height: 1.35, color: AppColors.ink)),
            ])),
            const SizedBox(width: 12),
            Semantics(label: '마이페이지 열기', button: true, child: InkWell(
              onTap: onProfile, customBorder: const CircleBorder(),
              child: Padding(padding: const EdgeInsets.all(4), child: Container(
                width: 40, height: 40, padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: const Color(0xFFE9E6D1), shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFDCD5BF))),
                child: avatar)))),
          ]),
          // 2. 지금 읽는 책
          HomeCurrentBook(book: current, onOpen: onTalk, onRegister: onRegister),
          // 3. 내 책장
          Row(children: [
            const Expanded(child: Text('내 책장', style: TextStyle(fontSize: 16,
              fontWeight: FontWeight.w700, color: AppColors.ink))),
            TextButton(key: const ValueKey('home-shelf-all'), onPressed: onArchive,
              style: TextButton.styleFrom(foregroundColor: AppColors.primary,
                minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              child: const Text('전체 보기 ›', style: TextStyle(fontSize: 12))),
          ]),
          const SizedBox(height: 4),
          _shelf(recent),
          const SizedBox(height: 14),
          // 4. 도서 추천
          _recommendButton(),
        ]))));
  }

  /// 작성: 2026-12-02 01:16 · 박건준
  /// 함수: _shelf
  /// 목적: 최근 읽은 책 3권 표지를 같은 너비로 가로에 놓는다(가로 스크롤 없음).
  ///       표지가 없으면 색 표지에 제목을 쓰고, 책이 1~2권이면 빈 칸은
  ///       "+ 책 꽂기"다.
  /// 인자: recent — 최근 읽은 책(최대 3권)
  Widget _shelf(List<QueryDocumentSnapshot<Map<String, dynamic>>> recent) => LayoutBuilder(builder: (context, bounds) {
    const gap = 12.0;
    final slot = (bounds.maxWidth - gap * 2) / 3;
    // 표지 너비는 칸 너비와 84 중 작은 값(높이는 너비의 1.43배)
    final width = math.min(slot, 84.0);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) const SizedBox(width: gap),
        SizedBox(width: slot, child: Center(child: i < recent.length ? _cover(recent[i], width) : _addSlot(width, i))),
      ],
    ]);
  });

  /// 작성: 2026-12-02 01:16 · 박건준
  /// 함수: _cover
  /// 목적: 표지 한 권. 누르면 책 상세로 간다.
  /// 인자: book — 서재 책
  ///       width — 표지 너비
  Widget _cover(QueryDocumentSnapshot<Map<String, dynamic>> book, double width) {
    final data = book.data();
    return Semantics(label: '${_s(data, 'title')} 책 상세 열기', button: true, child: InkWell(
      key: ValueKey('home-shelf-book-${book.id}'), onTap: () => onBook(book.id),
      child: ExcludeSemantics(child: ArchiveBookCover(title: _s(data, 'title'), url: _s(data, 'cover'), width: width,
        showTitle: true, color: archiveBookColor(bookId: book.id, reviewId: _s(data, 'reviewId'))))));
  }

  /// 작성: 2026-12-02 01:16 · 박건준
  /// 함수: _addSlot
  /// 목적: 빈 칸("+ 책 꽂기"). 누르면 책 등록으로 간다.
  /// 인자: width — 표지 너비
  ///       index — 칸 순번
  Widget _addSlot(double width, int index) => Semantics(label: '책 꽂기', button: true, child: Material(
    key: ValueKey('home-shelf-add-$index'), color: AppColors.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6),
      side: const BorderSide(color: AppColors.line, width: 1.2)),
    child: InkWell(onTap: onRegister, borderRadius: BorderRadius.circular(6), child: ExcludeSemantics(
      child: SizedBox(width: width, height: width * 1.43, child: const Center(child: Text('+ 책 꽂기',
        textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.primary))))))));

  /// 작성: 2026-12-02 01:16 · 박건준
  /// 함수: _recommendButton
  /// 목적: 도서 추천 버튼 한 줄(작은 개굴이 + "도서 추천 · 취향 저격, 오늘의 메뉴" + ›).
  Widget _recommendButton() => Semantics(button: true, label: '도서 추천 열기, 취향 저격과 오늘의 메뉴',
    child: Material(color: AppColors.surface, shape: RoundedRectangleBorder(borderRadius: AppShapes.radiusCard,
      side: const BorderSide(color: AppColors.line)), clipBehavior: Clip.antiAlias,
      child: InkWell(key: const ValueKey('home-recommend-button'), onTap: onRecommend, child: ExcludeSemantics(
        child: Padding(padding: const EdgeInsets.fromLTRB(12, 9, 10, 9), child: Row(children: [
          Image.asset('assets/images/best.png', width: 38, height: 38, fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(Icons.menu_book, color: AppColors.primary)),
          const SizedBox(width: 10),
          const Expanded(child: Text.rich(TextSpan(children: [
            TextSpan(text: '도서 추천', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
            TextSpan(text: ' · 취향 저격, 오늘의 메뉴', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]), style: TextStyle(fontSize: 15), maxLines: 2)),
          const Icon(Icons.chevron_right, color: AppColors.muted),
        ]))))));
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-02 01:16 · 박건준
/// 클래스: HomeCurrentBook
/// 목적: 홈의 지금 읽는 책 카드. 표지·상태(읽는 중 N일째)·제목·저자, 책 등록
///       버튼, "개굴이랑 이야기하기" 버튼을 보여 준다. 위에 개굴이 머리 그림이
///       걸쳐 있다. 12c에서 `reading_hub.dart`의 `_CurrentBook`을 옮겼다.
class HomeCurrentBook extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 01:16 · 박건준
  /// 함수: HomeCurrentBook
  /// 목적: 카드를 만든다.
  /// 인자: book — 보여 줄 서재 책 문서
  ///       onOpen — "개굴이랑 이야기하기"를 누르면 부른다
  ///       onRegister — "책 등록"을 누르면 부른다
  const HomeCurrentBook({super.key, required this.book, required this.onOpen, required this.onRegister});
  final QueryDocumentSnapshot<Map<String, dynamic>> book;
  final VoidCallback onOpen, onRegister;

  /// 작성: 기존 개발팀
  /// 함수: _status
  /// 목적: 책 상태 문구를 만든다. 다 읽었으면 "다 읽은 책", 읽는 중이면 등록한
  ///       날을 1일째로 센 "읽는 중 · N일째".
  /// 인자: data — 서재 책 문서 필드
  /// 반환: 상태 문구. 등록 시각을 모르면 "읽는 중"
  String _status(Map<String, dynamic> data) {
    if (data['status'] == 'completed') return '다 읽은 책';
    final registered = data['registeredAt'];
    if (registered is! Timestamp) return '읽는 중';
    final start = registered.toDate().toLocal();
    final now = DateTime.now();
    final elapsed = DateTime(now.year, now.month, now.day)
        .difference(DateTime(start.year, start.month, start.day)).inDays;
    final days = elapsed < 0 ? 1 : elapsed + 1;
    return '읽는 중 · $days일째';
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 01:16 · 박건준
  /// 함수: build
  /// 목적: 개굴이 머리 그림과 초록 카드를 겹쳐 그린다(홈 한 화면에 맞춰 위아래
  ///       여백을 조금 줄였다).
  @override
  Widget build(BuildContext context) {
    final data = book.data();
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: Stack(
      // 머리 그림 자리를 위에 남겨 위쪽 인사말을 가리지 않게 한다
      clipBehavior: Clip.none,
      children: [
        Positioned(top: 0, right: 24, child: ExcludeSemantics(child: Image.asset(
            'assets/images/frog_peek.png', width: 80, height: 42,
            fit: BoxFit.contain, alignment: Alignment.bottomCenter))),
        Padding(padding: const EdgeInsets.only(top: 40), child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(26),
              boxShadow: const [BoxShadow(color: Color(0x14566B3F), blurRadius: 10, offset: Offset(0, 4))]),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // 표지, 상태·책 등록 버튼, 제목, 저자
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              BookCover(title: _s(data, 'title'), url: _s(data, 'cover'), width: 60),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Align(alignment: Alignment.centerLeft,
                      child: Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(color: AppColors.sage, borderRadius: AppShapes.radiusSmall),
                          child: Text(_status(data), maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10, height: 1.2,
                                  fontWeight: FontWeight.w600, color: Colors.white))))),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(onPressed: onRegister,
                      style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFAF7E5),
                          side: const BorderSide(color: Color(0xFFB8C3A4), width: 0.8),
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: const StadiumBorder()),
                      icon: const Icon(Icons.add, size: 12),
                      label: const Text('책 등록', style: TextStyle(fontSize: 10, height: 1.2))),
                ]),
                const SizedBox(height: 7),
                Text(_s(data, 'title'), maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, height: 1.2, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 5),
                Text(_s(data, 'author'), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFE8EDD8), fontSize: 11, height: 1.3)),
              ])),
            ]),
            const SizedBox(height: 10),
            // 개굴이랑 이야기하기 버튼
            SizedBox(width: double.infinity, child: FilledButton(
              key: const ValueKey('home-talk'), onPressed: onOpen,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFAF7E5),
                  foregroundColor: AppColors.primary, elevation: 0, minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: const StadiumBorder(), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.chat_bubble_outline, size: 15), SizedBox(width: 7),
                Flexible(child: Text('개굴이랑 이야기하기', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
              ]),
            )),
          ]),
        )),
      ],
    ));
  }
}
