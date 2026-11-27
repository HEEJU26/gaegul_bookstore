import 'dart:convert';
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'profile_photo.dart';

/// 작성: 기존 개발팀
/// 클래스: ProfileEditPage
/// 목적: 내 정보 수정 화면. 앨범에서 고른 사진과 닉네임을 저장한다.
///       저장하면 `true`를 돌려주며 닫힌다.
class ProfileEditPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: ProfileEditPage
  /// 목적: 수정 화면을 만든다.
  /// 인자: user — 수정할 로그인 사용자
  ///       avatarAsset — 사진이 없을 때 보일 기본 그림 경로
  const ProfileEditPage({super.key, required this.user, required this.avatarAsset});
  final User user;
  final String avatarAsset;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 입력·미리보기 상태를 가진 `_ProfileEditPageState`를 만든다.
  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

/// 작성: 기존 개발팀
/// 클래스: _ProfileEditPageState
/// 목적: 사진 고르기·미리보기, 닉네임 입력, 저장 진행 상태를 관리한다.
class _ProfileEditPageState extends State<ProfileEditPage> {
  /// 작성: 기존 개발팀
  /// 변수: _pendingKey
  /// 목적: 사진 고르는 중이라는 표시를 기기에 남길 때 쓰는 열쇠. 안드로이드가
  ///       앨범을 여는 사이 앱을 종료했다가 다시 켜면 고른 사진을 되찾는 데
  ///       쓴다.
  static const _pendingKey = 'profile_gallery_pending_uid';

  /// 작성: 기존 개발팀
  /// 변수: _paper, _sage
  /// 목적: 수정 화면 색.
  static const _paper = Color(0xFFFAF7EF); // 바탕
  static const _sage = Color(0xFF96A77B); // 강조(버튼)

  /// 닉네임 입력칸. Firebase 사용자 표시 이름으로 채워 시작한다
  late final _name = TextEditingController(text: widget.user.displayName ?? '');

  /// 닉네임 검사에 쓰는 폼 열쇠
  final _form = GlobalKey<FormState>();

  /// 앨범 열기 도구
  final _picker = ImagePicker();

  /// 저장할 192×192 PNG 미리보기. 고르기 전이면 null
  Uint8List? _preview;

  /// 사진 복구·고르기·저장 중이면 true. 처음에는 복구 확인 때문에 true다
  bool _busy = true;

  /// 마지막 오류 문구
  String? _error;

