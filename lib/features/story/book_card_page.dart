import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../app/app_navigation.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_text.dart';
import '../../core/design/story_card_style.dart';
import '../../core/data/draft_store.dart';
import '../../core/server/server_api.dart';
import '../../core/widgets/book_cover.dart';
import '../conversation/reading_service.dart';
import 'book_card_repository.dart';
import 'draft_prompt.dart';
import 'story_details.dart';
import 'story_drafting_scene.dart';
import 'story_image_export.dart';
import '../../core/widgets/app_back_button.dart';

/// 작성: 2026-12-01 02:24 · 박건준
/// 변수: bookCardSections
/// 목적: 책 카드 섹션 이름과 제목. 기본(인상 깊은 장면·개굴이 한마디)과 감상
///       7개 이상일 때의 확장(인물에 대한 생각·나라면·달라진 생각).
/// 근거: 기획 — 09단계 결정 "책 카드 필드: sections"
const bookCardSections = {
  'scene': '인상 깊은 장면',
  'character': '인물에 대한 생각',
  'ifMe': '나라면',
  'change': '달라진 생각',
  'comment': '개굴이 한마디',
};

/// 작성: 2026-12-01 02:24 · 박건준
/// 수정: 2026-12-01 14:21 · 박건준
/// 함수: bookTimelineLabel
/// 목적: 타임라인 한 칸의 이름을 만든다(다 읽음 → "완독", 그 밖은 날짜
///       "11/2").
/// 인자: item — 타임라인 한 칸(`entryId`, `date`)
/// 근거: 결정(2026-12-01, 대표) — 책갈피(읽은 쪽) 삭제. 타임라인은 날짜 순이다
String bookTimelineLabel(Map item) {
  if ((item['entryId'] as String? ?? '').isEmpty) return '완독';
  final date = (item['date'] as String? ?? '').split('-');
  return date.length == 3 ? '${int.tryParse(date[1]) ?? date[1]}/${int.tryParse(date[2]) ?? date[2]}' : '';
}

