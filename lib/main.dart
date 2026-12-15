import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'features/auth/signup_flow.dart';
import 'features/auth/signup_store.dart';
import 'firebase_options.dart';
import 'features/auth/login_brand.dart';
import 'features/auth/social_auth.dart';
import 'app/app_shell.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'core/design/app_colors.dart';
import 'core/design/app_text.dart';
import 'core/design/app_theme.dart';
import 'core/design/design_scale.dart';
import 'core/widgets/app_artwork.dart';
import 'core/config/remote_settings.dart';
import 'core/data/draft_store.dart';
import 'core/server/server_api.dart';
import 'core/widgets/app_bar_title.dart';

/// 작성: 2026-12-02 00:18 · 박건준
/// 변수: appCheckDebug
/// 목적: 출시 빌드에서도 App Check 디버그 제공자를 쓸지(실행 값
///       `APP_CHECK_DEBUG`, 기본 false). 폰에 직접 설치하는 테스트 APK는 Play
///       스토어 앱이 아니라 Play Integrity 토큰을 받지 못해 true로 빌드한다.
///       출시 빌드(15)에서는 false다.
/// 근거: 기획 — 12b 결정 "테스트 빌드의 App Check"
const appCheckDebug = bool.fromEnvironment('APP_CHECK_DEBUG');

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 19:33 · 박건준
/// 함수: main
/// 목적: Firebase, 오류 보고(Crashlytics), App Check, 카카오 SDK를 준비한 뒤
///       앱을 띄운다. Remote Config와 7일 지난 임시 글 지우기는 기다리지
///       않는다. 글꼴 라이선스(OFL)를 앱 라이선스 화면에 등록한다.
/// 근거: 표준 — Firebase App Check 문서. 디버그 빌드(또는
///       `APP_CHECK_DEBUG`)는 debug provider, 출시 빌드는 Android Play
///       Integrity, iOS App Attest(지원하지 않는 기기는 DeviceCheck)로 기기를
///       확인한다
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // → 로직 이동: registerFontLicenses()
  registerFontLicenses();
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
  // → 로직 이동: DraftStore.purgeExpired()
  unawaited(DraftStore().purgeExpired().then((_) {}, onError: (_) {}));
  runApp(const BookApp());
}

