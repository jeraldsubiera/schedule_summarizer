import 'dart:math';
import 'package:flutter/material.dart';
import '../theme.dart';

class _Snowflake {
  double x;
  double y;
  double radius;
  double speed;
  double drift;
  double opacity;

  _Snowflake({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.drift,
    required this.opacity,
  });
}

class SnowOverlay extends StatefulWidget {
  const SnowOverlay({super.key});

  @override
  State<SnowOverlay> createState() => _SnowOverlayState();
}

class _SnowOverlayState extends State<SnowOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final Random _random = Random();
  late final List<_Snowflake> _flakes;
  double _lastTick = 0.0;

  @override
  void initState() {
    super.initState();
    _flakes = List.generate(55, (_) => _createFlake(randomY: true));
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..addListener(_updateFlakes)
     ..repeat();
  }

  _Snowflake _createFlake({bool randomY = false}) {
    return _Snowflake(
      x: _random.nextDouble(),
      y: randomY ? _random.nextDouble() : -0.02,
      radius: 1.5 + _random.nextDouble() * 3.2,
      speed: 0.05 + _random.nextDouble() * 0.12,
      drift: (_random.nextDouble() - 0.5) * 0.04,
      opacity: 0.35 + _random.nextDouble() * 0.55,
    );
  }

  void _updateFlakes() {
    final current = _controller.value;
    double dt = current - _lastTick;
    if (dt < 0) dt += 1.0;
    _lastTick = current;

    // Convert normalized controller delta into seconds (duration = 10s)
    final seconds = dt * 10.0;
    for (final flake in _flakes) {
      flake.y += flake.speed * seconds;
      flake.x += flake.drift * seconds;

      if (flake.y > 1.02) {
        flake.y = -0.02;
        flake.x = _random.nextDouble();
      }
      if (flake.x < -0.02) flake.x = 1.02;
      if (flake.x > 1.02) flake.x = -0.02;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWhiteChristmas =
        ShuttleTheme.currentMode == ShuttleThemeMode.whiteChristmas;
    final flakeColor = isWhiteChristmas
        ? const Color(0xFF7DD3FC) // Icy sky blue so flakes stand out on white
        : Colors.white;

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return CustomPaint(
              size: Size.infinite,
              painter: _SnowPainter(_flakes, flakeColor),
            );
          },
        ),
      ),
    );
  }
}

class _SnowPainter extends CustomPainter {
  final List<_Snowflake> flakes;
  final Color baseColor;

  _SnowPainter(this.flakes, this.baseColor);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (final flake in flakes) {
      paint.color = baseColor.withValues(alpha: flake.opacity);
      canvas.drawCircle(
        Offset(flake.x * size.width, flake.y * size.height),
        flake.radius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) => true;
}