  /// 작성: 기존 개발팀
  /// 함수: _owner
  /// 목적: 지금 로그인 계정이 수정 대상 사용자인지 알려 준다.
  bool get _owner => FirebaseAuth.instance.currentUser?.uid == widget.user.uid;

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 화면을 열면 잃어버린 사진 고르기 결과가 있는지 확인한다.
  @override
  void initState() { super.initState(); _recover(); }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 닉네임 입력칸을 정리한다.
  @override
  void dispose() { _name.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 함수: _recover
  /// 목적: 안드로이드에서 앨범을 여는 사이 앱이 종료됐다면, 그때 고른 사진을
  ///       되찾아 미리보기로 만든다. 이 사용자가 고르던 중이었을 때만 한다.
  /// 반환: 없음. 실패하면 다시 고르라는 문구를 띄운다
  Future<void> _recover() async {
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getString(_pendingKey) == widget.user.uid && _owner) {
          final response = await _picker.retrieveLostData();
          await prefs.remove(_pendingKey);
          final files = response.files;
          if (files != null && files.isNotEmpty) await _prepare(files.first);
          if (response.exception != null) throw response.exception!;
        }
      }
    } catch (_) {
      if (mounted) setState(() => _error = '사진을 다시 선택해 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _prepare
  /// 목적: 고른 사진의 가운데를 정사각형으로 잘라 192×192 PNG로 줄인다.
  /// 인자: file — 고른 사진 파일
  /// 반환: 없음. 결과는 `_preview`. PNG가 150,000바이트를 넘으면 `StateError`
  /// 근거: 미확인 — 192×192 크기와 150,000바이트 상한(Firestore 문서 하나의
  ///       최대 크기는 1MiB)
  Future<void> _prepare(XFile file) async {
    final bytes = await file.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 512);
    ui.Image? source;
    ui.Image? thumbnail;
    ui.Picture? picture;
    try {
      source = (await codec.getNextFrame()).image;
      final side = source.width < source.height ? source.width : source.height;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImageRect(source,
        Rect.fromLTWH((source.width - side) / 2, (source.height - side) / 2,
          side.toDouble(), side.toDouble()),
        const Rect.fromLTWH(0, 0, 192, 192), Paint()..filterQuality = FilterQuality.high);
      picture = recorder.endRecording();
      thumbnail = await picture.toImage(192, 192);
      final data = await thumbnail.toByteData(format: ui.ImageByteFormat.png);
      if (data == null || data.lengthInBytes > 150000) {
        throw StateError('image-too-large');
      }
      if (mounted && _owner) {
        setState(() => _preview = data.buffer.asUint8List(
        data.offsetInBytes, data.lengthInBytes));
      }
    } finally {
      thumbnail?.dispose(); picture?.dispose(); source?.dispose(); codec.dispose();
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _pick
  /// 목적: 앨범을 열어 사진을 고르고 미리보기를 만든다. 고르는 동안 기기에
  ///       고르는 중 표시(`_pendingKey`)를 남기고 끝나면 지운다.
  /// 반환: 없음. 실패하면 권한 확인 안내를 띄운다
  Future<void> _pick() async {
    if (_busy || !_owner) return;
    setState(() { _busy = true; _error = null; });
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pendingKey, widget.user.uid);
      // → 외부 API: 기기 앨범(image_picker)
      final file = await _picker.pickImage(source: ImageSource.gallery,
        maxWidth: 1024, maxHeight: 1024, imageQuality: 85);
      if (file != null && mounted && _owner) await _prepare(file);
    } catch (_) {
      if (mounted) setState(() => _error = '사진을 불러오지 못했어요. 앨범 접근 권한을 확인하거나 다른 사진을 선택해 주세요.');
    } finally {
      await prefs?.remove(_pendingKey);
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _save
  /// 목적: 사진과 닉네임을 저장하고 화면을 닫는다.
  ///       - 사진: `readingUsers/{uid}`에 `avatarBase64`, `avatarUpdatedAt`을
  ///         합쳐 쓴다(merge)
  ///       - 닉네임: Firebase 사용자 표시 이름만 바꾼다. 가입 정보
  ///         (`readingProfiles`)의 닉네임은 바꾸지 않는다
  /// 반환: 없음. 성공하면 `true`로 화면을 닫고, 실패하면 무엇이 저장됐는지
  ///       문구로 알린다
  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (!_owner) { setState(() => _error = '다시 로그인한 후 수정해 주세요.'); return; }
    setState(() { _busy = true; _error = null; });
    bool photoSaved = false;
    try {
      final photo = _preview;
      if (photo != null) {
        await FirebaseFirestore.instance.collection('readingUsers').doc(widget.user.uid).set({
          'avatarBase64': base64Encode(photo),
          'avatarUpdatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        photoSaved = true;
      }
      if (!_owner) throw StateError('account-changed');
      final name = _name.text.trim();
      if (name != widget.user.displayName) await widget.user.updateDisplayName(name);
      // → 로직 이동: MyPage._editName()
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = photoSaved
        ? '사진은 저장됐지만 이름을 저장하지 못했어요. 다시 저장해 주세요.'
        : e is FirebaseException && e.code == 'permission-denied'
          ? '저장 권한이 없어요. 프로필 사진용 Firestore 규칙이 적용됐는지 확인해 주세요.'
          : '저장하지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 사진 미리보기, 사진 고르기 버튼, 닉네임 입력, 저장·취소 버튼을
  ///       그린다. 처리 중에는 뒤로 가기를 막는다.
  @override
  Widget build(BuildContext context) => PopScope(canPop: !_busy,
    child: Scaffold(backgroundColor: _paper,
      appBar: AppBar(backgroundColor: _paper, title: const Text('내 정보 수정'),
        leading: IconButton(onPressed: _busy ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.chevron_left))),
      body: SafeArea(child: Form(key: _form, child: ListView(
        padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 20),
          // 고른 사진이 있으면 미리보기, 없으면 저장된 프로필 사진
          Center(child: _preview != null
            ? ClipOval(child: Image.memory(_preview!, width: 100, height: 100, fit: BoxFit.cover))
            : ProfilePhoto(uid: widget.user.uid, size: 100, photoUrl: widget.user.photoURL,
                fallback: Image.asset(widget.avatarAsset, fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(Icons.person, size: 70, color: _sage)))),
          Center(child: TextButton.icon(onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.photo_library_outlined), label: const Text('앨범에서 사진 선택'))),
          const Text('사진의 가운데 부분이 동그랗게 표시돼요.\n저장을 눌러야 변경한 사진이 적용돼요.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 28),
          // 닉네임(1~20자). 가입 때 규칙(2~12자)과 다르다
          TextFormField(controller: _name, enabled: !_busy, maxLength: 20,
            decoration: const InputDecoration(labelText: '닉네임', border: OutlineInputBorder()),
            validator: (value) => value == null || value.trim().isEmpty ? '닉네임을 입력해 주세요.' : null),
          const SizedBox(height: 16),
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 16),
            child: Text(_error!, style: const TextStyle(color: Colors.red))),
          FilledButton(onPressed: _busy ? null : _save,
            style: FilledButton.styleFrom(backgroundColor: _sage, minimumSize: const Size.fromHeight(48)),
            child: Text(_busy ? '처리 중…' : '저장')),
          TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('취소')),
        ])))));
}
