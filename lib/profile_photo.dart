import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// 표시 전용: 사진을 눌러도 앨범이 열리지 않습니다.
class ProfilePhoto extends StatelessWidget {
  const ProfilePhoto({super.key, required this.uid, required this.size,
    required this.fallback, this.photoUrl});
  final String? uid;
  // 기존 호출 코드 호환용. 구글 사진은 기본 프로필로 사용하지 않습니다.
  final String? photoUrl;
  final double size;
  final Widget fallback;

  Widget _image(String? encoded) {
    if (encoded != null && encoded.isNotEmpty) {
      try {
        return Image.memory(base64Decode(encoded), fit: BoxFit.cover,
          gaplessPlayback: true, errorBuilder: (_, __, ___) => fallback);
      } catch (_) { return fallback; }
    }
    return fallback;
  }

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
