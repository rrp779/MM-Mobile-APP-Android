import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import '../main.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _introController;
  late final AnimationController _loopController;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;

  @override
  void initState() {
    super.initState();

    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _logoScale = CurvedAnimation(
      parent: _introController,
      curve: Curves.easeOutBack,
    );
    _logoFade = CurvedAnimation(
      parent: _introController,
      curve: Curves.easeIn,
    );
    _introController.forward();

    _loopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      startApp();
    });
  }

  @override
  void dispose() {
    _introController.dispose();
    _loopController.dispose();
    super.dispose();
  }

  Future<void> startApp() async {
    RemoteMessage? initialMessage;

    try {
      await Future.wait([
        Future.delayed(const Duration(milliseconds: 1800)),
        () async {
          try {
            initialMessage =
                await FirebaseMessaging.instance.getInitialMessage();
          } catch (e) {
            debugPrint("[SplashScreen] Error reading initial message: $e");
          }
        }(),
      ]);
    } catch (e) {
      debugPrint("[SplashScreen] Splash error: $e");
    }

    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
    );

    if (initialMessage != null) {
      saveNotificationToProvider(initialMessage!);
      Future.delayed(const Duration(milliseconds: 300), () {
        handleNotificationNavigation(initialMessage!);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.0,
            colors: [
              Color(0xFFFFFFFF),
              Color(0xFFFFF5F8),
            ],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: Listenable.merge([_introController, _loopController]),
                builder: (context, _) {
                  return FadeTransition(
                    opacity: _logoFade,
                    child: ScaleTransition(
                      scale: _logoScale,
                      child: SizedBox(
                        width: 220,
                        height: 115,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            ColorFiltered(
                              colorFilter: const ColorFilter.matrix([
                                1.08, 0, 0, 0, 0,
                                0, 1.08, 0, 0, 0,
                                0, 0, 1.08, 0, 0,
                                0, 0, 0, 1, 0,
                              ]),
                              child: Image.asset(
                                'assets/icon.png',
                                width: 100,
                                height: 100,
                                fit: BoxFit.contain,
                                colorBlendMode: BlendMode.multiply,
                                color: const Color(0xFFFFFFFF),
                                errorBuilder: (_, __, ___) => const SizedBox(),
                              ),
                            ),
                            _buildSparkle(
                              top: 12,
                              left: 34,
                              phase: 0.0,
                              size: 16,
                            ),
                            _buildSparkle(
                              top: 6,
                              right: 36,
                              phase: 0.35,
                              size: 14,
                            ),
                            _buildSparkle(
                              bottom: 18,
                              right: 30,
                              phase: 0.7,
                              size: 12,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 6),
              FadeTransition(
                opacity: _logoFade,
                child: Column(
                  children: [
                    Text(
                      'Makeup',
                      style: GoogleFonts.comfortaa(
                        fontSize: 33,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1A1A1A),
                        height: 1.05,
                        letterSpacing: -0.5,
                      ),
                    ),
                    Text(
                      'Mystery',
                      style: GoogleFonts.comfortaa(
                        fontSize: 33,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1A1A1A),
                        height: 1.05,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'FOR THE CURATOR IN YOU',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF4B5563),
                        letterSpacing: 2.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              AnimatedBuilder(
                animation: _loopController,
                builder: (context, _) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (index) {
                      final double t =
                          (_loopController.value - index * 0.2) % 1.0;
                      final double pulse =
                          t < 0.5 ? (t * 2) : (1.0 - (t - 0.5) * 2);
                      final double opacity =
                          (0.25 + 0.75 * pulse).clamp(0.0, 1.0);
                      final double scale =
                          (0.8 + 0.35 * pulse).clamp(0.8, 1.15);
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Transform.scale(
                          scale: scale,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color:
                                  const Color(0xFFE91E79).withOpacity(opacity),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      );
                    }),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSparkle({
    double? top,
    double? bottom,
    double? left,
    double? right,
    required double phase,
    required double size,
  }) {
    final double t = (_loopController.value + phase) % 1.0;
    final double wave = t < 0.5 ? (t * 2) : (1.0 - (t - 0.5) * 2);
    final double opacity = (0.15 + 0.85 * wave).clamp(0.0, 1.0);
    final double scale = (0.6 + 0.5 * wave).clamp(0.5, 1.1);

    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: Opacity(
        opacity: opacity,
        child: Transform.scale(
          scale: scale,
          child: SvgPicture.string(
            '<svg viewBox="0 0 24 24" fill="#E91E79"><path d="M12 2L14.2 9.8L22 12L14.2 14.2L12 22L9.8 14.2L2 12L9.8 9.8L12 2Z"/></svg>',
            width: size,
            height: size,
          ),
        ),
      ),
    );
  }
}
