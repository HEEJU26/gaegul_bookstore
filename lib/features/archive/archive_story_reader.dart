import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../story/story_card.dart';
import '../../core/design/story_card_style.dart';
import 'archive_records.dart';
import '../conversation/reading_pages.dart';
import '../story/story_details.dart';
import '../story/story_highlight.dart';
import '../../core/design/app_colors.dart';
import '../library/shelf_repository.dart';
import '../story/book_card_page.dart';
import '../story/book_card_repository.dart';
import '../story/daily_card_page.dart';
import '../story/daily_entry_repository.dart';
import '../../core/widgets/app_back_button.dart';
import '../../core/widgets/app_bar_title.dart';

/// 작성: 기존 개발팀
/// 클래스: ArchiveReaderAction
/// 목적: 읽기 화면이 닫히며 돌려주는 다음 동작(`talk`: 이 책으로 이야기하기).
enum ArchiveReaderAction { talk }

/// 작성: 기존 개발팀
/// 클래스: ArchiveStoryReader
/// 목적: 기록 보관소에서 책 하나의 이야기 카드를 한 장씩 넘겨 보는 화면.
///       서재·이야기를 다시 구독해, 열려 있는 동안 바뀐 기록을 반영한다.
class ArchiveStoryReader extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: ArchiveStoryReader
  /// 목적: 읽기 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       initialGroup — 연 이야기 묶음
  const ArchiveStoryReader({super.key, required this.uid, required this.initialGroup});
  final String uid;
  final ArchiveStoryGroup initialGroup;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 구독을 가진 `_ArchiveStoryReaderState`를 만든다.
  @override State<ArchiveStoryReader> createState() => _ArchiveStoryReaderState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 16:22 · 박건준
/// 클래스: _ArchiveStoryReaderState
/// 목적: `users/{uid}`의 `books`, `reviews` 구독을 관리하고 연 묶음을 다시
///       찾는다.
class _ArchiveStoryReaderState extends State<ArchiveStoryReader> {
  /// 다시 불러올 때마다 늘려 구독 위젯을 새로 만든다
  int _reload = 0;

  /// 서재 책·이야기 실시간 구독
  late Stream<QuerySnapshot<Map<String, dynamic>>> _books, _reviews;

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 처음 만들 때 구독을 시작한다.
  @override void initState() { super.initState(); _subscribe(); }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _subscribe
  /// 목적: `users/{uid}/books`, `reviews` 구독을 만든다.
  void _subscribe() {
    _books = ShelfRepository().books(widget.uid).snapshots();
    _reviews = DailyEntryRepository().entries(widget.uid).snapshots();
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 16:10 · 박건준
  /// 함수: _message
  /// 목적: 안내만 있는 화면(로그인 필요·오류·삭제됨)을 그린다.
  /// 인자: text — 안내 문구
  ///       retry — 다시 불러오기 버튼을 두면 true
  Widget _message(String text, {bool retry = false}) => Scaffold(backgroundColor: AppColors.background,
    appBar: AppBar(backgroundColor: AppColors.background, leading: appBackButton(context),
      title: const AppBarTitle('나의 이야기')),
    body: Center(child: Padding(padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.ink, height: 1.7)),
        if (retry) TextButton(onPressed: () => setState(() { _reload++; _subscribe(); }),
          child: const Text('다시 불러오기')),
      ]))));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:25 · 박건준
  /// 함수: build
  /// 목적: 두 구독을 받아 묶음을 다시 만들고, 연 묶음을 열쇠로 찾는다. 열쇠가
  ///       바뀌었으면 같은 이야기를 가진 묶음을 찾는다.
  @override Widget build(BuildContext context) {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return _message('로그인하면 이야기를 볼 수 있어요.');
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(key: ValueKey('books-$_reload'),
      stream: _books, builder: (context, books) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(key: ValueKey('reviews-$_reload'),
        stream: _reviews, builder: (context, reviews) {
          if (books.hasError || reviews.hasError) {
            return _message(
            '이야기를 불러오지 못했어요.\n${ReadingApi.error(books.error ?? reviews.error!)}', retry: true);
          }
          if (!books.hasData || !reviews.hasData) {
            return const Scaffold(backgroundColor: AppColors.background,
            body: Center(child: CircularProgressIndicator(color: AppColors.primary)));
          }
          final groups = groupArchiveStories(
            books: books.data!.docs.map((d) => ArchiveDocument(d.id, d.data())).toList(),
            reviews: reviews.data!.docs.where((d) => d.data()['status'] == 'ready')
              .map((d) => ArchiveDocument(d.id, dailyEntryAsStory(d.data()))).toList());
          ArchiveStoryGroup? group;
          for (final candidate in groups) {
            if (candidate.key == widget.initialGroup.key) { group = candidate; break; }
          }
          if (group == null) {
            final oldIds = widget.initialGroup.stories.map((s) => s.id).toSet();
            for (final candidate in groups) {
              if (candidate.stories.any((s) => oldIds.contains(s.id))) { group = candidate; break; }
            }
          }
          if (group == null) return _message('이 기록은 지워졌거나 더 볼 수 없어요.');
          // → 로직 이동: _StoryPager()
          return _StoryPager(uid: widget.uid, group: group,
            initialId: widget.initialGroup.representative.id);
        }));
  }
}