/// 작성: 2026-12-01 02:24 · 박건준
/// 클래스: BookCardView
/// 목적: 다 읽은 이야기(책 카드) 한 장. 완독 표시·제목·책, 읽으며 남긴 생각
///       타임라인, 종합 글, 처음의 나·지금의 나, 섹션을 그린다. 화면과 이미지
///       저장에 같이 쓴다.
///       - 섹션은 `visibility`가 false인 것을 숨긴다(편집 중이면 흐리게 보이고
///         눈 단추로 켜고 끈다)
/// 근거: 피그마 05b(다 읽은 이야기·생각 타임라인)
class BookCardView extends StatelessWidget {
  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: BookCardView
  /// 목적: 카드를 만든다.
  /// 인자: data — 책 카드(또는 이전 판) 문서
  ///       coverUrl — 책 표지 주소
  ///       visibility — 섹션 이름 → 보이기
  ///       onToggle — 섹션 눈 단추를 누르면 부른다(null이면 단추를 숨긴다)
  const BookCardView({super.key, required this.data, this.coverUrl = '', this.visibility = const {}, this.onToggle});
  final Map<String, dynamic> data;
  final String coverUrl;
  final Map<String, bool> visibility;
  final ValueChanged<String>? onToggle;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _text
  /// 목적: 문서 필드를 글로 읽는다.
  /// 인자: key — 필드
  String _text(String key) => (data[key] as String? ?? '').trim();

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: build
  /// 목적: 카드 한 장을 그린다.
  @override
  Widget build(BuildContext context) {
    final timeline = (data['timeline'] as List? ?? const []).whereType<Map>().toList();
    final sections = data['sections'] is Map ? data['sections'] as Map : const {};
    final first = data['firstSelf'] is Map ? data['firstSelf'] as Map : const {};
    final now = data['nowSelf'] is Map ? data['nowSelf'] as Map : const {};
    return Container(key: const ValueKey('book-card'), padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF2F3A24), width: 1.2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // 완독 표시와 판
        Row(children: [
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(12)),
              child: const Text('● 완독', style: TextStyle(fontSize: 10, color: Colors.white))),
          const Spacer(),
          Text('생각 ${data['materialCount'] ?? 0}개 · ${data['version'] ?? 1}번째 판',
              style: const TextStyle(fontSize: 10, color: AppColors.muted)),
        ]),
        const SizedBox(height: 12),
        Text(_text('title'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.4, color: AppColors.ink)),
        const SizedBox(height: 6),
        Row(children: [
          BookCover(title: _text('bookTitle'), url: coverUrl, width: 26),
          const SizedBox(width: 8),
          Expanded(child: Text([_text('bookTitle'), _text('author')].where((t) => t.isNotEmpty).join(' · '),
              style: const TextStyle(fontSize: 11, color: AppColors.muted))),
        ]),
        if (timeline.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('읽으며 남긴 생각', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary)),
          const SizedBox(height: 8),
          for (var i = 0; i < timeline.length; i++) _timelineRow(timeline[i], i == timeline.length - 1),
        ],
        const SizedBox(height: 14),
        Text(_text('body'), key: const ValueKey('book-card-body'),
            style: const TextStyle(fontSize: 13, height: 1.75, color: AppColors.ink)),
        const SizedBox(height: 16),
        // 처음의 나와 지금의 나
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _selfBox('처음의 나', first['text'] as String? ?? '', const Color(0xFFF2F2EC))),
          const SizedBox(width: 8),
          Expanded(child: _selfBox('지금의 나', now['text'] as String? ?? '', const Color(0xFFF9F2D0))),
        ]),
        // 섹션
        for (final entry in bookCardSections.entries)
          if (sections[entry.key] != null && (onToggle != null || visibility[entry.key] != false))
            _section(entry.key, entry.value, sections[entry.key]),
      ]));
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _timelineRow
  /// 목적: 타임라인 한 줄(위치 글·점·세로선·한 줄 생각)을 그린다.
  /// 인자: item — 타임라인 한 칸
  ///       last — 마지막 줄이면 true
  Widget _timelineRow(Map item, bool last) {
    final done = (item['entryId'] as String? ?? '').isEmpty;
    return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(width: 40, child: Text(bookTimelineLabel(item), textAlign: TextAlign.right,
          style: TextStyle(fontSize: 10, height: 1.6, color: done ? AppColors.primary : AppColors.muted,
              fontWeight: done ? FontWeight.w700 : FontWeight.w400))),
      SizedBox(width: 20, child: Stack(alignment: Alignment.topCenter, children: [
        if (!last) Positioned(top: 8, bottom: 0, child: Container(width: 1.5, color: const Color(0xFFD7E2C4))),
        Container(margin: const EdgeInsets.only(top: 4), width: 9, height: 9,
            decoration: BoxDecoration(color: done ? AppColors.primary : Colors.white, shape: BoxShape.circle,
                border: Border.all(color: AppColors.primary, width: 1.5))),
      ])),
      Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 10),
          child: Text('“${item['line'] ?? ''}”', style: const TextStyle(fontSize: 12, height: 1.6, color: AppColors.ink)))),
    ]));
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _selfBox
  /// 목적: 처음의 나·지금의 나 상자(사용자 원문 인용)를 그린다.
  /// 인자: label — 상자 이름
  ///       text — 원문
  ///       color — 배경색
  Widget _selfBox(String label, String text, Color color) => Container(padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 10, color: AppColors.primary)),
      const SizedBox(height: 4),
      Text(text.isEmpty ? '' : '“$text”', style: const TextStyle(fontSize: 11.5, height: 1.5, color: AppColors.ink)),
    ]));

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _section
  /// 목적: 섹션 하나를 그린다. 달라진 생각은 처음 → 지금 원문을 나란히 둔다.
  /// 인자: key — 섹션 이름
  ///       title — 섹션 제목
  ///       value — 섹션 값(글 또는 {before, after})
  Widget _section(String key, String title, Object? value) {
    final hidden = visibility[key] == false;
    final body = value is Map ? '“${value['before']}” → “${value['after']}”' : '$value';
    return Opacity(opacity: hidden ? .35 : 1, child: Padding(padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary))),
          if (onToggle != null) IconButton(key: ValueKey('book-section-toggle-$key'), onPressed: () => onToggle!(key),
              tooltip: hidden ? '$title 보이기' : '$title 숨기기', visualDensity: VisualDensity.compact,
              icon: Icon(hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18)),
        ]),
        Text(body, style: const TextStyle(fontSize: 12.5, height: 1.6, color: AppColors.ink)),
      ])));
  }
}

