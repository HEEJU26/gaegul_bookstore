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

const _paper = Color(0xFFF8F5ED);
const _ink = Color(0xFF493D2D);
const _green = Color(0xFF566B3F);
const _line = Color(0xFFE3DACA);
enum ArchiveReaderAction { talk }

class ArchiveStoryReader extends StatefulWidget {
  const ArchiveStoryReader({super.key, required this.uid, required this.initialGroup});
  final String uid;
  final ArchiveStoryGroup initialGroup;
  @override State<ArchiveStoryReader> createState() => _ArchiveStoryReaderState();
}
class _ArchiveStoryReaderState extends State<ArchiveStoryReader> {
  int _reload = 0;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _books, _reviews;
  @override void initState() { super.initState(); _subscribe(); }
  void _subscribe() {
    final root = FirebaseFirestore.instance.collection('readingUsers').doc(widget.uid);
    _books = root.collection('books').snapshots();
    _reviews = root.collection('reviews').snapshots();
  }
  Widget _message(String text, {bool retry = false}) => Scaffold(backgroundColor: _paper,
    appBar: AppBar(backgroundColor: _paper, title: const Text('나의 이야기')),
    body: Center(child: Padding(padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(text, textAlign: TextAlign.center, style: const TextStyle(color: _ink, height: 1.7)),
        if (retry) TextButton(onPressed: () => setState(() { _reload++; _subscribe(); }),
          child: const Text('다시 불러오기')),
      ]))));
  @override Widget build(BuildContext context) {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return _message('로그인 후 이야기를 확인해 주세요.');
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(key: ValueKey('books-$_reload'),
      stream: _books, builder: (context, books) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(key: ValueKey('reviews-$_reload'),
        stream: _reviews, builder: (context, reviews) {
          if (books.hasError || reviews.hasError) {
            return _message(
            '이야기를 불러오지 못했어요.\n${ReadingApi.error(books.error ?? reviews.error!)}', retry: true);
          }
          if (!books.hasData || !reviews.hasData) {
            return const Scaffold(backgroundColor: _paper,
            body: Center(child: CircularProgressIndicator(color: _green)));
          }
          final groups = groupArchiveStories(
            books: books.data!.docs.map((d) => ArchiveDocument(d.id, d.data())).toList(),
            reviews: reviews.data!.docs.map((d) => ArchiveDocument(d.id, d.data())).toList());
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
          if (group == null) return _message('이 기록은 삭제되었거나 더 이상 볼 수 없어요.');
          return _StoryPager(uid: widget.uid, group: group,
            initialId: widget.initialGroup.representative.id);
        }));
  }
}

