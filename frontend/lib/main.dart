import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

import 'theme/app_theme.dart';
import 'services/token_storage.dart';
import 'services/api_client.dart';
import 'screens/login_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/home_screen.dart';

void main() {
  // Catch Flutter framework errors (widget build failures, rendering errors, etc.)
  FlutterError.onError = (FlutterErrorDetails details) {
    debugPrint('[FlutterError] ${details.summary}');
    debugPrint('[FlutterError] ${details.exceptionAsString()}');
    // Do NOT rethrow — keep the app alive and on-screen
  };

  // Catch all remaining Dart/async errors that escape the zone
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
      runApp(const FaceLinkAIApp());
    },
    (Object error, StackTrace stack) {
      debugPrint('[ZoneError] $error');
      debugPrint('[ZoneStack] $stack');
      // Swallow — prevents any unhandled error from killing the process
    },
  );
}

class FaceLinkAIApp extends StatelessWidget {
  const FaceLinkAIApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FaceLinkAI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      routes: {
        '/signup': (_) => const SignupScreen(),
        '/home':   (_) => const HomeScreen(),
        '/login':  (_) => const LoginScreen(),
      },
      home: const _SplashGate(),
    );
  }
}

/// Animated splash + session check.
class _SplashGate extends StatefulWidget {
  const _SplashGate();

  @override
  State<_SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<_SplashGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _logoCtrl;

  @override
  void initState() {
    super.initState();
    _logoCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..forward();
    _doSessionCheck();
  }

  @override
  void dispose() {
    _logoCtrl.dispose();
    super.dispose();
  }

  Future<void> _doSessionCheck() async {
    final results = await Future.wait([
      Future.delayed(const Duration(milliseconds: 1800)),
      _checkAuth(),
    ]);

    final authenticated = results[1] as bool;
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, a, b) =>
            authenticated ? const HomeScreen() : const LoginScreen(),
        transitionsBuilder: (_, a, b, child) =>
            FadeTransition(opacity: a, child: child),
        transitionDuration: const Duration(milliseconds: 500),
      ),
    );
  }

  Future<bool> _checkAuth() async {
    final token = await TokenStorage.getToken();
    if (token == null) return false;
    try {
      await ApiClient.getMe();
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        await TokenStorage.clearToken();
        return false;
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppTheme.bgGradient),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 100, height: 100,
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: AppTheme.radiusXl,
                  boxShadow: AppTheme.primaryGlow,
                ),
                child: const Icon(Icons.face_retouching_natural_rounded,
                    color: Colors.white, size: 52),
              )
                  .animate()
                  .scale(
                    duration: 700.ms,
                    curve: Curves.elasticOut,
                    begin: const Offset(0.5, 0.5),
                  )
                  .fadeIn(duration: 400.ms),

              const SizedBox(height: 28),

              Text('FaceLinkAI',
                  style: GoogleFonts.poppins(
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                    letterSpacing: -0.5,
                  ))
                  .animate()
                  .fadeIn(delay: 300.ms, duration: 500.ms)
                  .slideY(begin: 0.4, delay: 300.ms),

              const SizedBox(height: 10),

              Text('Find yourself in every photo',
                  style: AppTheme.subheading)
                  .animate()
                  .fadeIn(delay: 500.ms, duration: 500.ms),

              const SizedBox(height: 60),

              _PulsingDots()
                  .animate()
                  .fadeIn(delay: 700.ms),
            ],
          ),
        ),
      ),
    );
  }
}

class _PulsingDots extends StatefulWidget {
  @override
  State<_PulsingDots> createState() => _PulsingDotsState();
}

class _PulsingDotsState extends State<_PulsingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          final delay = i * 0.25;
          final val = (((_ctrl.value + delay) % 1.0) * 3.14159 * 2);
          final scale = 0.6 + 0.4 * ((val.abs() % 3.14159) / 3.14159);
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: 8, height: 8,
            decoration: BoxDecoration(
              color: AppTheme.primary.withOpacity(0.4 + 0.6 * scale),
              shape: BoxShape.circle,
            ),
          );
        }),
      ),
    );
  }
}