/// 작성: 2026-12-01 02:24 · 박건준
/// 수정: 2026-12-14 04:15 · 박건준
/// 클래스: BookCardPage
/// 목적: 다 읽은 이야기(책 카드) 화면. 책 카드 문서를 구독해 상태에 따라
///       쓰는 중·감상 부족·실패·카드를 보여 준다.
///       - 카드: 섹션 표시 켜고 끄기, "다시 쓰기"(새 판), "책장에 저장"(표시
///         필드), 이전 판 보기, 글 고치기(서버가 새 판으로), 이미지 저장·공유, 지우기
///       [책장에 저장]은 하루 카드와 같은 규칙이다(15d): 늘 같은 글이고,
///       저장한 뒤(바뀐 것이 없으면 저장 없이) 기록 보관소 '책장' 탭으로
///       간다. 기록 보관소에서 연 카드면 앞 화면으로 돌아간다
///       build가 true면 들어올 때 서버에 카드를 만들어 달라고 한다.
/// 근거: 기획 — 09단계 결정 "책 카드", "완독 흐름", 피그마 05b
class BookCardPage extends StatefulWidget {
  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-14 04:15 · 박건준
  /// 함수: BookCardPage
  /// 목적: 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       bookKey — 책 카드 키
  ///       bookId — 서재 책 문서 id
  ///       coverUrl — 책 표지 주소
  ///       build — 들어오면서 카드를 만들면 true
  ///       returnOnSave — 저장 뒤 기록 보관소로 가지 않고 앞 화면으로
  ///       돌아가면 true(기록 보관소 이야기 읽기에서 연 카드)
  const BookCardPage({super.key, required this.uid, required this.bookKey, this.bookId = '', this.coverUrl = '',
    this.build = false, this.returnOnSave = false});
  final String uid, bookKey, bookId, coverUrl;
  final bool build, returnOnSave;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: createState
  /// 목적: `_BookCardPageState`를 만든다.
  @override
  State<BookCardPage> createState() => _BookCardPageState();
}

/// 작성: 2026-12-01 02:24 · 박건준
/// 수정: 2026-12-02 00:02 · 박건준
/// 클래스: _BookCardPageState
/// 목적: 카드 구독, 만들기 요청, 섹션 표시·꾸미기 편집을 관리한다.
class _BookCardPageState extends State<BookCardPage> {
  /// 책 카드 문서 구독
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _stream =
      BookCardRepository().card(widget.uid, widget.bookKey).snapshots();

  /// `_requesting`: 서버 요청 중. `_saving`: 표시 필드 저장 중. `_dirty`:
  /// 저장하지 않은 표시 변경. `_notEnough`: 감상이 3개보다 적다
  bool _requesting = false, _saving = false, _dirty = false, _notEnough = false;

  /// 마지막 오류 문구
  String? _error;

  /// 요청 id(같은 요청을 다시 보낼 때)
  String? _requestId;

  /// 만드는 중으로 멈춘 카드를 알아채는 타이머
  final _watch = CardBuildWatch();

