import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// 작성: 기존 개발팀
/// 클래스: ProfilePhoto
/// 목적: 동그란 프로필 사진. `readingUsers/{uid}` 문서의 `avatarBase64`를
///       실시간으로 읽어 보여 주고, 없으면 `fallback`을 그린다.
///       보여 주기만 하며 눌러도 앨범이 열리지 않는다.
class ProfilePhoto extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: ProfilePhoto
  /// 목적: 프로필 사진 위젯을 만든다.
  /// 인자: uid — 사진을 읽을 사용자 id. null이면 바로 `fallback`
  ///       size — 지름(논리 픽셀)
  ///       fallback — 사진이 없거나 읽지 못하면 그릴 위젯
  ///       photoUrl — 쓰지 않는 값(아래 필드 설명)
  const ProfilePhoto({super.key, required this.uid, required this.size,
    required this.fallback, this.photoUrl});
  final String? uid;

  /// 예전 호출 코드와 맞추려고 남긴 값. Google 계정 사진은 기본 프로필로 쓰지
  /// 않으므로 화면에 쓰지 않는다
  final String? photoUrl;
  final double size;
  final Widget fallback;

  /// 작성: 기존 개발팀
  /// 함수: _image
  /// 목적: base64 문자열을 그림으로 바꿔 그린다.
  /// 인자: encoded — 저장된 base64 PNG. null이거나 비면 `fallback`
  /// 반환: 사진 위젯. 해석에 실패하면 `fallback`
  Widget _image(String? encoded) {
    if (encoded != null && encoded.isNotEmpty) {
      try {
        return Image.memory(base64Decode(encoded), fit: BoxFit.cover,
          gaplessPlayback: true, errorBuilder: (_, _, _) => fallback);
      } catch (_) { return fallback; }
    }
    return fallback;
  }

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 사용자 문서를 구독해 사진을 동그랗게 잘라 그린다.
  @override
  Widget build(BuildContext context) => ClipOval(child: SizedBox(
    width: size, height: size,
    child: uid == null ? fallback : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      key: ValueKey(uid),
      stream: FirebaseFirestore.instance.collection('readingUsers').doc(uid).snapshots(),
      builder: (_, snapshot) {
        final value = snapshot.data?.data()?['avatarBase64'];
        return _image(value is String ? value : null);
      })));
}
