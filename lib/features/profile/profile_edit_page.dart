import 'dart:convert';
import 'dart:ui' as ui;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'profile_photo.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_text.dart';
import '../../core/design/app_shapes.dart';
import '../auth/signup_store.dart';
import '../../core/data/user_repository.dart';

/// 작성: 2026-12-15 01:55 · 박건준
/// 변수: _inputRadius
/// 목적: 닉네임 입력칸 반경(r26, 피그마 배치값 표 "내 정보 수정", 15g).
const _inputRadius = BorderRadius.all(Radius.circular(26));

/// 작성: 2026-12-09 12:03 · 박건준
/// 함수: saveProfileName
/// 목적: 닉네임을 가입 정보(`users/{uid}.nickname`)와 Firebase 사용자 표시
///       이름에 함께 저장한다(12e 결정 3). 가입 정보를 먼저 바꾼다(규칙의
///       형식 검사에 걸리면 표시 이름도 그대로 둔다). 둘 다 같으면 아무것도
///       하지 않는다.
/// 인자: user — 로그인 사용자
///       name — 새 닉네임(앞뒤 공백을 뺀 값)
///       stored — 지금 가입 정보의 닉네임. 모르면 null(늘 저장한다)
///       repository — 사용자 저장소(테스트에서 바꿔 넣을 때만)
/// 반환: 없음
Future<void> saveProfileName(User user, String name, {String? stored, UserRepository? repository}) async {
  final nickname = name.trim();
  // → 로직 이동: UserRepository.saveNickname()
  if (stored != nickname) await (repository ?? UserRepository()).saveNickname(user.uid, nickname);
  if (user.displayName != nickname) await user.updateDisplayName(nickname);
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-08 23:50 · 박건준
/// 클래스: ProfileEditPage
/// 목적: 내 정보 수정 화면. 앨범에서 고른 사진과 닉네임(2~12자)을 저장한다.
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
  /// 수정: 2026-12-14 20:20 · 박건준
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
      if (mounted) setState(() => _error = '사진을 다시 골라 주세요.');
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
  /// 수정: 2026-12-14 20:20 · 박건준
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
      if (mounted) setState(() => _error = '사진을 불러오지 못했어요. 앨범 권한을 확인하거나 다른 사진을 골라 주세요.');
    } finally {
      await prefs?.remove(_pendingKey);
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: _save
  /// 목적: 사진과 닉네임을 저장하고 화면을 닫는다.
  ///       - 사진: `users/{uid}`에 `avatarBase64`, `avatarUpdatedAt`을
  ///         합쳐 쓴다(merge)
  ///       - 닉네임: 가입 정보(`users/{uid}`의 `nickname`)와 Firebase 사용자
  ///         표시 이름을 함께 바꾼다(`saveProfileName`, 12f)
  /// 반환: 없음. 성공하면 `true`로 화면을 닫고, 실패하면 무엇이 저장됐는지
  ///       문구로 알린다
  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (!_owner) { setState(() => _error = '다시 로그인한 뒤에 고쳐 주세요.'); return; }
    setState(() { _busy = true; _error = null; });
    bool photoSaved = false;
    try {
      final photo = _preview;
      if (photo != null) {
        // → 로직 이동: UserRepository.saveAvatar()
        await UserRepository().saveAvatar(widget.user.uid, base64Encode(photo));
        photoSaved = true;
      }
      if (!_owner) throw StateError('account-changed');
      // → 로직 이동: saveProfileName()
      await saveProfileName(widget.user, _name.text.trim());
      // → 로직 이동: MyPage._editName()
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = photoSaved
        ? '사진은 저장했는데 이름은 저장하지 못했어요. 다시 저장해 주세요.'
        : e is FirebaseException && e.code == 'permission-denied'
          ? '저장할 권한이 없어요. 다시 로그인해 주세요.'
          : '저장하지 못했어요. 인터넷 연결을 확인하고 다시 해 주세요.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 08:43 · 박건준
  /// 함수: build
  /// 목적: 사진 미리보기, 사진 고르기 버튼과 설명, 닉네임 입력(2~12자, 가입과
  ///       같은 규칙), 아래쪽 저장하기·취소 버튼을 그린다. 처리 중에는 뒤로
  ///       가기를 막는다. 버튼은 남는 높이 아래에 두고, 높이가 모자라면 화면
  ///       전체가 바깥 스크롤 하나로 움직인다(트리 모양은 같다).
  /// 근거: 기획 — 피그마 수정안 8장 "내 정보 수정"(캡처 12)
  @override
  Widget build(BuildContext context) => PopScope(canPop: !_busy,
    child: Scaffold(backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent,
        centerTitle: true,
        title: const Text('내 정보 수정', style: AppText.appBarTitle),
        leading: IconButton(onPressed: _busy ? null : () => Navigator.pop(context),
          tooltip: '뒤로', icon: const Icon(Icons.chevron_left, color: AppColors.black))),
      body: SafeArea(child: Form(key: _form, child: CustomScrollView(slivers: [
        SliverFillRemaining(hasScrollBody: false, child: Padding(
          // 사진 110, 입력칸 338×52 r26 `#7F7F7F`, 버튼 349×56(피그마 배치값 표
          // "내 정보 수정", 15g)
          padding: const EdgeInsets.fromLTRB(27, 0, 27, 21.5),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 100),
            // 고른 사진이 있으면 미리보기, 없으면 저장된 프로필 사진
            Center(child: _preview != null
              ? ClipOval(child: Image.memory(_preview!, width: 110, height: 110, fit: BoxFit.cover))
              : ProfilePhoto(uid: widget.user.uid, size: 110,
                  fallback: Image.asset(widget.avatarAsset, fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => const Icon(Icons.person, size: 70, color: AppColors.sage)))),
            const SizedBox(height: 30),
            Center(child: TextButton.icon(key: const ValueKey('profile-pick'), onPressed: _busy ? null : _pick,
              style: TextButton.styleFrom(foregroundColor: AppColors.primary),
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: const Text('앨범에서 사진 선택', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)))),
            const Text('내 프로필에 표시될 사진이에요.', textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.grayLight)),
            const SizedBox(height: 45),
            // 닉네임(2~12자, 가입 때와 같은 규칙 `nicknameError`). 338×52 @x 32.5(15h)
            Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: TextFormField(
              key: const ValueKey('profile-name'), controller: _name, enabled: !_busy,
              maxLength: 12, onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.black),
              decoration: InputDecoration(hintText: '변경할 닉네임을 입력해 주세요.', counterText: '',
                hintStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.grayLight),
                filled: true, fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 26, vertical: 17.5),
                suffixText: '${_name.text.characters.length}/12',
                suffixStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.grayLight),
                enabledBorder: const OutlineInputBorder(borderRadius: _inputRadius,
                  borderSide: BorderSide(color: AppColors.inputBorder)),
                focusedBorder: const OutlineInputBorder(borderRadius: _inputRadius,
                  borderSide: BorderSide(color: AppColors.primary)),
                disabledBorder: const OutlineInputBorder(borderRadius: _inputRadius,
                  borderSide: BorderSide(color: AppColors.buttonBorder)),
                errorBorder: const OutlineInputBorder(borderRadius: _inputRadius,
                  borderSide: BorderSide(color: AppColors.danger)),
                focusedErrorBorder: const OutlineInputBorder(borderRadius: _inputRadius,
                  borderSide: BorderSide(color: AppColors.danger))),
              validator: (value) => nicknameError(value ?? ''))),
            const Padding(padding: EdgeInsets.fromLTRB(10, 8, 8, 0), child: Text('2자 이상, 12자 이내로 입력할 수 있어요.',
              style: TextStyle(fontSize: 10, color: AppColors.grayNote))),
            if (_error != null) Padding(padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
              child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.dangerText))),
            // 버튼은 남는 높이 아래로 내린다
            const Spacer(),
            const SizedBox(height: 24),
            FilledButton(key: const ValueKey('profile-save'), onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(backgroundColor: AppColors.softButton, foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(AppShapes.mainButtonHeight), elevation: 0,
                shape: const RoundedRectangleBorder(borderRadius: AppShapes.r15)),
              child: Text(_busy ? '처리 중…' : '저장하기',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500))),
            const SizedBox(height: 10.5),
            TextButton(onPressed: _busy ? null : () => Navigator.pop(context),
              style: TextButton.styleFrom(foregroundColor: AppColors.black, minimumSize: const Size.fromHeight(44)),
              child: const Text('취소', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500))),
          ]))),
      ])))));
}
