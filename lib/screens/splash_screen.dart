import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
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
      duration: const Duration(milliseconds: 800),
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
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    /// 🔥 Run after first frame (important for iOS)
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

    // Fetch initial message and splash delay concurrently
    try {
      await Future.wait([
        Future.delayed(const Duration(milliseconds: 1500)),
        () async {
          try {
            initialMessage = await FirebaseMessaging.instance.getInitialMessage();
          } catch (e) {
            debugPrint("[SplashScreen] Error reading initial message: $e");
          }
        }(),
      ]);
    } catch (e) {
      debugPrint("[SplashScreen] Splash error: $e");
    }

    if (!mounted) return;

    // Transition to HomeScreen without awaiting pop
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
    );

    // If launched from a notification, push target screen on top of HomeScreen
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
                builder: (context, child) {
                  return FadeTransition(
                    opacity: _logoFade,
                    child: ScaleTransition(
                      scale: _logoScale,
                      child: SizedBox(
                        width: 240,
                        height: 170,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            ColorFiltered(
                              colorFilter: const ColorFilter.mode(
                                Colors.transparent,
                                BlendMode.multiply,
                              ),
                              child: Image.asset(
                                'assets/icon.png',
                                width: 100,
                                height: 100,
                                fit: BoxFit.contain,
                                colorBlendMode: BlendMode.multiply,
                                color: const Color(0xFFFFF9FB),
                                errorBuilder: (_, __, ___) => const SizedBox(),
                              ),
                            ),
                            _buildSparkle(
                              top: 6,
                              left: 42,
                              phase: 0.0,
                              size: 16,
                            ),
                            _buildSparkle(
                              top: 2,
                              right: 44,
                              phase: 0.35,
                              size: 18,
                            ),
                            _buildSparkle(
                              bottom: 24,
                              right: 38,
                              phase: 0.7,
                              size: 14,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              FadeTransition(
                opacity: _logoFade,
                child: const Column(
                  children: [
                    Text(
                      'Makeup',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A1A1A),
                        height: 1.05,
                        letterSpacing: -0.5,
                      ),
                    ),
                    Text(
                      'Mystery',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A1A1A),
                        height: 1.05,
                        letterSpacing: -0.5,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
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
                      final double t = (_loopController.value - index * 0.2) % 1.0;
                      final double pulse =
                          t < 0.5 ? (t * 2) : (1.0 - (t - 0.5) * 2);
                      final double opacity = 0.25 + 0.75 * pulse.clamp(0.0, 1.0);
                      final double scale = 0.8 + 0.35 * pulse.clamp(0.0, 1.0);
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Transform.scale(
                          scale: scale,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE91E79).withOpacity(opacity),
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
          child: Icon(
            Icons.auto_awesome,
            size: size,
            color: const Color(0xFFE91E79),
          ),
        ),
      ),
    );
  }
}
