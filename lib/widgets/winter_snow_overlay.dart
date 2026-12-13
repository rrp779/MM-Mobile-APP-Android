import 'dart:math';
import 'package:flutter/material.dart';

/// Toggle this to false after winter to disable the snow overlay & winter tint.
const bool kEnableWinterTheme = true;

class WinterSnowOverlay extends StatefulWidget {
  final int flakeCount;

  const WinterSnowOverlay({
    super.key,
    this.flakeCount = 32,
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
        radius: 2.0 + rng.nextDouble() * 3.5,
        speed: 0.08 + rng.nextDouble() * 0.14,
        drift: (rng.nextDouble() - 0.5) * 0.04,
        phase: rng.nextDouble() * pi * 2,
        opacity: 0.45 + rng.nextDouble() * 0.45,
        isStar: rng.nextDouble() > 0.45,
      );
    });

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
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
  final double opacity;
  final bool isStar;

  const _Snowflake({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.drift,
    required this.phase,
    required this.opacity,
    required this.isStar,
  });
}

class _SnowPainter extends CustomPainter {
  final List<_Snowflake> flakes;
  final double progress;

  _SnowPainter({
    required this.flakes,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;

    for (final f in flakes) {
      final dy = ((f.y + progress * f.speed * 4) % 1.0) * size.height;
      final sway = sin(progress * pi * 2 + f.phase) * 14 * (0.5 + f.drift.abs() * 10);
      final dx = ((f.x * size.width) + sway) % size.width;
      final center = Offset(dx < 0 ? dx + size.width : dx, dy);

      // Soft icy blue-white color so flakes show nicely on both white & banners
      final color = Color.lerp(
        const Color(0xFF90CAF9),
        Colors.white,
        0.55,
      )!.withOpacity(f.opacity);

      if (f.isStar) {
        strokePaint.color = color;
        final r = f.radius * 1.45;
        for (int i = 0; i < 3; i++) {
          final angle = (pi / 3) * i;
          final p1 = Offset(
            center.dx + cos(angle) * r,
            center.dy + sin(angle) * r,
          );
          final p2 = Offset(
            center.dx - cos(angle) * r,
            center.dy - sin(angle) * r,
          );
          canvas.drawLine(p1, p2, strokePaint);
        }
      } else {
        fillPaint.color = color;
        canvas.drawCircle(center, f.radius, fillPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
