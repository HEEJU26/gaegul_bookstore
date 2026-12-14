import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/design/app_colors.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 19:25 · 박건준
/// 클래스: StoryImageExport
/// 목적: 이야기 카드를 PNG로 그려 휴대폰 사진에 저장하거나(“개굴책방” 앨범)
///       공유한다. 두 동작은 같은 그림(`render`)을 쓴다.
class StoryImageExport {
  /// 작성: 2026-12-09 19:25 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: _checkPlatform
  /// 목적: 안드로이드·아이폰 앱이 아니면 안내 문구를 담은 `StateError`를 던진다.
  /// 인자: action — 동작 이름과 조사("저장은"·"공유는")
  static void _checkPlatform(String action) {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS)) {
      throw StateError('이미지 $action 안드로이드·아이폰 앱에서 할 수 있어요.');
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: render
  /// 목적: 카드를 PNG 바이트로 그린다(저장·공유 공통).
  ///       1. 개굴이 그림과 표지를 한꺼번에 미리 읽는다(각 8초, 실패하면 대체
  ///          그림)
  ///       2. 화면 위에 너비 320의 카드를 따로 그려 전체 높이를 담는다
  ///       3. 최대 3배, 한 변 16,384px, 2,000만 화소 안에서 PNG로 만든다
  /// 인자: context — 화면 위치
  ///       card — 그릴 카드 위젯
  ///       coverUrl — 표지 주소
  ///       frogAsset — 개굴이 그림 경로
  /// 반환: PNG 바이트. 화면이 닫혔으면 null. 너무 길면 안내 문구를 담은
  ///       `StateError`
  /// 근거: 미확인 — 최대 배율 3, 한 변 16,384px, 2,000만 화소
  static Future<Uint8List?> render(BuildContext context, {required Widget card,
      String coverUrl = '', required String frogAsset}) async {
    final providers = <ImageProvider>[AssetImage(frogAsset)];
    final url = coverUrl.trim().replaceFirst('http://', 'https://');
    final uri = Uri.tryParse(url);
    if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
      providers.add(NetworkImage(url));
    }
    // 그림을 하나씩 기다리지 않고 모두 한꺼번에 기다린 뒤 그린다
    await Future.wait<void>(providers.map((provider) async {
      if (!context.mounted) return;
      // 실패하면 화면에 보이는 것과 같은 대체 표지·그림으로 그린다
      try {
        await precacheImage(provider, context, onError: (_, _) {}).timeout(const Duration(seconds: 8));
      } catch (_) { /* 카드의 대체 그림을 그대로 쓴다 */ }
    }));
    if (!context.mounted) return null;
    final overlay = Overlay.of(context, rootOverlay: true);
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final key = GlobalKey();
    // 따로 그린 전체 높이 영역을 써서, 화면에 보이는 부분만 담기거나 버튼까지
    // 내려간 뒤 카드가 빠지는 일을 막는다.
    final entry = OverlayEntry(builder: (_) => Positioned.fill(child: Theme(
      data: theme, child: MediaQuery(data: media.copyWith(textScaler: TextScaler.noScaling),
        child: Directionality(textDirection: TextDirection.ltr, child: Stack(children: [
          Positioned.fill(child: OverflowBox(alignment: Alignment.topCenter,
            minWidth: 320, maxWidth: 320, minHeight: 0, maxHeight: double.infinity,
            child: RepaintBoundary(key: key, child: Material(color: AppColors.background,
              child: card)))),
          const Positioned.fill(child: AbsorbPointer(child: ColoredBox(color: AppColors.background,
            child: Center(child: CircularProgressIndicator(color: AppColors.primary))))),
        ]))))));
    ui.Image? image;
    overlay.insert(entry);
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!context.mounted) return null;
      await WidgetsBinding.instance.endOfFrame;
      final render = key.currentContext?.findRenderObject();
      if (render is! RenderRepaintBoundary || !render.hasSize) {
        throw StateError('이미지를 준비하지 못했어요. 다시 눌러 주세요.');
      }
      final size = render.size;
      final ratio = math.min(3.0, math.min(16384 / math.max(size.width, size.height),
        math.sqrt(20000000 / (size.width * size.height))));
      if (ratio < 1) throw StateError('한 장으로 담기엔 이야기가 길어요. 본문을 줄여 주세요.');
      image = await render.toImage(pixelRatio: ratio);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('이미지를 만들지 못했어요. 다시 해 주세요.');
      return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    } finally {
      image?.dispose();
      entry.remove(); entry.dispose();
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: save
  /// 목적: 카드를 이미지로 저장한다. 사진 저장 권한("개굴책방" 앨범 포함)을
  ///       확인하고 없으면 요청한 뒤 `render`로 그려 앨범에 넣는다.
  /// 인자: context — 화면 위치
  ///       card — 저장할 카드 위젯
  ///       coverUrl — 표지 주소
  ///       frogAsset — 개굴이 그림 경로
  /// 반환: 없음. 권한·공간·형식·플러그인 문제는 안내 문구를 담은 `StateError`
  static Future<void> save(BuildContext context, {required Widget card,
      String coverUrl = '', required String frogAsset}) async {
    _checkPlatform('저장은');
    try {
      // → 외부 API: 기기 사진 저장소(gal). "개굴책방" 앨범에 넣으므로 앨범 권한을 본다
      if (!await Gal.hasAccess(toAlbum: true)) {
        await Gal.requestAccess(toAlbum: true);
        if (!await Gal.hasAccess(toAlbum: true)) {
          throw StateError('사진 저장 권한이 필요해요. 휴대폰 설정에서 허용해 주세요.');
        }
      }
      if (!context.mounted) return;
      final bytes = await render(context, card: card, coverUrl: coverUrl, frogAsset: frogAsset);
      if (bytes == null) return;
      // → 외부 API: 기기 사진 저장소(gal)
      await Gal.putImageBytes(bytes, name: 'gaegul_story_${DateTime.now().microsecondsSinceEpoch}', album: '개굴책방');
    } on GalException catch (error) {
      throw StateError(switch (error.type) {
        GalExceptionType.accessDenied => '사진 저장 권한이 필요해요. 휴대폰 설정에서 허용해 주세요.',
        GalExceptionType.notEnoughSpace => '휴대폰 저장 공간이 부족해요. 공간을 비운 뒤에 다시 저장해 주세요.',
        GalExceptionType.notSupportedFormat => '이미지 형식을 저장하지 못했어요. 다시 해 주세요.',
        GalExceptionType.unexpected => '사진을 저장하지 못했어요. 잠시 뒤에 다시 해 주세요.',
      });
    } on MissingPluginException {
      throw StateError('이미지 저장 기능을 불러오지 못했어요. 앱을 완전히 껐다가 다시 켜 주세요.');
    }
  }

  /// 작성: 2026-12-09 19:25 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: share
  /// 목적: 카드를 저장과 같은 그림으로 만들어 공유 시트(카카오톡·메시지 등)로
  ///       넘긴다. 그림은 앱 캐시 폴더 `share/`에 임시 파일로 두고, 하루 지난
  ///       임시 파일은 다음 공유 때 지운다. 사진 권한은 필요 없다.
  /// 인자: context — 화면 위치
  ///       card — 공유할 카드 위젯
  ///       coverUrl — 표지 주소
  ///       frogAsset — 개굴이 그림 경로
  /// 반환: 공유 시트에서 앱을 골랐으면 true, 닫았으면 false
  /// 근거: 기획 — 최종기획서 3장 이야기 카드 "공유", 13단계 지시 "공유하기"
  static Future<bool> share(BuildContext context, {required Widget card,
      String coverUrl = '', required String frogAsset}) async {
    _checkPlatform('공유는');
    try {
      final bytes = await render(context, card: card, coverUrl: coverUrl, frogAsset: frogAsset);
      if (bytes == null) return false;
      // → 외부 API: path_provider(앱 캐시 폴더)
      final dir = Directory('${(await getTemporaryDirectory()).path}/share');
      await dir.create(recursive: true);
      await _clearOld(dir);
      final file = File('${dir.path}/gaegul_story_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes, flush: true);
      // → 외부 API: share_plus(기기 공유 시트)
      final result = await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')], subject: '개굴책방 이야기 카드'));
      return result.status == ShareResultStatus.success;
    } on MissingPluginException {
      throw StateError('공유 기능을 불러오지 못했어요. 앱을 완전히 껐다가 다시 켜 주세요.');
    } on FileSystemException {
      throw StateError('공유할 이미지를 만들지 못했어요. 저장 공간을 확인해 주세요.');
    }
  }

  /// 작성: 2026-12-09 19:25 · 박건준
  /// 함수: _clearOld
  /// 목적: 공유 임시 폴더에서 하루 지난 파일을 지운다(실패는 무시).
  /// 인자: dir — 공유 임시 폴더
  static Future<void> _clearOld(Directory dir) async {
    final limit = DateTime.now().subtract(const Duration(days: 1));
    try {
      await for (final entity in dir.list()) {
        if (entity is File && (await entity.lastModified()).isBefore(limit)) await entity.delete();
      }
    } catch (_) { /* 지우지 못해도 공유는 이어 간다 */ }
  }
}
