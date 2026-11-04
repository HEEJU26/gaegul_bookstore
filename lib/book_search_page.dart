import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'library_flow.dart';

/// 예전 BookSearchPage() 진입점도 같은 카카오 검색 화면을 엽니다.
class BookSearchPage extends StatelessWidget {
  const BookSearchPage({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    initialData: FirebaseAuth.instance.currentUser,
    builder: (context, snapshot) {
      final uid = snapshot.data?.uid;
      if (uid == null) {
        return Scaffold(
          appBar: AppBar(title: const Text('책 등록')),
          body: const Center(child: Text('홈에서 로그인한 뒤 책을 등록해 주세요.')),
        );
      }
      return ShelfSearchPage(key: ValueKey(uid), uid: uid);
    },
  );
}