/// 작성: 기존 개발팀
/// 클래스: _StoryPager
/// 목적: 이야기 카드 넘기기 화면. 장 번호 칩, 카드 페이지, 이전·다음 버튼과
///       점, "이 책으로 개굴이랑 이야기하기" 버튼을 그린다.
class _StoryPager extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: _StoryPager
  /// 목적: 넘기기 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       group — 이야기 묶음
  ///       initialId — 처음 보일 이야기 id
  const _StoryPager({required this.uid, required this.group, required this.initialId});
  final String uid, initialId;
  final ArchiveStoryGroup group;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 페이지 위치를 가진 `_StoryPagerState`를 만든다.
  @override State<_StoryPager> createState() => _StoryPagerState();
}

/// 작성: 기존 개발팀
/// 클래스: _StoryPagerState
/// 목적: 지금 보는 장과 페이지 제어기를 관리한다.
class _StoryPagerState extends State<_StoryPager> {
  /// 지금 보는 장 순번
  late int _index;

  /// 카드 페이지 제어기
  late final PageController _pages;

  /// 작성: 기존 개발팀
  /// 함수: _current
  /// 목적: 지금 보는 이야기 문서.
  ArchiveDocument get _current => widget.group.stories[_index];

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 처음 보일 이야기 장으로 페이지를 맞춘다.
  @override void initState() {
    super.initState();
    _index = math.max(0, widget.group.stories.indexWhere((s) => s.id == widget.initialId));
    _pages = PageController(initialPage: _index);
  }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 페이지 제어기를 정리한다.
  @override void dispose() { _pages.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 함수: didUpdateWidget
  /// 목적: 묶음이 바뀌어도 보던 이야기를 계속 보이게 장 순번을 맞춘다.
  /// 인자: old — 이전 위젯
  @override void didUpdateWidget(covariant _StoryPager old) {
    super.didUpdateWidget(old);
    final oldId = old.group.stories[_index.clamp(0, old.group.stories.length - 1).toInt()].id;
    final newIndex = widget.group.stories.indexWhere((s) => s.id == oldId);
    final next = newIndex < 0 ? _index.clamp(0, widget.group.stories.length - 1).toInt() : newIndex;
    if (_index != next) {
      _index = next;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients) _pages.jumpToPage(_index);
      });
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _select
  /// 목적: 장으로 넘긴다. 움직임 줄이기 설정이면 바로 넘긴다.
  /// 인자: index — 장 순번
  void _select(int index) {
    if (index < 0 || index >= widget.group.stories.length || !_pages.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(index, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 04:00 · 박건준
  /// 함수: _edit
  /// 목적: 지금 보는 이야기를 나의 이야기(하루 카드) 화면에서 연다. 거기서
  ///       [이야기 저장하기]를 누르면 이 목록으로 돌아온다(15d).
  void _edit() {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return;
    // → 로직 이동: DailyCardPage()
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DailyCardPage(
      uid: widget.uid, entryId: _current.id, coverUrl: widget.group.cover, returnOnSave: true)));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 04:15 · 박건준
  /// 함수: build
  /// 목적: 제목·장 수, 장 칩, 카드 페이지, 이전·다음, 아래 버튼을 그린다. 글자가
  ///       크면 전체를 스크롤한다.
  @override Widget build(BuildContext context) {
    final group = widget.group;
    final count = group.stories.length;
    return Scaffold(backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, elevation: 0,
        leading: IconButton(tooltip: '기록 보관소로', onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.chevron_left, color: AppColors.ink)),
        actions: [
          // 이 책의 다 읽은 이야기(책 카드)가 있으면 바로 열 수 있다
          if (group.book != null) StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: BookCardRepository().card(widget.uid, bookKeyOf(group.book!.id, group.book!.data['bookId'])).snapshots(),
            builder: (context, card) => card.data?.data()?['status'] != 'ready' ? const SizedBox()
              : IconButton(key: const ValueKey('archive-open-book-card'), tooltip: '다 읽은 이야기',
                // → 로직 이동: BookCardPage()
                onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => BookCardPage(
                  uid: widget.uid, bookKey: card.data!.id, bookId: group.book!.id, coverUrl: group.cover,
                  returnOnSave: true))),
                icon: const Icon(Icons.auto_stories_outlined, color: AppColors.primary))),
          IconButton(tooltip: '이야기 보기·고치기', onPressed: _edit,
            icon: const Icon(Icons.edit_note, color: AppColors.primary))]),
      body: SafeArea(top: false, bottom: false, child: LayoutBuilder(builder: (context, bounds) {
        final scale = (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(1.0, 1.7).toDouble();
        final height = math.max(bounds.maxHeight, 490.0 * scale);
        return SingleChildScrollView(child: SizedBox(height: height,
          child: Column(children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 26), child: Text(group.title,
              textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 19, height: 1.4, fontWeight: FontWeight.w700, color: AppColors.ink))),
            const SizedBox(height: 7),
            Text('이야기 $count장 · 기록한 순서', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 12),
            // 장 번호 칩
            SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(children: [for (var i = 0; i < count; i++) Padding(padding: const EdgeInsets.only(right: 7),
                child: ChoiceChip(label: Text('${i + 1}번째', style: TextStyle(fontSize: 12,
                  color: i == _index ? Colors.white : AppColors.ink)), selected: i == _index,
                  onSelected: (_) => _select(i), showCheckmark: false,
                  selectedColor: AppColors.primary, backgroundColor: AppColors.surface,
                  side: BorderSide(color: i == _index ? AppColors.primary : AppColors.line), shape: const StadiumBorder(),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap))])),
            const SizedBox(height: 8),
            // 카드 페이지
            Expanded(child: PageView.builder(controller: _pages, itemCount: count,
              onPageChanged: (index) => setState(() =>
                _index = index.clamp(0, widget.group.stories.length - 1).toInt()),
              itemBuilder: (context, index) => _card(group.stories[index], index))),
            // 이전·다음 버튼과 점
            Padding(padding: const EdgeInsets.fromLTRB(22, 7, 22, 16), child: Row(children: [
              _arrow(Icons.chevron_left, '이전 이야기', _index == 0 ? null : () => _select(_index - 1)),
              Expanded(child: Column(children: [
                _dots(count), const SizedBox(height: 7),
                Text('${_index + 1} / $count', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ])),
              _arrow(Icons.chevron_right, '다음 이야기', _index == count - 1 ? null : () => _select(_index + 1)),
            ])),
          ]),
        ));
      })),
      bottomNavigationBar: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
        // → 로직 이동: ArchiveDashboard._openGroup()(이야기하기로 돌아가기) 또는
        // ReviewWorkspace()
        child: FilledButton(onPressed: group.book == null ? _edit
          : () => Navigator.pop(context, ArchiveReaderAction.talk),
          style: FilledButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white,
            minimumSize: const Size(0, 50), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            shape: const StadiumBorder()),
          child: Text(group.book == null ? '이야기 열기' : '이 책으로 개굴이랑 이야기하기',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))))),
    );
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _arrow
  /// 목적: 이전·다음 동그란 버튼을 그린다.
  /// 인자: icon — 아이콘
  ///       label — 설명
  ///       action — 누르면 할 일. null이면 막힌다
  Widget _arrow(IconData icon, String label, VoidCallback? action) => IconButton(
    onPressed: action, tooltip: label,
    style: IconButton.styleFrom(backgroundColor: AppColors.surface, foregroundColor: AppColors.ink,
      disabledForegroundColor: const Color(0xFFDDD6C8), side: const BorderSide(color: AppColors.line), shape: const CircleBorder()),
    icon: Icon(icon, size: 24));

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _dots
  /// 목적: 지금 장 주변 최대 7개의 점을 그린다(지금 장은 길게).
  /// 인자: count — 전체 장 수
  Widget _dots(int count) {
    final visible = math.min(count, 7);
    final start = (_index - 3).clamp(0, count - visible).toInt();
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = start; i < start + visible; i++)
      AnimatedContainer(duration: const Duration(milliseconds: 180),
        width: i == _index ? 20 : 7, height: 7, margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(color: i == _index ? AppColors.primary : const Color(0xFFD6CDB9), borderRadius: BorderRadius.circular(5))),
    ]);
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 01:46 · 박건준
  /// 함수: _card
  /// 목적: 이야기 한 장을 이야기 카드로 그린다. 본문이 없으면 마지막 사용자
  ///       말을 본문으로 쓴다.
  /// 인자: story — 이야기 문서
  ///       index — 장 순번
  Widget _card(ArchiveDocument story, int index) {
    final group = widget.group;
    final storedBody = story.text('body');
    final body = storedBody.trim().isNotEmpty ? storedBody : archiveUserWords(story);
    return SingleChildScrollView(key: PageStorageKey('archive-story-${story.id}'),
      // 하루 카드 화면과 같은 카드 폭(종이 353, 15g)
      padding: const EdgeInsets.fromLTRB(13.5, 0, 13.5, 12),
      child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 375),
        child: StoryCard(bookTitle: group.title, author: group.author,
          body: body, storyId: story.id, coverUrl: group.cover,
          cardCaption: '${index + 1}번째 이야기 카드',
          details: StoryDetails.read(story.data['storyDetails']),
          style: StoryCardStyle.read(story.data['storyStyle']),
          highlights: StoryHighlight.read(story.data['highlights'], storedBody)))));
  }
}
