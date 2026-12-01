import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'features/auth/signup_flow.dart';
import 'features/auth/signup_store.dart';
import 'firebase_options.dart';
import 'features/auth/social_auth.dart';
import 'app/app_shell.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'core/design/app_colors.dart';
import 'core/design/app_theme.dart';
import 'core/config/remote_settings.dart';
import 'core/server/server_api.dart';

/// 작성: 2026-12-02 00:18 · 박건준
/// 변수: appCheckDebug
/// 목적: 출시 빌드에서도 App Check 디버그 제공자를 쓸지(실행 값
///       `APP_CHECK_DEBUG`, 기본 false). 폰에 직접 설치하는 테스트 APK는 Play
///       스토어 앱이 아니라 Play Integrity 토큰을 받지 못해 true로 빌드한다.
///       출시 빌드(15)에서는 false다.
/// 근거: 기획 — 12b 결정 "테스트 빌드의 App Check"
const appCheckDebug = bool.fromEnvironment('APP_CHECK_DEBUG');

/// 작성: 기존 개발팀
/// 수정: 2026-12-02 00:18 · 박건준
/// 함수: main
/// 목적: Firebase, 오류 보고(Crashlytics), App Check, 카카오 SDK를 준비한 뒤
///       앱을 띄운다. Remote Config는 기다리지 않고 가져온다.
/// 근거: 표준 — Firebase App Check 문서. 디버그 빌드(또는
///       `APP_CHECK_DEBUG`)는 debug provider, 출시 빌드는 Android Play
///       Integrity, iOS App Attest(지원하지 않는 기기는 DeviceCheck)로 기기를
///       확인한다
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // → 로직 이동: _setUpCrashReports()
  await _setUpCrashReports();
  // → 외부 API: Firebase App Check
  await FirebaseAppCheck.instance.activate(
    providerAndroid: kDebugMode || appCheckDebug
        ? const AndroidDebugProvider()
        : const AndroidPlayIntegrityProvider(),
    providerApple: kDebugMode || appCheckDebug
        ? const AppleDebugProvider()
        : const AppleAppAttestWithDeviceCheckFallbackProvider(),
  );
  // → 로직 이동: SocialAuth.initKakao()
  await SocialAuth.initKakao();
  // → 로직 이동: RemoteSettings.load()
  unawaited(RemoteSettings.load());
  runApp(const BookApp());
}

/// 작성: 2026-11-29 16:16 · 박건준
/// 함수: _setUpCrashReports
/// 목적: 앱 오류를 Crashlytics에 보낸다.
///       - Flutter 화면 오류(`FlutterError.onError`)와 비동기 오류
///         (`PlatformDispatcher.instance.onError`)를 치명 오류로 기록한다
///       - 디버그 빌드에서는 수집을 끄고, 오류는 지금처럼 콘솔에만 보인다
/// 반환: 없음
/// 근거: 표준 — Firebase Crashlytics Flutter 문서
Future<void> _setUpCrashReports() async {
  final crashlytics = FirebaseCrashlytics.instance;
  // → 외부 API: Firebase Crashlytics
  await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);
  if (kDebugMode) return;
  FlutterError.onError = crashlytics.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    crashlytics.recordError(error, stack, fatal: true);
    return true;
  };
}

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:02 · 박건준
/// 클래스: BookApp
/// 목적: 앱 전체 틀. 테마(`AppTheme`)를 정하고 시작 화면(`SplashScreen`)을
///       첫 화면으로 둔다.
class BookApp extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:33 · 박건준
  /// 함수: BookApp
  /// 목적: 앱 틀을 만든다.
  const BookApp({super.key});

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:54 · 박건준
  /// 함수: build
  /// 목적: 테마를 적용한 `MaterialApp`을 만든다.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '개굴책방',
      // → 로직 이동: AppTheme.light()
      theme: AppTheme.light(),

      // → 로직 이동: SplashScreen()
      home: const SplashScreen(),
    );
  }
}

