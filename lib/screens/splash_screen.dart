import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:video_player/video_player.dart';
import '../main.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late final VideoPlayerController _controller;
  bool _initialized = false;
  bool _navigated = false;
  RemoteMessage? _initialMessage;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.asset('assets/splash_video.mp4');

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startApp();
    });
  }

  Future<void> _startApp() async {
    // Read initial notification concurrently
    try {
      _initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    } catch (e) {
      debugPrint('[SplashScreen] Error reading initial message: $e');
    }

    try {
      await _controller.initialize();
      await _controller.setVolume(0.0);
      if (mounted) {
        setState(() {
          _initialized = true;
        });
      }
      _controller.addListener(_onVideoTick);
      await _controller.play();

      // Safety fallback in case video listener doesn't fire
      final duration = _controller.value.duration;
      final waitMs = duration.inMilliseconds > 0
          ? duration.inMilliseconds + 250
          : 4000;
      Future.delayed(Duration(milliseconds: waitMs), _goHome);
    } catch (e) {
      debugPrint('[SplashScreen] Video init error: $e');
      Future.delayed(const Duration(milliseconds: 1200), _goHome);
    }
  }

  void _onVideoTick() {
    if (!_controller.value.isInitialized) return;
    final pos = _controller.value.position;
    final dur = _controller.value.duration;
    if (dur.inMilliseconds > 0 && pos >= dur) {
      _goHome();
    }
  }

  void _goHome() {
    if (_navigated || !mounted) return;
    _navigated = true;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
    );

    if (_initialMessage != null) {
      saveNotificationToProvider(_initialMessage!);
      Future.delayed(const Duration(milliseconds: 300), () {
        handleNotificationNavigation(_initialMessage!);
      });
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onVideoTick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: _initialized
          ? SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _controller.value.size.width,
                  height: _controller.value.size.height,
                  child: VideoPlayer(_controller),
                ),
              ),
            )
          : const SizedBox.expand(),
    );
  }
}
