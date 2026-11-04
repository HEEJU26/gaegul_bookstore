import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'story_card.dart' show storyBackground, storyGreen;

class StoryImageExport {
  static Future<void> save(BuildContext context, {required Widget card,
      String coverUrl = '', Iterable<String> coverUrls = const [], required String frogAsset}) async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS)) {
      throw StateError('이미지 저장은 안드로이드·아이폰 앱에서 이용해 주세요.');
    }
    try {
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
      // Monthly cards have several covers. Wait for all visible images before
      // capturing, without making five slow requests wait one after another.
      await Future.wait<void>(providers.map((provider) async {
        if (!context.mounted) return;
        // On failure the same visible cover/character fallback is exported.
        try {
          await precacheImage(provider, context, onError: (_, __) {}).timeout(const Duration(seconds: 8));
        } catch (_) { /* Keep the card's fallback. */ }
      }));
      if (!context.mounted) return;
      final overlay = Overlay.of(context, rootOverlay: true);
      final theme = Theme.of(context);
      final media = MediaQuery.of(context);
      final key = GlobalKey();
      // A separately painted full-height boundary avoids capturing only the
      // viewport or losing the card after the user scrolls down to the button.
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
