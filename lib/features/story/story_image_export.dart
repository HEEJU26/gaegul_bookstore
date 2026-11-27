import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'story_card.dart' show storyBackground, storyGreen;

/// 작성: 기존 개발팀
/// 클래스: StoryImageExport
/// 목적: 이야기 카드를 PNG로 그려 휴대폰 사진에 저장한다.
class StoryImageExport {
  /// 작성: 기존 개발팀
  /// 함수: save
  /// 목적: 카드를 이미지로 저장한다.
  ///       1. 사진 저장 권한을 확인하고 없으면 요청한다
  ///       2. 개굴이 그림과 표지들을 한꺼번에 미리 읽는다(각 8초, 실패하면 대체
  ///          그림)
  ///       3. 화면 위에 너비 320의 카드를 따로 그려 전체 높이를 담는다
  ///       4. 최대 3배, 한 변 16,384px, 2,000만 화소 안에서 PNG로 만들어 저장한다
  /// 인자: context — 화면 위치
  ///       card — 저장할 카드 위젯
  ///       coverUrl — 표지 주소
  ///       coverUrls — 추가 표지 주소들(이달의 이야기 카드)
  ///       frogAsset — 개굴이 그림 경로
  /// 반환: 없음. 권한·공간·형식·플러그인 문제는 안내 문구를 담은 `StateError`
  /// 근거: 미확인 — 최대 배율 3, 한 변 16,384px, 2,000만 화소
  static Future<void> save(BuildContext context, {required Widget card,
      String coverUrl = '', Iterable<String> coverUrls = const [], required String frogAsset}) async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS)) {
      throw StateError('이미지 저장은 안드로이드·아이폰 앱에서 이용해 주세요.');
    }
    try {
      // → 외부 API: 기기 사진 저장소(gal)
      if (!await Gal.hasAccess()) {
        await Gal.requestAccess();
        if (!await Gal.hasAccess()) {
          throw StateError('사진 저장 권한이 필요해요. 휴대폰 설정에서 허용해 주세요.');
        }
      }
      if (!context.mounted) return;
      final providers = <ImageProvider>[AssetImage(frogAsset)];
      final urls = {coverUrl, ...coverUrls}
        .map((url) => url.trim().replaceFirst('http://', 'https://')).toSet();
      for (final url in urls) {
        final uri = Uri.tryParse(url);
        if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
          providers.add(NetworkImage(url));
        }
      }
      // 이달의 이야기 카드는 표지가 여럿이다. 다섯 개를 하나씩 기다리지 않고
      // 보이는 그림을 모두 한꺼번에 기다린 뒤 그린다.
      await Future.wait<void>(providers.map((provider) async {
        if (!context.mounted) return;
        // 실패하면 화면에 보이는 것과 같은 대체 표지·그림으로 저장한다
        try {
          await precacheImage(provider, context, onError: (_, _) {}).timeout(const Duration(seconds: 8));
        } catch (_) { /* 카드의 대체 그림을 그대로 쓴다 */ }
      }));
      if (!context.mounted) return;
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
              child: RepaintBoundary(key: key, child: Material(color: storyBackground,
                child: card)))),
            const Positioned.fill(child: AbsorbPointer(child: ColoredBox(color: storyBackground,
              child: Center(child: CircularProgressIndicator(color: storyGreen))))),
          ]))))));
      ui.Image? image;
      overlay.insert(entry);
      try {
        await WidgetsBinding.instance.endOfFrame;
        if (!context.mounted) return;
        await WidgetsBinding.instance.endOfFrame;
        final render = key.currentContext?.findRenderObject();
        if (render is! RenderRepaintBoundary || !render.hasSize) {
          throw StateError('이미지를 준비하지 못했어요. 다시 눌러 주세요.');
        }
        final size = render.size;
        final ratio = math.min(3.0, math.min(16384 / math.max(size.width, size.height),
          math.sqrt(20000000 / (size.width * size.height))));
        if (ratio < 1) throw StateError('한 장으로 저장하기에는 이야기가 길어요. 본문을 줄여 주세요.');
        image = await render.toImage(pixelRatio: ratio);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        if (bytes == null) throw StateError('이미지를 만들지 못했어요. 다시 시도해 주세요.');
        // → 외부 API: 기기 사진 저장소(gal)
        await Gal.putImageBytes(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          name: 'gaegul_story_${DateTime.now().microsecondsSinceEpoch}');
      } finally {
        image?.dispose();
        entry.remove(); entry.dispose();
      }
    } on GalException catch (error) {
      throw StateError(switch (error.type) {
        GalExceptionType.accessDenied => '사진 저장 권한이 필요해요. 휴대폰 설정에서 허용해 주세요.',
        GalExceptionType.notEnoughSpace => '휴대폰 저장 공간이 부족해요. 공간을 확보한 뒤 다시 저장해 주세요.',
        GalExceptionType.notSupportedFormat => '이미지 형식을 저장하지 못했어요. 다시 시도해 주세요.',
        GalExceptionType.unexpected => '사진을 저장하지 못했어요. 잠시 뒤 다시 시도해 주세요.',
      });
    } on MissingPluginException {
      throw StateError('이미지 저장 기능을 불러오지 못했어요. 앱을 완전히 종료한 뒤 다시 실행해 주세요.');
    }
  }
}