class _StoryPager extends StatefulWidget {
  const _StoryPager({required this.uid, required this.group, required this.initialId});
  final String uid, initialId;
  final ArchiveStoryGroup group;
  @override State<_StoryPager> createState() => _StoryPagerState();
}
class _StoryPagerState extends State<_StoryPager> {
  late int _index;
  late final PageController _pages;
  ArchiveDocument get _current => widget.group.stories[_index];
  @override void initState() {
    super.initState();
    _index = math.max(0, widget.group.stories.indexWhere((s) => s.id == widget.initialId));
    _pages = PageController(initialPage: _index);
  }
  @override void dispose() { _pages.dispose(); super.dispose(); }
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
  void _select(int index) {
    if (index < 0 || index >= widget.group.stories.length || !_pages.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(index, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
  }
  void _edit() {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return;
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ReviewWorkspace(
      uid: widget.uid, reviewId: _current.id, initialCoverUrl: widget.group.cover, bookId: widget.group.book?.id)));
  }
  @override Widget build(BuildContext context) {
    final group = widget.group;
    final count = group.stories.length;
    return Scaffold(backgroundColor: _paper,
      appBar: AppBar(backgroundColor: _paper, surfaceTintColor: Colors.transparent, elevation: 0,
        leading: IconButton(tooltip: '기록 보관소로', onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.chevron_left, color: _ink)),
        actions: [IconButton(tooltip: '이야기 수정·이어쓰기', onPressed: _edit,
          icon: const Icon(Icons.edit_note, color: _green))]),
      body: SafeArea(top: false, bottom: false, child: LayoutBuilder(builder: (context, bounds) {
        final scale = (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(1.0, 1.7).toDouble();
        final height = math.max(bounds.maxHeight, 490.0 * scale);
        return SingleChildScrollView(child: SizedBox(height: height,
          child: Column(children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 26), child: Text(group.title,
              textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 19, height: 1.4, fontWeight: FontWeight.w700, color: _ink))),
            const SizedBox(height: 7),
            Text('이야기 $count장 · 기록한 순서', style: const TextStyle(fontSize: 12, color: Color(0xFF8A7D68))),
            const SizedBox(height: 12),
            SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(children: [for (var i = 0; i < count; i++) Padding(padding: const EdgeInsets.only(right: 7),
                child: ChoiceChip(label: Text('${i + 1}번째', style: TextStyle(fontSize: 12,
                  color: i == _index ? Colors.white : _ink)), selected: i == _index,
                  onSelected: (_) => _select(i), showCheckmark: false,
                  selectedColor: _green, backgroundColor: const Color(0xFFFFFEFA),
                  side: BorderSide(color: i == _index ? _green : _line), shape: const StadiumBorder(),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap))])),
            const SizedBox(height: 8),
            Expanded(child: PageView.builder(controller: _pages, itemCount: count,
              onPageChanged: (index) => setState(() =>
                _index = index.clamp(0, widget.group.stories.length - 1).toInt()),
              itemBuilder: (context, index) => _card(group.stories[index], index))),
            Padding(padding: const EdgeInsets.fromLTRB(22, 7, 22, 16), child: Row(children: [
              _arrow(Icons.chevron_left, '이전 이야기', _index == 0 ? null : () => _select(_index - 1)),
              Expanded(child: Column(children: [
                _dots(count), const SizedBox(height: 7),
                Text('${_index + 1} / $count', style: const TextStyle(fontSize: 12, color: Color(0xFF8A7D68))),
              ])),
              _arrow(Icons.chevron_right, '다음 이야기', _index == count - 1 ? null : () => _select(_index + 1)),
            ])),
          ]),
        ));
      })),
      bottomNavigationBar: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
        child: FilledButton(onPressed: group.book == null ? _edit
          : () => Navigator.pop(context, ArchiveReaderAction.talk),
          style: FilledButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white,
            minimumSize: const Size(0, 50), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            shape: const StadiumBorder()),
          child: Text(group.book == null ? '이야기 열기' : '이 책으로 개굴이랑 이야기하기',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))))),
    );
  }
  Widget _arrow(IconData icon, String label, VoidCallback? action) => IconButton(
    onPressed: action, tooltip: label,
    style: IconButton.styleFrom(backgroundColor: const Color(0xFFFFFEFA), foregroundColor: _ink,
      disabledForegroundColor: const Color(0xFFDDD6C8), side: const BorderSide(color: _line), shape: const CircleBorder()),
    icon: Icon(icon, size: 24));
  Widget _dots(int count) {
    final visible = math.min(count, 7);
    final start = (_index - 3).clamp(0, count - visible).toInt();
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = start; i < start + visible; i++)
      AnimatedContainer(duration: const Duration(milliseconds: 180),
        width: i == _index ? 20 : 7, height: 7, margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(color: i == _index ? _green : const Color(0xFFD6CDB9), borderRadius: BorderRadius.circular(5))),
    ]);
  }
  Widget _card(ArchiveDocument story, int index) {
    final group = widget.group;
    final storedBody = story.text('body');
    final body = storedBody.trim().isNotEmpty ? storedBody : archiveUserWords(story);
    final messages = story.data['messages'];
    return SingleChildScrollView(key: PageStorageKey('archive-story-${story.id}'),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 340),
        child: StoryCard(bookTitle: group.title, author: group.author,
          title: archiveStoryTitle(story), body: body, storyId: story.id, coverUrl: group.cover,
          cardCaption: '${index + 1}번째 이야기 카드',
          details: StoryDetails.read(story.data['storyDetails']),
          style: StoryCardStyle.read(story.data['storyStyle']),
          messages: messages is List ? messages : const [],
          highlights: StoryHighlight.read(story.data['highlights'], storedBody)))));
  }
}
