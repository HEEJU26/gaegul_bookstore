import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
import '../../core/widgets/app_artwork.dart';
import '../../core/widgets/book_cover.dart';
import '../archive/archive_book_style.dart';
import '../archive/archive_records.dart';

/// 작성: 2026-12-02 01:16 · 박건준
/// 함수: _s
/// 목적: 문서 필드가 문자열이면 돌려준다.
/// 인자: d — 문서 필드
///       k — 필드 이름
String _s(Map<String, dynamic> d, String k) => d[k] is String ? d[k] as String : '';

/// 작성: 2026-12-14 23:45 · 박건준
/// 변수: _menuGray, _cardAuthor, _talkInk, _changeInk
/// 목적: 홈에서만 쓰는 글자 색(피그마 글자값 표 "메인페이지", 15g).
///       - _menuGray: 도서 추천 버튼 부제 `#858585`
///       - _cardAuthor: 읽는 중 카드 저자 `#B8B8B8`
///       - _talkInk: "개굴이와 이야기하기" 글씨 `#3D3D3D`
///       - _changeInk: 읽는 중 카드 "책 등록" 작은 버튼 `#F5F5F5`
const _menuGray = Color(0xFF858585); // 도서 추천 부제
const _cardAuthor = Color(0xFFB8B8B8); // 읽는 중 카드 저자
const _talkInk = Color(0xFF3D3D3D); // 이야기하기 버튼 글씨
const _changeInk = Color(0xFFF5F5F5); // 책 등록 작은 버튼

/// 작성: 2026-12-02 01:16 · 박건준
/// 수정: 2026-12-08 23:50 · 박건준
/// 클래스: HomeDashboard
/// 목적: 서재에 책이 있을 때의 홈. 위에서 아래로
///       1. '개굴책방' 로고와 인사말("○○님, / 오늘도 함께 독서해요")
///       2. 지금 읽는 책 카드("읽는 중 · 이야기 N", 개굴이와 이야기하기)
///       3. 내 책장: 최근 읽은 책 3권 표지 + 화살표(빈 칸은 "+ 책 꽂기")
///       4. 도서 추천 버튼(누르면 큰 아래 시트)
///       기준 화면(360×740, 글자 배율 1.0)에서는 스크롤 없이 다 보인다. 더 작거나
///       글자가 크면 홈 전체가 바깥 스크롤 하나로 움직인다(트리 모양은 같다).
/// 근거: 기획 — 12c 결정 "홈(스크롤 없이 한 화면)", 피그마 수정안 4장 "홈"
///       (날짜·프로필 없음, 쪽수 진행 바 없음)
class HomeDashboard extends StatelessWidget {
  /// 작성: 2026-12-02 01:16 · 박건준
  /// 수정: 2026-12-08 23:50 · 박건준
  /// 함수: HomeDashboard
  /// 목적: 홈을 만든다.
  /// 인자: name — 닉네임(비면 "독서 친구")
  ///       current — 지금 읽는 책
  ///       books — 서재 책 전체
  ///       talks — 책별 마지막 대화 시각(`archiveLastTalks`)
  ///       stories — 지금 읽는 책의 이야기 수(`SessionRepository.storyCount`).
  ///       아직 모르면 null
  ///       onTalk — "개굴이와 이야기하기"
  ///       onRegister — 책 등록("책 등록"·"+ 책 꽂기")
  ///       onBook — 표지를 누르면 책 문서 id로 부른다
  ///       onArchive — 내 책장 화살표(기록 보관소)
  ///       onRecommend — 도서 추천 버튼
  const HomeDashboard({super.key, required this.name, required this.current,
    required this.books, required this.talks, this.stories,
    required this.onTalk, required this.onRegister, required this.onBook, required this.onArchive,
    required this.onRecommend});
  final String name;
  final QueryDocumentSnapshot<Map<String, dynamic>> current;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> books;
  final Map<String, DateTime> talks;
  final int? stories;
  final VoidCallback onTalk, onRegister, onArchive, onRecommend;
  final ValueChanged<String> onBook;

