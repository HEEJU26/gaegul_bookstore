import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/policy_links.dart';
import '../../core/design/app_colors.dart';

/// 작성: 2026-12-09 19:34 · 박건준
/// 변수: contactSubject
/// 목적: 문의 메일 제목.
/// 근거: 기획 — 13단계 "문의하기": 제목 "[개굴책방 문의]"
const contactSubject = '[개굴책방 문의]';

/// 작성: 2026-12-09 19:34 · 박건준
/// 함수: contactMailBody
/// 목적: 문의 메일 본문을 만든다. 위는 비워 두고 아래에 앱 버전·기기
///       모델·OS 버전만 적는다(uid·대화 내용은 넣지 않는다).
/// 인자: version — 앱 버전 문구, device — 기기 모델, os — OS 이름·버전
/// 반환: 본문 글
String contactMailBody({required String version, required String device, required String os}) => [
  '', '', '',
  '──────────',
  '문제를 확인하는 데 쓰는 정보예요. 지우고 보내도 괜찮아요.',
  '앱 버전: ${version.isEmpty ? '알 수 없음' : version}',
  '기기: ${device.isEmpty ? '알 수 없음' : device}',
  'OS: ${os.isEmpty ? '알 수 없음' : os}',
].join('\n');

/// 작성: 2026-12-09 19:34 · 박건준
/// 함수: contactMailUri
/// 목적: 문의 메일 주소(`mailto:`)를 만든다. 제목·본문은 `+` 대신 `%20`으로
///       바꿔 메일 앱에 그대로 보이게 한다.
/// 인자: version — 앱 버전 문구, device — 기기 모델, os — OS 이름·버전
/// 반환: mailto 주소
Uri contactMailUri({required String version, required String device, required String os}) => Uri(
  scheme: 'mailto', path: PolicyLinks.contactEmail,
  query: 'subject=${Uri.encodeComponent(contactSubject)}'
      '&body=${Uri.encodeComponent(contactMailBody(version: version, device: device, os: os))}');

/// 작성: 2026-12-09 19:34 · 박건준
/// 클래스: DeviceReader
/// 목적: 기기 모델·OS 버전을 읽는 함수(테스트에서 가짜로 바꾼다).
typedef DeviceReader = Future<({String device, String os})> Function();

/// 작성: 2026-12-09 19:34 · 박건준
/// 함수: deviceSummary
/// 목적: 기기 모델과 OS 버전을 읽는다. 읽지 못하면 빈 글.
/// 반환: (기기 모델, OS 이름·버전)
Future<({String device, String os})> deviceSummary() async {
  try {
    if (kIsWeb) return (device: 'web', os: '');
    // → 외부 API: device_info_plus(기기 모델·OS 버전)
    final plugin = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final info = await plugin.androidInfo;
      return (device: '${info.manufacturer} ${info.model}'.trim(),
        os: 'Android ${info.version.release} (SDK ${info.version.sdkInt})');
    }
    if (Platform.isIOS) {
      final info = await plugin.iosInfo;
      return (device: info.utsname.machine, os: '${info.systemName} ${info.systemVersion}');
    }
  } catch (_) {/* 빈 값으로 둔다 */}
  return (device: '', os: '');
}

/// 작성: 2026-12-09 19:34 · 박건준
/// 함수: launchMail
/// 목적: 메일 앱으로 주소를 연다.
/// 인자: uri — mailto 주소
/// 반환: 열었으면 true(메일 앱이 없으면 false)
Future<bool> launchMail(Uri uri) async {
  try {
    // → 외부 API: url_launcher(메일 앱)
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// 작성: 2026-12-09 19:34 · 박건준
/// 함수: openContactMail
/// 목적: 문의 메일을 쓴다. 메일 앱이 없으면 주소를 복사할 수 있는 안내 창을
///       띄운다.
/// 인자: context — 안내를 띄울 화면
///       version — 앱 버전 문구 읽기
///       device — 기기 모델·OS 읽기
///       send — 메일 앱 열기(테스트에서 바꾼다)
/// 근거: 기획 — 13단계 "문의하기": 메일 앱이 없으면 주소 복사 안내
Future<void> openContactMail(BuildContext context, {required Future<String> Function() version,
    DeviceReader device = deviceSummary, UrlOpener send = launchMail}) async {
  final appVersion = await version();
  final info = await device();
  final opened = await send(contactMailUri(version: appVersion, device: info.device, os: info.os));
  if (opened || !context.mounted) return;
  await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
    backgroundColor: AppColors.background,
    title: const Text('메일 앱을 열지 못했어요'),
    content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('아래 주소로 메일을 보내 주세요. 제목에 "[개굴책방 문의]"를 적어 주면 더 빨리 볼 수 있어요.'),
      const SizedBox(height: 12),
      SelectableText(PolicyLinks.contactEmail,
          style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink)),
    ]),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('닫기')),
      TextButton(key: const ValueKey('contact-copy'), onPressed: () async {
        await Clipboard.setData(const ClipboardData(text: PolicyLinks.contactEmail));
        if (ctx.mounted) Navigator.pop(ctx);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('메일 주소를 복사했어요.')));
        }
      }, child: const Text('주소 복사')),
    ],
  ));
}
