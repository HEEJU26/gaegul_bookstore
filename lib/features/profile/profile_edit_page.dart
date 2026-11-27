import 'dart:convert';
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'profile_photo.dart';

class ProfileEditPage extends StatefulWidget {
  const ProfileEditPage({super.key, required this.user, required this.avatarAsset});
  final User user;
  final String avatarAsset;
  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends State<ProfileEditPage> {
  static const _pendingKey = 'profile_gallery_pending_uid';
  static const _paper = Color(0xFFFAF7EF);
  static const _sage = Color(0xFF96A77B);
  late final _name = TextEditingController(text: widget.user.displayName ?? '');
  final _form = GlobalKey<FormState>();
  final _picker = ImagePicker();
  Uint8List? _preview;
  bool _busy = true;
  String? _error;
  bool get _owner => FirebaseAuth.instance.currentUser?.uid == widget.user.uid;

  @override
  void initState() { super.initState(); _recover(); }
  @override
  void dispose() { _name.dispose(); super.dispose(); }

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

  Future<void> _pick() async {
    if (_busy || !_owner) return;
    setState(() { _busy = true; _error = null; });
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pendingKey, widget.user.uid);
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

  @override
  Widget build(BuildContext context) => PopScope(canPop: !_busy,
    child: Scaffold(backgroundColor: _paper,
      appBar: AppBar(backgroundColor: _paper, title: const Text('내 정보 수정'),
        leading: IconButton(onPressed: _busy ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.chevron_left))),
      body: SafeArea(child: Form(key: _form, child: ListView(
        padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 20),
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