/// 작성: 기존 개발팀
/// 클래스: HomePage
/// 목적: 로그인 상태를 지켜보다가 로그아웃 상태면 로그인 화면(`AuthPage`),
///       로그인 상태면 가입 확인(`SignupGate`)을 보여 준다.
class HomePage extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:33 · 박건준
  /// 함수: HomePage
  /// 목적: 로그인 상태 분기 화면을 만든다.
  const HomePage({super.key});
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:33 · 박건준
  /// 함수: build
  /// 목적: Firebase 로그인 상태가 바뀔 때마다 보여 줄 화면을 고른다.
  @override Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(), initialData: FirebaseAuth.instance.currentUser,
    builder: (context, snapshot) {
      // → 로직 이동: AuthPage()
      if (snapshot.data == null) return const AuthPage();
      final user = snapshot.data!;
      // → 로직 이동: SignupGate()
      return SignupGate(key: ValueKey(user.uid), uid: user.uid);
    });
}

/// 작성: 기존 개발팀
/// 수정: 2026-11-27 21:33 · 박건준
/// 함수: _openHome
/// 목적: 쌓인 화면을 모두 지우고 `HomePage`부터 다시 시작한다. 가입 완료,
///       다시 로그인할 때 쓴다.
/// 인자: context — 화면 이동에 쓸 위치
/// 반환: 없음. 루트 Navigator의 화면 기록이 `HomePage` 하나로 바뀐다
void _openHome(BuildContext context) {
  // → 로직 이동: HomePage()
  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil<void>(
    MaterialPageRoute(builder: (_) => const HomePage()), (_) => false);
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 19:51 · 박건준
/// 클래스: AuthPage
/// 목적: 로그인 화면. 카카오·구글로 시작하기 버튼 두 개와 가입 안내를 보여
///       준다(Apple 로그인은 없다).
/// 근거: 피그마 01 로그인 화면, 기획 — 12단계 결정 "로그인 방식은 Google·카카오"
class AuthPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:33 · 박건준
  /// 함수: AuthPage
  /// 목적: 로그인 화면을 만든다.
  const AuthPage({super.key});
  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 로그인 진행 상태를 가진 `_AuthPageState`를 만든다.
  @override State<AuthPage> createState() => _AuthPageState();
}
/// 작성: 기존 개발팀
/// 수정: 2026-12-01 19:51 · 박건준
/// 클래스: _AuthPageState
/// 목적: 로그인 버튼의 진행 중 표시와 오류 문구를 관리한다.
class _AuthPageState extends State<AuthPage> {
  /// 작성: 2026-12-01 19:51 · 박건준
  /// 변수: _kakaoYellow
  /// 목적: 카카오 로그인 버튼 배경색.
  /// 근거: 표준 — Kakao Developers 디자인 가이드 "카카오 로그인 버튼"(#FEE500,
  ///       글자 검정 85%)
  static const _kakaoYellow = Color(0xFFFEE500);

