import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/config/policy_links.dart';
import 'package:gaegulbook/core/data/user_repository.dart';
import 'package:gaegulbook/features/auth/signup_store.dart';
import 'package:gaegulbook/features/profile/contact_mail.dart';
import 'package:gaegulbook/features/profile/policy_menu.dart';

/// 작성: 2026-12-09 19:16 · 박건준
/// 수정: 2026-12-14 00:45 · 박건준
/// 함수: main
/// 목적: 마이페이지 정책 메뉴를 확인한다(개인정보처리방침·이용약관·자료
///       출처는 웹 문서, 연구 보관 동의 켜기·철회와 확인 창, 옛 버전 동의는
///       꺼짐, 로그인 전에는 연구 보관 줄 없음, 오픈소스 라이선스 화면,
///       문의하기 메일과 메일 앱이 없을 때 주소 복사).
void main() {
  late List<Uri> opened;
  late List<bool> saves;

  setUp(() {
    opened = [];
    saves = [];
  });

  /// 메뉴를 띄운다. user는 사용자 문서 값
  Future<void> pump(WidgetTester tester, {String? uid = 'u1', Map<String, dynamic>? user}) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: PolicyMenu(uid: uid,
      openUrl: (uri) async { opened.add(uri); return true; },
      watchUser: (_) => Stream.value(user),
      saveResearch: (_, agreed) async => saves.add(agreed),
      version: () async => '1.0.0 (5)')))));
    await tester.pump();
  }

  Map<String, dynamic> consent(bool agreed, String version) =>
    {'consents': {'research': {'agreed': agreed, 'version': version}}};

  testWidgets('개인정보처리방침·이용약관·자료 출처는 정책 사이트를 연다', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('policy-privacy')));
    await tester.tap(find.byKey(const ValueKey('policy-terms')));
    await tester.tap(find.byKey(const ValueKey('policy-sources')));
    await tester.pumpAndSettle();
    expect(opened, [PolicyLinks.privacy, PolicyLinks.terms, PolicyLinks.licenses]);
  });

  testWidgets('문서를 열지 못하면 주소를 안내한다', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PolicyMenu(uid: null,
      openUrl: (_) async => false))));
    await tester.tap(find.byKey(const ValueKey('policy-terms')));
    await tester.pumpAndSettle();
    expect(find.textContaining('gaegulbook-app.web.app/terms'), findsOneWidget);
  });

  testWidgets('로그인하지 않았으면 연구 보관 줄이 없다', (tester) async {
    await pump(tester, uid: null);
    expect(find.byKey(const ValueKey('policy-research')), findsNothing);
    expect(find.byKey(const ValueKey('policy-privacy')), findsOneWidget);
  });

  testWidgets('연구 보관을 켜면 확인 창 뒤 동의를 저장한다', (tester) async {
    await pump(tester, user: consent(false, consentVersions['research']!));
    expect(tester.widget<Switch>(find.byKey(const ValueKey('policy-research-switch'))).value, isFalse);
    await tester.tap(find.byKey(const ValueKey('policy-research-switch')));
    await tester.pumpAndSettle();
    expect(find.text('연구 보관에 동의할까요?'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(saves, isEmpty);
    await tester.tap(find.byKey(const ValueKey('policy-research-switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('research-confirm')));
    await tester.pumpAndSettle();
    expect(saves, [true]);
  });

  testWidgets('켜진 동의를 끄면 보관된 대화가 지워진다는 확인 뒤 철회를 저장한다', (tester) async {
    await pump(tester, user: consent(true, consentVersions['research']!));
    expect(tester.widget<Switch>(find.byKey(const ValueKey('policy-research-switch'))).value, isTrue);
    await tester.tap(find.byKey(const ValueKey('policy-research')));
    await tester.pumpAndSettle();
    expect(find.textContaining('모두 지워지고'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('research-confirm')));
    await tester.pumpAndSettle();
    expect(saves, [false]);
    expect(find.textContaining('동의를 철회했어요'), findsOneWidget);
  });

  test('옛 버전 동의는 꺼진 것으로 본다', () {
    expect(researchAgreed(consent(true, consentVersions['research']!)), isTrue);
    expect(researchAgreed(consent(true, '2026-12-01')), isFalse);
    expect(researchAgreed(consent(false, consentVersions['research']!)), isFalse);
    expect(researchAgreed(null), isFalse);
  });

  test('연구 보관 동의 저장은 consents.research에 동의·버전·시각만 쓴다', () async {
    final db = FakeFirebaseFirestore();
    await db.doc('users/u1').set({'nickname': '개굴'});
    await UserRepository(firestore: db).saveResearchConsent('u1', agreed: false, version: '2026-12-09');
    final data = (await db.doc('users/u1').get()).data()!;
    expect(data['nickname'], '개굴');
    expect((data['consents'] as Map)['research'], containsPair('agreed', false));
    expect(((data['consents'] as Map)['research'] as Map).keys, unorderedEquals(['agreed', 'version', 'at']));
  });

  testWidgets('오픈소스 라이선스는 앱 이름·버전·westone을 보인다', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('policy-licenses')));
    await tester.pumpAndSettle();
    expect(find.text('개굴책방'), findsWidgets);
    expect(find.text('1.0.0 (5)'), findsOneWidget);
    expect(find.textContaining('westone'), findsOneWidget);
  });

  test('문의 메일은 제목 "[개굴책방 문의]"와 앱 버전·기기·OS만 담는다(uid·대화 없음)', () {
    final uri = contactMailUri(version: '1.0.0 (5)', device: 'samsung SM-S918N', os: 'Android 15 (SDK 35)');
    expect(uri.scheme, 'mailto');
    expect(uri.path, PolicyLinks.contactEmail);
    expect(uri.path, 'westone251113@westonehq.com'); // 15c: 회사 도메인 주소
    expect(uri.toString(), isNot(contains('+')));
    final query = Uri.splitQueryString(uri.query);
    expect(query['subject'], '[개굴책방 문의]');
    final body = query['body']!;
    expect(body, contains('앱 버전: 1.0.0 (5)'));
    expect(body, contains('기기: samsung SM-S918N'));
    expect(body, contains('OS: Android 15 (SDK 35)'));
    expect(body.trimLeft(), startsWith('──'));
    expect(contactMailBody(version: '', device: '', os: ''), contains('앱 버전: 알 수 없음'));
  });

  testWidgets('문의하기는 메일 앱을 열고, 메일 앱이 없으면 주소 복사 안내를 띄운다', (tester) async {
    final sent = <Uri>[];
    var mailApp = true;
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: PolicyMenu(uid: null,
      version: () async => '1.0.0 (5)', device: () async => (device: 'Pixel 8', os: 'Android 16 (SDK 36)'),
      sendMail: (uri) async { sent.add(uri); return mailApp; })))));
    await tester.tap(find.byKey(const ValueKey('policy-contact')));
    await tester.pumpAndSettle();
    expect(sent.single.path, PolicyLinks.contactEmail);
    expect(Uri.splitQueryString(sent.single.query)['body'], contains('기기: Pixel 8'));
    expect(find.byKey(const ValueKey('contact-copy')), findsNothing);
    mailApp = false;
    await tester.tap(find.byKey(const ValueKey('policy-contact')));
    await tester.pumpAndSettle();
    expect(find.text('메일 앱을 열지 못했어요'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('contact-copy')));
    await tester.pumpAndSettle();
    expect(copied, PolicyLinks.contactEmail);
    expect(find.text('메일 주소를 복사했어요.'), findsOneWidget);
  });
}