  /// 작성: 2026-12-02 01:16 · 박건준
  /// 수정: 2026-12-14 23:45 · 박건준
  /// 함수: build
  /// 목적: 네 덩어리를 세로로 놓고, 화면보다 길면 바깥 스크롤 하나로 감싼다.
  @override
  Widget build(BuildContext context) {
    final nickname = name.trim().isEmpty ? '독서 친구' : name.trim();
    final recent = archiveSortRecentRead(books, id: (b) => b.id, data: (b) => b.data(), talks: talks).take(3).toList();
    return LayoutBuilder(builder: (context, bounds) => SingleChildScrollView(
      key: const ValueKey('home-scroll'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      child: ConstrainedBox(constraints: BoxConstraints(minHeight: math.max(0.0, bounds.maxHeight - 26)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // 1. 로고와 인사말(닉네임만 굵게)
          const Text('개굴책방', style: TextStyle(fontSize: 20, height: 1.4,
            fontWeight: FontWeight.w600, color: AppColors.primary)),
          const SizedBox(height: 18),
          // 닉네임만 20 굵게, 나머지는 18 medium(피그마 글자값 표 "메인페이지")
          Text.rich(TextSpan(children: [
            TextSpan(text: nickname, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const TextSpan(text: '님,\n오늘도 함께 독서해요'),
          ]), style: const TextStyle(fontSize: 18, height: 1.45, fontWeight: FontWeight.w500, color: AppColors.black)),
          const SizedBox(height: 22),
          // 2. 지금 읽는 책(개굴이 머리 그림은 카드 위로 인사말 옆에 걸친다)
          HomeCurrentBook(book: current, stories: stories, onOpen: onTalk, onRegister: onRegister),
          const SizedBox(height: 22),
          // 3. 내 책장(오른쪽은 화살표만)
          Row(children: [
            const Expanded(child: Text('내 책장', style: TextStyle(fontSize: 18,
              fontWeight: FontWeight.w500, color: AppColors.black))),
            IconButton(key: const ValueKey('home-shelf-all'), onPressed: onArchive,
              tooltip: '내 책장 전체 보기', icon: const Icon(Icons.chevron_right, color: AppColors.black),
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40), padding: EdgeInsets.zero,
              style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap)),
          ]),
          const SizedBox(height: 8),
          _shelf(recent),
          const SizedBox(height: 22),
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
  /// 수정: 2026-12-08 23:50 · 박건준
  /// 함수: _cover
  /// 목적: 표지 한 권(그림자). 누르면 책 상세로 간다.
  /// 인자: book — 서재 책
  ///       width — 표지 너비
  Widget _cover(QueryDocumentSnapshot<Map<String, dynamic>> book, double width) {
    final data = book.data();
    return Semantics(label: '${_s(data, 'title')} 책 상세 열기', button: true, child: InkWell(
      key: ValueKey('home-shelf-book-${book.id}'), onTap: () => onBook(book.id),
      child: ExcludeSemantics(child: DecoratedBox(
        decoration: const BoxDecoration(boxShadow: AppShapes.bookShadow),
        child: ArchiveBookCover(title: _s(data, 'title'), url: _s(data, 'cover'), width: width,
          showTitle: true, color: archiveBookColor(bookId: book.id, reviewId: _s(data, 'reviewId')))))));
  }

  /// 작성: 2026-12-02 01:16 · 박건준
  /// 수정: 2026-12-14 23:45 · 박건준
  /// 함수: _addSlot
  /// 목적: 빈 칸("+ 책 꽂기", 흰 바탕·회색 테두리). 누르면 책 등록으로 간다.
  /// 인자: width — 표지 너비
  ///       index — 칸 순번
  Widget _addSlot(double width, int index) => Semantics(label: '책 꽂기', button: true, child: Material(
    key: ValueKey('home-shelf-add-$index'), color: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4),
      side: const BorderSide(color: AppColors.cardBorder)),
    child: InkWell(onTap: onRegister, borderRadius: BorderRadius.circular(4), child: ExcludeSemantics(
      child: SizedBox(width: width, height: width * 1.43, child: const Center(child: Text('+ 책 꽂기',
        textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500,
          color: AppColors.primary))))))));

  /// 작성: 2026-12-02 01:16 · 박건준
  /// 수정: 2026-12-14 23:45 · 박건준
  /// 함수: _recommendButton
  /// 목적: 도서 추천 버튼 한 줄(작은 개굴이 + "도서 추천 · 취향 저격 · 오늘의
  ///       메뉴" + ›). 테두리 없이 그림자로 띄운다.
  /// 근거: 기획 — 피그마 수정안 4장 "도서 추천 버튼은 테두리 대신 그림자"
  Widget _recommendButton() => Semantics(button: true, label: '도서 추천 열기, 취향 저격과 오늘의 메뉴',
    child: DecoratedBox(decoration: const BoxDecoration(borderRadius: AppShapes.r15, boxShadow: AppShapes.softShadow),
      child: Material(color: Colors.white, borderRadius: AppShapes.r15, clipBehavior: Clip.antiAlias,
      child: InkWell(key: const ValueKey('home-recommend-button'), onTap: onRecommend, child: ExcludeSemantics(
        child: Padding(padding: const EdgeInsets.fromLTRB(14, 9, 10, 9), child: Row(children: [
          Image.asset('assets/images/best.png', width: 36, height: 36, fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => const Icon(Icons.menu_book, color: AppColors.primary)),
          const SizedBox(width: 12),
          const Expanded(child: Text.rich(TextSpan(children: [
            TextSpan(text: '도서 추천', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.black)),
            TextSpan(text: '  취향 저격 · 오늘의 메뉴', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500,
              color: _menuGray)),
          ]), style: TextStyle(fontSize: 15), maxLines: 2)),
          const Icon(Icons.chevron_right, color: AppColors.black),
        ])))))));
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-08 23:50 · 박건준
/// 클래스: HomeCurrentBook
/// 목적: 홈의 지금 읽는 책 카드. 표지·상태 칩("읽는 중 · 이야기 N")·제목·저자,
///       책 등록 버튼, "개굴이와 이야기하기" 버튼을 보여 준다. 오른쪽 위에
///       개굴이 머리 그림이 카드 밖으로 걸친다. 쪽수 진행 바는 없다.
/// 근거: 기획 — 피그마 수정안 4장 "홈"·9장(책갈피를 뺐으므로 쪽수 대신 이야기 수)
class HomeCurrentBook extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-08 23:50 · 박건준
  /// 함수: HomeCurrentBook
  /// 목적: 카드를 만든다.
  /// 인자: book — 보여 줄 서재 책 문서
  ///       stories — 이야기 수. 모르면 null(칩에 상태만 쓴다)
  ///       onOpen — "개굴이와 이야기하기"를 누르면 부른다
  ///       onRegister — "책 등록"을 누르면 부른다
  const HomeCurrentBook({super.key, required this.book, this.stories, required this.onOpen,
    required this.onRegister});
  final QueryDocumentSnapshot<Map<String, dynamic>> book;
  final int? stories;
  final VoidCallback onOpen, onRegister;