  /// 섹션 표시(편집 중인 값)와 그 값을 읽은 판
  Map<String, bool> _visibility = {};
  StoryCardStyle _style = const StoryCardStyle();
  int _loadedVersion = -1;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: initState
  /// 목적: build가 true면 카드 만들기를 요청한다.
  @override
  void initState() {
    super.initState();
    if (widget.build) _request();
  }

  /// 작성: 2026-12-02 00:02 · 박건준
  /// 함수: dispose
  /// 목적: 타이머를 정리한다.
  @override
  void dispose() { _watch.dispose(); super.dispose(); }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: _request
  /// 목적: 서버에 책 카드 만들기(또는 고친 글로 새 판)를 요청한다. 감상이
  ///       모자라면 "조금 더 이야기해 줘"를 보여 준다.
  /// 인자: edit — 고친 제목·요약·본문(없으면 AI로 만든다)
  Future<void> _request({Map<String, String>? edit}) async {
    if (_requesting) return;
    _requestId ??= ServerApi.newRequestId();
    setState(() { _requesting = true; _error = null; _notEnough = false; });
    try {
      // → 로직 이동: ReadingApi.buildCard()
      final result = await ReadingApi.buildCard(kind: 'book', id: widget.bookKey, edit: edit, requestId: _requestId);
      if (result['status'] == 'failed' && mounted) setState(() => _error = '이야기를 정리하지 못했어요. 다시 쓰기를 눌러 주세요.');
      _requestId = null;
    } on ServerException catch (e) {
      _requestId = null;
      if (mounted) setState(() { _notEnough = e.code == 'failed-precondition'; _error = e.message; });
    } catch (e) {
      if (mounted) setState(() => _error = ReadingApi.error(e));
      if (!ReadingApi.canRetry(e)) _requestId = null;
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _sync
  /// 목적: 새 판을 받으면(저장하지 않은 변경이 없을 때) 표시 값을 맞춘다.
  /// 인자: data — 책 카드 문서
  void _sync(Map<String, dynamic> data) {
    final version = data['version'] is int ? data['version'] as int : 0;
    if (_dirty || version == _loadedVersion) return;
    _loadedVersion = version;
    final raw = data['sectionVisibility'];
    _visibility = raw is Map ? {for (final e in raw.entries) if (e.value is bool) '${e.key}': e.value as bool} : {};
    _style = StoryCardStyle.read(data['style']);
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-14 04:15 · 박건준
  /// 함수: _save
  /// 목적: "책장에 저장": 바뀐 것이 있으면 섹션 표시·꾸미기를 저장하고 기록
  ///       보관소 책장 탭으로 간다. 기록 보관소에서 연 카드면 앞 화면으로
  ///       돌아간다. 저장에 실패하면 스낵바로 알리고 머문다.
  /// 인자: data — 책 카드 문서
  /// 근거: 기획 — 피그마 수정안 D14(하루 카드와 같은 규칙)
  Future<void> _save(Map<String, dynamic> data) async {
    if (_saving) return;
    if (_dirty) {
      setState(() { _saving = true; _error = null; });
      try {
        if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
        // → 로직 이동: BookCardRepository.saveDisplay()
        await BookCardRepository().saveDisplay(widget.uid, widget.bookKey,
            highlights: (data['highlights'] as List? ?? const []).whereType<Map<String, dynamic>>().toList(),
            style: _style.toMap(), sectionVisibility: _visibility);
      } catch (e) {
        if (mounted) {
          setState(() => _saving = false);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ReadingApi.error(e))));
        }
        return;
      }
      if (!mounted) return;
      setState(() { _dirty = false; _saving = false; });
    }
    if (widget.returnOnSave) {
      Navigator.of(context).pop();
      return;
    }
    final navigation = AppNavigationScope.maybeOf(context);
    if (navigation != null) {
      // → 로직 이동: AppShell._select()(기록 보관소 책장 탭)
      navigation.open(AppDestination.records);
    } else {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _rewrite
  /// 목적: "다시 쓰기": 지금 판을 남기고 새 판을 만든다(묻고 나서).
  Future<void> _rewrite() async {
    final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      content: const Text('지금 이야기는 이전 판으로 남겨 두고 새로 쓸까요?'), actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('다시 쓰기'))])) ?? false;
    if (yes && mounted) await _request();
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: _editText
  /// 목적: 제목·요약·본문을 고치는 창을 띄우고, 고친 글로 새 판을 만든다(서버).
  ///       고치는 동안 글을 임시 저장하고, 다시 열 때 쓰다 만 글이 있으면
  ///       이어서 쓸지 묻는다. [새 판으로 저장]·[취소]를 누르면 임시 글을
  ///       지운다(창 밖을 눌러 닫으면 남긴다).
  /// 인자: data — 책 카드 문서
  Future<void> _editText(Map<String, dynamic> data) async {
    final fields = {for (final k in const ['title', 'summary', 'body']) k: data[k] as String? ?? ''};
    final key = DraftStore.bookKey(widget.bookKey);
    final drafts = DraftStore();
    Map<String, String>? draft;
    try {
      // → 로직 이동: DraftStore.load()
      draft = await drafts.load(key, widget.uid);
    } catch (_) {/* 임시 글 없이 고친다 */}
    if (!mounted) return;
    if (draft != null && fields.keys.any((k) => draft![k] != fields[k])) {
      final resume = await askResumeDraft(context);
      if (!mounted) return;
      if (resume) {
        for (final k in fields.keys) { fields[k] = draft[k] ?? fields[k]!; }
      } else {
        unawaited(drafts.remove(key).catchError((_) {}));
      }
    }
    final title = TextEditingController(text: fields['title']);
    final summary = TextEditingController(text: fields['summary']);
    final body = TextEditingController(text: fields['body']);
    Timer? timer;
    void saveDraft() {
      timer?.cancel();
      timer = Timer(const Duration(milliseconds: 500), () => unawaited(drafts.save(key, widget.uid,
          {'title': title.text, 'summary': summary.text, 'body': body.text}).catchError((_) {})));
    }
    for (final c in [title, summary, body]) { c.addListener(saveDraft); }
    final saved = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('글 고치기'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 60, decoration: const InputDecoration(labelText: '제목')),
        TextField(controller: summary, maxLength: 300, maxLines: 3, decoration: const InputDecoration(labelText: '핵심 요약')),
        TextField(controller: body, maxLength: 2000, minLines: 5, maxLines: 12, decoration: const InputDecoration(labelText: '종합 글')),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('새 판으로 저장')),
      ]));
    final edit = {'title': title.text.trim(), 'summary': summary.text.trim(), 'body': body.text.trim()};
    final pending = timer?.isActive ?? false;
    timer?.cancel();
    if (saved != null) {
      unawaited(drafts.remove(key).catchError((_) {}));
    } else if (pending) {
      unawaited(drafts.save(key, widget.uid, edit).catchError((_) {}));
    }
    title.dispose(); summary.dispose(); body.dispose();
    if (saved != true || !mounted) return;
    if (edit.values.any((v) => v.isEmpty)) {
      setState(() => _error = '제목·요약·종합 글을 모두 써 주세요.');
      return;
    }
    await _request(edit: edit);
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _versions
  /// 목적: 이전 판 목록을 아래 창으로 보여 주고, 고르면 그 판을 읽기 전용으로
  ///       보여 준다.
  void _versions() => showModalBottomSheet<void>(context: context, showDragHandle: true, isScrollControlled: true,
    backgroundColor: AppColors.background,
    builder: (sheet) => SafeArea(child: SizedBox(height: MediaQuery.sizeOf(context).height * .7,
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: BookCardRepository().versions(widget.uid, widget.bookKey).snapshots(),
        builder: (context, snap) {
          final rows = snap.data?.docs ?? const [];
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
          if (rows.isEmpty) return const Center(child: Text('아직 이전 판이 없어요.'));
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final row in rows) ListTile(key: ValueKey('book-version-${row.id}'),
              title: Text('${row.data()['version']}번째 판 · ${row.data()['title'] ?? ''}'),
              onTap: () => showDialog<void>(context: context, builder: (c) => Dialog(
                backgroundColor: AppColors.background,
                child: SingleChildScrollView(padding: const EdgeInsets.all(12),
                  child: BookCardView(data: row.data(), coverUrl: widget.coverUrl))))),
          ]);
        }))));

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-09 19:25 · 박건준
  /// 함수: _export
  /// 목적: 카드를 이미지로 갤러리 "개굴책방" 앨범에 저장하거나(share false)
  ///       공유 시트로 넘긴다(share true). 숨긴 섹션은 빼고 같은 그림을 쓴다.
  /// 인자: data — 책 카드 문서
  ///       share — 공유면 true
  Future<void> _export(Map<String, dynamic> data, {bool share = false}) async {
    final card = Padding(padding: const EdgeInsets.all(12),
        child: BookCardView(data: data, coverUrl: widget.coverUrl, visibility: _visibility));
    try {
      if (share) {
        // → 외부 API: 기기 공유 시트(StoryImageExport.share)
        await StoryImageExport.share(context, card: card, coverUrl: widget.coverUrl, frogAsset: storyFrogAssets.first);
        return;
      }
      // → 외부 API: 기기 사진 저장소(StoryImageExport)
      await StoryImageExport.save(context, card: card, coverUrl: widget.coverUrl, frogAsset: storyFrogAssets.first);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('사진첩에 저장했어요.')));
    } catch (e) {
      if (!mounted) return;
      if (e is StateError) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message.toString())));
      } else {
        setState(() => _error = ReadingApi.error(e));
      }
    }
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: _delete
  /// 목적: 책 카드를 지운다(이전 판도 함께, 하루 카드는 남는다).
  Future<void> _delete() async {
    final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('다 읽은 이야기를 지울까요?'),
      content: const Text('이전 판도 함께 지워져요. 하루하루 남긴 이야기는 그대로 있어요.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
        TextButton(onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.dangerText), child: const Text('지우기')),
      ])) ?? false;
    if (!yes || !mounted) return;
    try {
      // → 로직 이동: BookCardRepository.delete()
      await BookCardRepository().delete(widget.uid, widget.bookKey);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = ReadingApi.error(e));
    }
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-15 04:04 · 박건준
  /// 함수: build
  /// 목적: 카드 문서 상태에 따라 쓰는 중·감상 부족·실패·카드를 그린다. 만드는
  ///       중으로 멈춘 카드는 실패로 본다(전 판이 있었으면 그 판). 하단 탭은
  ///       가리지 않는다(15h, D20).
  @override
  Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _stream,
    builder: (context, snap) {
      final data = snap.data?.data();
      final status = data?['status'];
      // 서버가 "만드는 중"을 남긴 채 멈췄으면(200초) 전 판을 보이거나 실패 안내로
      final left = cardBuildTimeLeft(data, DateTime.now());
      _watch.watch(left, () { if (mounted) setState(() {}); });
      final stale = left == Duration.zero && !_requesting;
      final building = (status == 'building' && !stale) || (_requesting && !_notEnough && (data == null || status != 'ready'));
      final failed = data == null || status == 'failed' || (stale && data['previousStatus'] != 'ready');
      if (data != null && status == 'ready') _sync(data);
      return Scaffold(backgroundColor: AppColors.background,
        appBar: building ? null : AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent,
          centerTitle: true, elevation: 0, leading: appBackButton(context),
          title: const Text('다 읽은 이야기', style: AppText.appBarTitle),
          actions: [
            if (data != null && status == 'ready') PopupMenuButton<String>(tooltip: '다 읽은 이야기 메뉴',
              enabled: !_requesting && !_saving,
              onSelected: (v) => switch (v) {
                'versions' => _versions(), 'edit' => _editText(data), 'export' => _export(data),
                'share' => _export(data, share: true), _ => _delete() },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'versions', child: Text('이전 판 보기')),
                PopupMenuItem(value: 'edit', child: Text('글 고치기')),
                PopupMenuItem(value: 'export', child: Text('이미지로 저장')),
                PopupMenuItem(value: 'share', child: Text('공유하기')),
                PopupMenuItem(value: 'delete', child: Text('지우기', style: TextStyle(color: AppColors.dangerText))),
              ]),
          ]),
        body: SafeArea(top: building, child: building
          ? StoryDraftingScene(stage: StoryDraftStage.fromBuildStage(data?['buildStage']),
              title: StoryDraftingScene.bookDraftingTitle)
          : _notEnough ? _message(_error ?? '조금 더 이야기해 주세요.', '더 이야기하기', () => Navigator.pop(context))
          : failed
            ? _message(_error ?? (data == null ? '아직 다 읽은 이야기가 없어요.'
                : stale ? '이야기를 쓰는 데 너무 오래 걸렸어요. 다시 만들어 볼까요?' : '이야기를 정리하지 못했어요.'), '다시 만들기', _request)
          : _card(data)),
      );
    });

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _message
  /// 목적: 감상 부족·실패 안내와 버튼 하나를 그린다.
  /// 인자: text — 안내
  ///       label — 버튼 글
  ///       action — 버튼을 누르면 할 일
  Widget _message(String text, String label, VoidCallback action) => Center(child: Padding(
    padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Image.asset('assets/images/frog_reading.png', width: 110, height: 110,
          errorBuilder: (_, _, _) => const Icon(Icons.menu_book, size: 60, color: AppColors.sage)),
      const SizedBox(height: 16),
      Text(text, key: const ValueKey('book-card-message'), textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, height: 1.6, color: AppColors.inkBrown)),
      const SizedBox(height: 16),
      FilledButton(onPressed: _requesting ? null : action,
          style: FilledButton.styleFrom(backgroundColor: AppColors.primary, shape: const StadiumBorder()), child: Text(label)),
    ])));

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-14 04:15 · 박건준
  /// 함수: _card
  /// 목적: 다 만든 카드와 아래 버튼(다시 쓰기·책장에 저장)을 그린다. 저장
  ///       버튼 글은 늘 "책장에 저장"이다("저장됨" 없음, 15d).
  /// 인자: data — 책 카드 문서
  Widget _card(Map<String, dynamic> data) => Column(children: [
    if (_error != null) Padding(padding: const EdgeInsets.all(8),
        child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12))),
    Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
      child: BookCardView(data: data, coverUrl: widget.coverUrl, visibility: _visibility,
        onToggle: (key) => setState(() { _visibility = {..._visibility, key: _visibility[key] == false}; _dirty = true; })))),
    Padding(padding: const EdgeInsets.fromLTRB(18, 4, 18, 16), child: Row(children: [
      Expanded(child: OutlinedButton(key: const ValueKey('book-card-rewrite'), onPressed: _requesting ? null : _rewrite,
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: const StadiumBorder(),
              foregroundColor: AppColors.primary, side: const BorderSide(color: AppColors.line)),
          child: const Text('다시 쓰기'))),
      const SizedBox(width: 10),
      Expanded(child: FilledButton(key: const ValueKey('book-card-save'), onPressed: _saving ? null : () => _save(data),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: const StadiumBorder(),
              backgroundColor: AppColors.primary),
          child: const Text('책장에 저장'))),
    ])),
  ]);
}