/// 작성: 2026-12-08 23:45 · 박건준
/// 함수: registerFontLicenses
/// 목적: 앱에 넣은 글꼴(Pretendard·Gaegu)의 OFL 라이선스를 Flutter 라이선스
///       목록(`showLicensePage`)에 더한다. 글은 화면을 열 때 읽는다.
/// 반환: 없음
/// 근거: 표준 — SIL Open Font License 1.1 2항, 글꼴을 함께 배포할 때 라이선스
///       문서를 함께 둔다
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final entry in AppText.licenseAssets.entries) {
      final text = await rootBundle.loadString(entry.value); // OFL 원문
      yield LicenseEntryWithLineBreaks([entry.key], text);
    }
  });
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
  /// 수정: 2026-12-15 01:20 · 박건준
  /// 함수: build
  /// 목적: 테마와 반응형 틀(`DesignScaleFrame`)을 적용한 `MaterialApp`을
  ///       만든다.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '개굴책방',
      // → 로직 이동: AppTheme.light()
      theme: AppTheme.light(),
      // 반응형 기준: 화면 폭에 맞춰 앱 전체를 피그마 비율로 그린다(15g)
      builder: (context, child) => DesignScaleFrame(child: child),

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
/// 수정: 2026-12-08 23:45 · 박건준
/// 클래스: AuthPage
/// 목적: 로그인 화면. 3줄 제목, 카카오·구글로 시작하기 버튼 두 개(버튼 안
///       각 회사 로고)와 가입 안내를 보여 준다(Apple 로그인은 없다). 개구리
///       그림은 없다.
/// 근거: 기획 — 피그마 수정안 3장 "간편 로그인"(캡처 01·02), 12단계 결정
///       "로그인 방식은 Google·카카오"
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
/// 수정: 2026-12-08 23:45 · 박건준
/// 클래스: _AuthPageState
/// 목적: 로그인 버튼의 진행 중 표시와 오류 문구를 관리한다.
class _AuthPageState extends State<AuthPage> {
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
  /// 수정: 2026-12-15 16:18 · 박건준
  /// 함수: build
  /// 목적: 로그인 화면을 그린다. 위 '개굴책방', 제목, 아래쪽 버튼 두 개와 안내.
  ///       화면이 작으면 세로로 스크롤된다. 여백·간격은 피그마 배치값 표
  ///       "간편 로그인"(좌우 36, 버튼 사이 11, 15g)을 따른다.
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: AppColors.background,
    // 로고 글자는 가입 단계와 같이 피그마(y 71.4~88.9)보다 1.9 아래라 2만 올린다(15k)
    appBar: AppBar(title: const AppBarTitle('개굴책방', lift: 2, style: TextStyle(fontSize: 20,
        fontWeight: FontWeight.w600, color: AppColors.primary)), centerTitle: true, automaticallyImplyLeading: false,
      backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent),
    // 작은 화면에서도 버튼까지 내려갈 수 있게 스크롤로 감싼다
    body: SafeArea(child: LayoutBuilder(builder: (context, bounds) => SingleChildScrollView(
      child: ConstrainedBox(constraints: BoxConstraints(minHeight: bounds.maxHeight),
        child: Padding(padding: const EdgeInsets.fromLTRB(36, 0, 36, 24), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 100),
          const Text('간편로그인 후\n이용이\n가능합니다.', style: TextStyle(fontSize: 32, height: 1.4,
            fontWeight: FontWeight.w500, color: AppColors.charcoal)),
          // 제목과 버튼 사이를 남은 높이만큼 벌린다(작은 화면은 최소 48)
          SizedBox(height: (bounds.maxHeight - 450).clamp(48.0, 420.0)),
          SocialLoginButton(label: _busy == 'kakao' ? '로그인 중…' : '카카오 계정으로 시작하기',
            background: kakaoYellow, logo: const KakaoSymbol(),
            onPressed: _busy != null ? null : () => _login('kakao')),
          const SizedBox(height: 11),
          SocialLoginButton(label: _busy == 'google' ? '로그인 중…' : '구글 계정으로 시작하기',
            background: Colors.white,
            // 공식 "G" 로고(Google 로그인 브랜딩 자료 4배 그림에서 테두리만 잘라 냄)
            logo: Image.asset('assets/images/login_google_g.png', width: 18, height: 18,
              filterQuality: FilterQuality.medium, excludeFromSemantics: true),
            onPressed: _busy != null ? null : () => _login('google')),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 16),
            child: Text(_error!, style: const TextStyle(color: AppColors.dangerText))),
          const SizedBox(height: 20),
          const Text('처음 시작하면 약관 동의와\n닉네임·책 취향 설정을 거쳐요.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 10, height: 1.5,
              fontWeight: FontWeight.w400, color: AppColors.gray)),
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
  /// 수정: 2026-12-14 09:55 · 박건준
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
        if (_loading) const CircularProgressIndicator(color: AppColors.primary)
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
  /// 수정: 2026-12-15 01:22 · 박건준
  /// 함수: build
  /// 목적: 시작 화면을 그린다. 위에서부터 개구리 두 얼굴, '개굴책방'(Gaegu,
  ///       주색), 소개 문구, 방 그림. 낮은 화면에서는 통째로 줄인다.
  /// 근거: 기획 — 피그마 수정안 3장 "스플래시"(캡처 01). 예전에는 글씨까지
  ///       들어 있는 279×537 그림(`splash_reference.png`)을 382×701로 늘려
  ///       그려 폰에서 흐렸다(2026-12-08 대표 지적). 글씨는 글꼴로 그리고
  ///       그림은 그림 픽셀에 가까운 크기로 그린다
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: Semantics(
            label: '개굴책방. 책이 있는, 더 특별한 하루.',
            image: true,
            child: ExcludeSemantics(
              // 화면이 낮으면 비율을 지킨 채 줄인다
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 개구리 두 얼굴(피그마 4배 그림, 87dp 폭)
                      Image.asset(AppArtwork.splashLogo, width: 87,
                        filterQuality: FilterQuality.medium),
                      const SizedBox(height: 6),
                      const Text('개굴책방', style: TextStyle(fontFamily: AppText.logoFontFamily,
                        fontSize: 65, height: 1.1, fontWeight: FontWeight.w700,
                        color: AppColors.primary)),
                      const SizedBox(height: 10),
                      const Text('책이 있는, 더 특별한 하루', style: TextStyle(fontSize: 14,
                        fontWeight: FontWeight.w500, color: AppColors.grayLight)),
                      const SizedBox(height: 40),
                      // 방 그림(배경을 비운 3배 그림 600×531을 피그마 폭 271로)
                      Image.asset(AppArtwork.splashIllustration, width: 271,
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (context, error, stackTrace) =>
                            const SizedBox(width: 271, height: 240)),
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