  /// 작성: 2026-12-08 23:50 · 박건준
  /// 함수: status
  /// 목적: 상태 칩 문구. 읽는 중이면 "읽는 중", 다 읽었으면 "다 읽음"이고
  ///       이야기 수를 알면 " · 이야기 N"을 붙인다.
  /// 인자: data — 서재 책 문서 필드
  ///       stories — 이야기 수(모르면 null)
  /// 반환: 칩 문구
  static String status(Map<String, dynamic> data, int? stories) {
    final state = data['status'] == 'completed' ? '다 읽음' : '읽는 중';
    return stories == null ? state : '$state · 이야기 $stories';
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 23:45 · 박건준
  /// 함수: build
  /// 목적: 초록 카드(반경 20)를 그리고 개굴이 그림을 카드 뒤에 두어 머리만
  ///       카드 위로 보이게 한다.
  @override
  Widget build(BuildContext context) {
    final data = book.data();
    return Stack(
      // 머리 그림은 카드 위쪽 바깥(인사말 오른쪽 빈자리)에 걸친다
      clipBehavior: Clip.none,
      children: [
        // 개굴이(피그마 4배 그림). 카드 뒤에 두어 머리만 카드 위로 보인다
        Positioned(top: -46, right: 20, child: ExcludeSemantics(child: Image.asset(
            AppArtwork.homeCardFrog, width: 72, height: 88,
            fit: BoxFit.contain, alignment: Alignment.topCenter, filterQuality: FilterQuality.medium))),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          decoration: BoxDecoration(color: AppColors.primary, borderRadius: AppShapes.r20,
              boxShadow: const [BoxShadow(color: Color(0x14566B3F), blurRadius: 10, offset: Offset(0, 4))]),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // 표지, 상태 칩·책 등록 버튼, 제목, 저자
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              BookCover(title: _s(data, 'title'), url: _s(data, 'cover'), width: 66),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Align(alignment: Alignment.centerLeft,
                      child: Container(key: const ValueKey('home-book-status'),
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(color: AppColors.sage, borderRadius: AppShapes.r50),
                          child: Text(status(data, stories), maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10, height: 1.2,
                                  fontWeight: FontWeight.w600, color: Colors.white))))),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(onPressed: onRegister,
                      style: OutlinedButton.styleFrom(foregroundColor: _changeInk,
                          side: const BorderSide(color: Color(0xFFB8C3A4), width: 0.8),
                          minimumSize: const Size(0, 28),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: const StadiumBorder()),
                      icon: const Icon(Icons.add, size: 12),
                      label: const Text('책 등록', style: TextStyle(fontSize: 8, height: 1.2,
                          fontWeight: FontWeight.w500))),
                ]),
                const SizedBox(height: 8),
                Text(_s(data, 'title'), maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w600, color: Colors.white)),
                const SizedBox(height: 4),
                Text(_s(data, 'author'), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _cardAuthor, fontSize: 10, height: 1.3,
                        fontWeight: FontWeight.w500)),
              ])),
            ]),
            const SizedBox(height: 14),
            // 개굴이와 이야기하기 버튼(가운데 글, 오른쪽 화살표)
            SizedBox(width: double.infinity, child: FilledButton(
              key: const ValueKey('home-talk'), onPressed: onOpen,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFAF7E5),
                  foregroundColor: _talkInk, elevation: 0, minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: const StadiumBorder(), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              child: const Row(children: [
                SizedBox(width: 18),
                Expanded(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.chat_bubble_outline, size: 15), SizedBox(width: 7),
                  Flexible(child: Text('개굴이와 이야기하기', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                ])),
                Icon(Icons.chevron_right, size: 18),
              ]),
            )),
          ]),
        ),
      ],
    );
  }
}