  /// 로그인 요청 중인 방식(kakao·google). null이면 대기 중이다
  String? _busy;
  /// 마지막 로그인 실패 문구. 다시 시도하면 null로 비운다
  String? _error;
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 00:03 · 박건준
  /// 함수: _login
  /// 목적: 고른 방식으로 로그인하고 성공하면 `HomePage`부터 다시 시작한다.
  ///       사용자가 로그인 창을 닫은 경우는 오류를 보여 주지 않는다.
  /// 인자: method — kakao·google
  /// 반환: 없음. 실패하면 `_error`에 안내 문구를 채운다
  Future<void> _login(String method) async {
    if (_busy != null) return;
    setState(() { _busy = method; _error = null; });
    try {
      // → 로직 이동: SocialAuth.kakao() 또는 SocialAuth.google()
      final result = method == 'kakao' ? await SocialAuth.kakao() : await SocialAuth.google();
      final user = result.user;
      if (user == null) throw StateError('로그인 정보를 확인하지 못했어요.');
      if (!mounted) return;
      // → 로직 이동: HomePage()
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil<void>(
        MaterialPageRoute(builder: (_) => const HomePage()), (_) => false);
    } on ServerException catch (e) {
      // 로그인 화면은 존댓말이다. 카카오 확인 거절(서버 존댓말 문구)만 그대로 보인다
      if (mounted) {
        setState(() => _error = switch (e.code) {
          'permission-denied' || 'unauthenticated' => e.message,
          'resource-exhausted' => '로그인 시도가 많아요. 1분 뒤에 다시 시도해 주세요.',
          _ => '로그인을 마치지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.',
        });
      }
    } catch (e) {
      if (!mounted || SocialAuth.isCanceled(e)) return;
      setState(() => _error = method == 'kakao' ? '카카오 로그인을 마치지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.'
          : '구글 로그인 설정과 인터넷 연결을 확인해 주세요.');
    } finally { if (mounted) setState(() => _busy = null); }
  }
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 19:51 · 박건준
  /// 함수: build
  /// 목적: 로그인 화면을 그린다. 화면이 작으면 세로로 스크롤된다.
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: AppColors.background,
    appBar: AppBar(title: const Text('개굴책방'), centerTitle: true, automaticallyImplyLeading: false),
    // 작은 화면에서도 버튼까지 내려갈 수 있게 스크롤로 감싼다
    body: SafeArea(child: LayoutBuilder(builder: (context, bounds) => SingleChildScrollView(
      child: ConstrainedBox(constraints: BoxConstraints(minHeight: bounds.maxHeight),
        child: Padding(padding: const EdgeInsets.all(28), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 36),
          const Text('간편로그인 후\n이용이 가능합니다.', style: TextStyle(fontSize: 29, height: 1.5, color: AppColors.inkBrown)),
          const SizedBox(height: 42),
          // 책 읽는 개굴이 그림. 파일이 없으면 책 아이콘으로 대신한다
          Image.asset('assets/images/frog_reading.png', height: 155, fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(Icons.auto_stories_outlined, size: 100, color: AppColors.sageLight)),
          const SizedBox(height: 48),
          FilledButton(onPressed: _busy != null ? null : () => _login('kakao'),
            style: FilledButton.styleFrom(backgroundColor: _kakaoYellow, foregroundColor: Colors.black87,
              disabledBackgroundColor: _kakaoYellow.withValues(alpha: 0.6), minimumSize: const Size.fromHeight(52)),
            child: Text(_busy == 'kakao' ? '로그인 중…' : '카카오 계정으로 시작하기')),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _busy != null ? null : () => _login('google'),
            style: OutlinedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black87,
              minimumSize: const Size.fromHeight(52)),
            child: Text(_busy == 'google' ? '로그인 중…' : '구글 계정으로 시작하기')),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 16),
            child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
          const SizedBox(height: 18),
          const Text('처음 시작하면 약관 동의와 닉네임·책 취향 설정을 거쳐요.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.inkBrown)),
        ])))))));
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 19:58 · 박건준
/// 클래스: SignupGate
/// 목적: 로그인한 사용자가 가입 절차를 마쳤는지 확인해 다음 화면을 고른다.
///       - 필수 동의(지금 버전)·닉네임·가입 완료 시각이 모두 있으면 앱 본
///         화면(`AppShell`)
///       - 아니면 가입 절차(`SignupFlow`, 저장한 단계부터 이어서)
///       - 확인 중이거나 실패하면 대기·다시 시도 화면
/// 근거: 기획 — 12단계 결정 "가입 상태 확인(`SignupGate`)"
class SignupGate extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:33 · 박건준
  /// 함수: SignupGate
  /// 목적: 가입 확인 화면을 만든다.
  /// 인자: uid — 로그인한 사용자 id
  const SignupGate({super.key, required this.uid});
  final String uid;
  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 가입 확인 상태를 가진 `_SignupGateState`를 만든다.
  @override State<SignupGate> createState() => _SignupGateState();
}
/// 작성: 기존 개발팀
/// 수정: 2026-12-01 19:58 · 박건준
/// 클래스: _SignupGateState
/// 목적: 가입 정보를 읽어 화면 분기에 쓸 상태를 관리한다.
class _SignupGateState extends State<SignupGate> {
  /// 읽은 가입 정보. 확인 전이면 null
  SignupState? _state;
  /// 가입 정보 확인 실패 문구. 확인 중이거나 성공하면 null
  String? _error;
  /// 가입 정보를 읽는 중이면 true
  bool _loading = true;
  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 화면이 처음 만들어질 때 가입 정보를 읽기 시작한다.
  @override void initState() { super.initState(); _load(); }
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 19:58 · 박건준
  /// 함수: _load
  /// 목적: 가입 정보를 읽어 `_state`를 채운다. 읽는 사이 로그인 계정이
  ///       바뀌었으면 결과를 버린다.
  /// 반환: 없음. 실패하면 `_error`에 안내 문구를 채운다
  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      // → 로직 이동: SignupStore.load()
      final state = await SignupStore().load(widget.uid);
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) return;
      setState(() => _state = state);
    } catch (e) { if (mounted) setState(() => _error = signupError(e)); }
    finally { if (mounted) setState(() => _loading = false); }
  }
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 19:58 · 박건준
  /// 함수: build
  /// 목적: 가입 상태에 따라 본 화면, 가입 절차, 대기·다시 시도 화면 중 하나를
  ///       보여 준다.
  @override Widget build(BuildContext context) {
    final state = _state;
    if (state != null && state.isComplete) {
      // → 로직 이동: AppShell()
      return AppShell(key: ValueKey(widget.uid),
      onLogin: () async { _openHome(context); },
      onLogout: SocialAuth.signOut);
    }
    if (state != null) {
      // → 로직 이동: SignupFlow()
      return SignupFlow(uid: widget.uid, initial: state,
      onDone: () => _openHome(context));
    }
    // 확인 중이면 진행 표시, 실패하면 다시 시도·로그인 화면 버튼
    return Scaffold(backgroundColor: AppColors.background, body: SafeArea(child: Center(child: Padding(
      padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_loading) const CircularProgressIndicator()
        else ...[
          Text(_error ?? '가입 정보를 확인하고 있어요.', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: _load, child: const Text('다시 시도')),
          TextButton(onPressed: () async {
            await SocialAuth.signOut();
            if (!context.mounted) return;
            // → 로직 이동: AuthPage()
            Navigator.of(context).pushAndRemoveUntil<void>(MaterialPageRoute(builder: (_) => const AuthPage()), (_) => false);
          }, child: const Text('로그인 화면으로')),
        ],
      ])))));
  }
}

