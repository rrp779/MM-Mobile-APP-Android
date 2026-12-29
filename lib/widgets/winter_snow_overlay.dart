import 'dart:math';
import 'package:flutter/material.dart';

/// Toggle this to false after winter to switch the entire app back to pink
/// and disable the falling snow overlay.
const bool kEnableWinterTheme = false;

/// Primary brand accent color (Christmas Maroon when seasonal theme is enabled, Pink otherwise).
const Color kAppPrimaryColor =
    kEnableWinterTheme ? Color(0xFFEA0180) : Color(0xFFEA0180);

class WinterSnowOverlay extends StatefulWidget {
  final int flakeCount;

  const WinterSnowOverlay({
    super.key,
    this.flakeCount = 28,
  });

  @override
  State<WinterSnowOverlay> createState() => _WinterSnowOverlayState();
}

class _WinterSnowOverlayState extends State<WinterSnowOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_Snowflake> _flakes;

  @override
  void initState() {
    super.initState();
    final rng = Random(42);
    _flakes = List.generate(widget.flakeCount, (_) {
      return _Snowflake(
        x: rng.nextDouble(),
        y: rng.nextDouble(),
        radius: 5.0 + rng.nextDouble() * 5.5,
        speed: 0.06 + rng.nextDouble() * 0.11,
        drift: (rng.nextDouble() - 0.5) * 0.04,
        phase: rng.nextDouble() * pi * 2,
        rotationSpeed: (rng.nextDouble() - 0.5) * 2.0,
        opacity: 0.72 + rng.nextDouble() * 0.28,
      );
    });

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kEnableWinterTheme) return const SizedBox.shrink();

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return CustomPaint(
              painter: _SnowPainter(
                flakes: _flakes,
                progress: _controller.value,
              ),
              size: Size.infinite,
            );
          },
        ),
      ),
    );
  }
}

class _Snowflake {
  final double x;
  final double y;
  final double radius;
  final double speed;
  final double drift;
  final double phase;
  final double rotationSpeed;
  final double opacity;

  const _Snowflake({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.drift,
    required this.phase,
    required this.rotationSpeed,
    required this.opacity,
  });
}

class _SnowPainter extends CustomPainter {
  final List<_Snowflake> flakes;
  final double progress;

  _SnowPainter({
    required this.flakes,
    required this.progress,
  });

  void _drawCrystal(
    Canvas canvas,
    Offset center,
    double r,
    double rotation,
    Paint paint,
  ) {
    for (int i = 0; i < 6; i++) {
      final angle = rotation + (pi / 3) * i;
      final cosA = cos(angle);
      final sinA = sin(angle);
      final tip = Offset(center.dx + cosA * r, center.dy + sinA * r);
      canvas.drawLine(center, tip, paint);

      // Small crystalline V-branches near the tip (matches website snowflakes)
      final branchOrigin = Offset(
        center.dx + cosA * (r * 0.58),
        center.dy + sinA * (r * 0.58),
      );
      final branchLen = r * 0.34;
      for (final side in const [-0.65, 0.65]) {
        final bAngle = angle + side;
        final bTip = Offset(
          branchOrigin.dx + cos(bAngle) * branchLen,
          branchOrigin.dy + sin(bAngle) * branchLen,
        );
        canvas.drawLine(branchOrigin, bTip, paint);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final shadowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final whitePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;

    for (final f in flakes) {
      final dy = ((f.y + progress * f.speed * 4) % 1.0) * size.height;
      final sway =
          sin(progress * pi * 2 + f.phase) * 16 * (0.5 + f.drift.abs() * 10);
      final dx = ((f.x * size.width) + sway) % size.width;
      final center = Offset(dx < 0 ? dx + size.width : dx, dy);
      final rotation = f.phase + progress * pi * 2 * f.rotationSpeed;

      // Subtle icy-blue halo so white crystals stay crisp on white backgrounds
      shadowPaint.color = const Color(0xFFEA0180).withValues(alpha: f.opacity * 0.25);
      _drawCrystal(canvas, center, f.radius, rotation, shadowPaint);

      // Crisp white snowflake crystal
      whitePaint.color = Colors.white.withValues(alpha: f.opacity);
      _drawCrystal(canvas, center, f.radius, rotation, whitePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
