import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'features/auth/signup_preferences.dart';
import 'features/auth/signup_flow.dart';
import 'firebase_options.dart';
import 'features/auth/social_auth.dart';
import 'features/library/library_flow.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_app_check/firebase_app_check.dart';

// 앱에서 공통으로 사용하는 색상
const cream = Color(0xFFFFFAEF);
const green = Color(0xFFA8BA7B);
const brown = Color(0xFF6B553F);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await FirebaseAppCheck.instance.activate(
    androidProvider:
    kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
  );
  runApp(const BookApp(ready: true));
}

// ─────────────────────────────────────
// 앱 기본 설정
// ─────────────────────────────────────

class BookApp extends StatelessWidget {
  const BookApp({
    super.key,
    required this.ready,
  });

  final bool ready;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '개굴 책방',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: cream,
        colorScheme: ColorScheme.fromSeed(
          seedColor: green,
          surface: cream,
        ),
        textTheme: ThemeData.light().textTheme.apply(
          bodyColor: brown,
          displayColor: brown,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: cream,
          foregroundColor: brown,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),

      // 시작 PNG 이후 로그인/가입 상태에 맞게 이동
      home: SplashScreen(ready: ready),
    );
  }
}

// ─────────────────────────────────────
// 홈 화면
// ─────────────────────────────────────

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.ready});
  final bool ready;
  @override Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(), initialData: FirebaseAuth.instance.currentUser,
    builder: (context, snapshot) {
      if (snapshot.data == null) return AuthPage(ready: ready);
      final user = snapshot.data!;
      return SignupGate(key: ValueKey(user.uid), uid: user.uid, ready: ready);
    });
}

void _openHome(BuildContext context, bool ready) {
  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil<void>(
    MaterialPageRoute(builder: (_) => HomePage(ready: ready)), (_) => false);
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key, required this.ready});
  final bool ready;
  @override State<AuthPage> createState() => _AuthPageState();
}
class _AuthPageState extends State<AuthPage> {
  bool _busy = false;
  String? _error;
  Future<void> _login() async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final result = await SocialAuth.google();
      final user = result.user;
      if (user == null) throw StateError('로그인 정보를 확인하지 못했어요.');
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil<void>(
        MaterialPageRoute(builder: (_) => HomePage(ready: widget.ready)), (_) => false);
    } on GoogleSignInException catch (e) {
      if (mounted && e.code != GoogleSignInExceptionCode.canceled) setState(() => _error = '구글 로그인 설정과 인터넷 연결을 확인해 주세요.');
    } catch (_) {
      if (mounted) setState(() => _error = '로그인을 마치지 못했어요. 다시 시도해 주세요.');
    } finally { if (mounted) setState(() => _busy = false); }
  }
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: cream,
    appBar: AppBar(title: const Text('개굴책방'), centerTitle: true, automaticallyImplyLeading: false),
    body: SafeArea(child: LayoutBuilder(builder: (context, bounds) => SingleChildScrollView(
      child: ConstrainedBox(constraints: BoxConstraints(minHeight: bounds.maxHeight),
        child: Padding(padding: const EdgeInsets.all(28), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 36),
          const Text('간편로그인 후\n나만의 책방을\n시작해요.', style: TextStyle(fontSize: 29, height: 1.5, color: brown)),
          const SizedBox(height: 42),
          Image.asset('assets/images/frog_reading.png', height: 155, fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(Icons.auto_stories_outlined, size: 100, color: green)),
          const SizedBox(height: 48),
          OutlinedButton(onPressed: _busy ? null : _login,
            style: OutlinedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black87,
              minimumSize: const Size.fromHeight(52)),
            child: Text(_busy ? '로그인 중…' : 'Google로 시작하기')),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 16),
            child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
          const SizedBox(height: 18),
          const Text('처음 가입하면 닉네임과 책 취향을 설정할 수 있어요.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: brown)),
        ])))))));
}

class SignupGate extends StatefulWidget {
  const SignupGate({super.key, required this.uid, required this.ready});
  final String uid;
  final bool ready;
  @override State<SignupGate> createState() => _SignupGateState();
}
class _SignupGateState extends State<SignupGate> {
  SignupPreferences? _pending;
  bool _complete = false;
  String? _error;
  bool _loading = true;
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final pending = await SignupPreferenceStore.pending(widget.uid);
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) return;
      setState(() { _pending = pending; _complete = pending == null; });
    } catch (e) { if (mounted) setState(() => _error = signupError(e)); }
    finally { if (mounted) setState(() => _loading = false); }
  }
  @override Widget build(BuildContext context) {
    if (_complete) {
      return LibraryShell(key: ValueKey(widget.uid),
      onLogin: () async { _openHome(context, widget.ready); },
      onLogout: SocialAuth.signOut);
    }
    if (_pending != null) {
      return SignupFlow(uid: widget.uid, initial: _pending!,
      onDone: () => _openHome(context, widget.ready));
    }
    return Scaffold(backgroundColor: cream, body: SafeArea(child: Center(child: Padding(
      padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_loading) const CircularProgressIndicator()
        else ...[
          Text(_error ?? '가입 정보를 확인하고 있어요.', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: _load, child: const Text('다시 시도')),
          TextButton(onPressed: () async {
            await SocialAuth.signOut();
            if (!context.mounted) return;
            Navigator.of(context).pushAndRemoveUntil<void>(MaterialPageRoute(builder: (_) => AuthPage(ready: widget.ready)), (_) => false);
          }, child: const Text('로그인 화면으로')),
        ],
      ])))));
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.ready});
  final bool ready;
  @override State<SplashScreen> createState() => _SplashScreenState();
}
class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();

    // 시작 화면을 한 번 그린 뒤 이동 시간을 계산해요.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(seconds: 3));

      if (!mounted) return;

      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(builder: (_) => HomePage(ready: widget.ready)),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    // The reference artwork includes the logo, handwritten title and tagline.
    // Crop only while painting: the original PNG is kept unchanged.
    return Scaffold(
      backgroundColor: const Color(0xFFF9F6F0),
      body: SafeArea(
        child: Center(
          child: Semantics(
            label: '개굴책방. 책이 있는, 더 특별한 하루.',
            image: true,
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: 280,
                height: 579,
                child: ClipRect(
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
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