/// 작성: 기존 개발팀
/// 클래스: SplashScreen
/// 목적: 앱을 켜면 처음 보이는 시작 화면. 3초 뒤 `HomePage`로 넘어간다.
class SplashScreen extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:33 · 박건준
  /// 함수: SplashScreen
  /// 목적: 시작 화면을 만든다.
  const SplashScreen({super.key});
  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 이동 시점을 관리하는 `_SplashScreenState`를 만든다.
  @override State<SplashScreen> createState() => _SplashScreenState();
}
/// 작성: 기존 개발팀
/// 클래스: _SplashScreenState
/// 목적: 시작 그림을 보여 주고 정해진 시간 뒤 홈으로 넘긴다.
class _SplashScreenState extends State<SplashScreen> {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:33 · 박건준
  /// 함수: initState
  /// 목적: 첫 화면을 그린 다음부터 3초를 센 뒤 `HomePage`로 바꾼다.
  /// 근거: 미확인 — 시작 화면 3초 유지
  @override
  void initState() {
    super.initState();

    // 시작 화면을 한 번 그린 뒤부터 시간을 잰다
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(seconds: 3));

      if (!mounted) return;

      // → 로직 이동: HomePage()
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(builder: (_) => const HomePage()),
      );
    });
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 시작 그림 한 장을 화면 가운데에 맞춰 그린다.
  @override
  Widget build(BuildContext context) {
    // 기준 그림에 로고·손글씨 제목·소개 문구가 모두 들어 있다.
    // 그릴 때만 잘라 내고 원본 PNG는 바꾸지 않는다.
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: Semantics(
            label: '개굴책방. 책이 있는, 더 특별한 하루.',
            image: true,
            // 화면 크기와 상관없이 280×579 영역을 비율 그대로 맞춘다
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: 280,
                height: 579,
                child: ClipRect(
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      // 원본 그림(382×701)에서 가운데 280×579만 보이게 옮긴다
                      Positioned(
                        left: -49,
                        top: -85,
                        width: 382,
                        height: 701,
                        child: Image.asset(
                          'assets/images/splash_reference.png',
                          width: 382,
                          height: 701,
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.high,
                          excludeFromSemantics: true,
                          errorBuilder: (context, error, stackTrace) {
                            debugPrint('Splash artwork could not load: $error');
                            return const Center(
                              child: Text('시작 화면 이미지를 불러오지 못했어요.'),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
