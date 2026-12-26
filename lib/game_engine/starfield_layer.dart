import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import 'starpath_game.dart';
import 'zen_theme.dart';

class _BackdropStar {
  const _BackdropStar({
    required this.normX,
    required this.normY,
    required this.radius,
    required this.baseAlpha,
    required this.twinklePhase,
    required this.twinkleSpeed,
    required this.parallaxFactor,
    required this.color,
    required this.isHeroSparkle,
  });

  final double normX;
  final double normY;
  final double radius;
  final double baseAlpha;
  final double twinklePhase;
  final double twinkleSpeed;
  final double parallaxFactor;
  final Color color;
  final bool isHeroSparkle;
}

/// Ultra-subtle parallax starfield rendered behind the OLED puzzle grid.
///
/// Mounted inside `camera.backdrop` so it always covers the full viewport
/// (phone, iPad, or desktop browser) while drifting smoothly at a fraction of
/// the camera pan speed to create calm celestial depth without distracting from
/// the arrows.
class StarfieldBackgroundComponent extends PositionComponent
    with HasGameReference<StarPathGame> {
  StarfieldBackgroundComponent({
    int starCount = 88,
    int seed = 0x57A8F1E,
    super.priority = -100,
  }) : _stars = _generateStars(starCount, seed);

  final List<_BackdropStar> _stars;
  double _elapsed = 0.0;

  /// Number of stars managed by this parallax backdrop.
  int get starCount => _stars.length;

  static List<_BackdropStar> _generateStars(int count, int seed) {
    final rng = math.Random(seed);
    final stars = <_BackdropStar>[];

    const palette = <Color>[
      Color(0xFFCBD5E1), // Cool silver starlight
      Color(0xFFBAE6FD), // Soft celestial cyan
      Color(0xFFC7D2FE), // Faint indigo mist
      ZenTheme.starlightCore, // Warm starlight gold
    ];

    for (int i = 0; i < count; i++) {
      // Three subtle depth bands: far (55%), mid (30%), near (15%).
      final depthRoll = rng.nextDouble();
      final double parallaxFactor;
      final double radius;
      final double baseAlpha;
      final double twinkleSpeed;
      final bool isHeroSparkle;

      if (depthRoll < 0.55) {
        parallaxFactor = 0.035;
        radius = 0.65 + rng.nextDouble() * 0.55;
        baseAlpha = 0.10 + rng.nextDouble() * 0.14;
        twinkleSpeed = 0.45 + rng.nextDouble() * 0.75;
        isHeroSparkle = false;
      } else if (depthRoll < 0.85) {
        parallaxFactor = 0.085;
        radius = 0.95 + rng.nextDouble() * 0.65;
        baseAlpha = 0.15 + rng.nextDouble() * 0.18;
        twinkleSpeed = 0.75 + rng.nextDouble() * 0.95;
        isHeroSparkle = false;
      } else {
        parallaxFactor = 0.145;
        radius = 1.25 + rng.nextDouble() * 0.75;
        baseAlpha = 0.20 + rng.nextDouble() * 0.22;
        twinkleSpeed = 1.0 + rng.nextDouble() * 1.1;
        isHeroSparkle = i % 9 == 0;
      }

      stars.add(
        _BackdropStar(
          normX: rng.nextDouble(),
          normY: rng.nextDouble(),
          radius: radius,
          baseAlpha: baseAlpha,
          twinklePhase: rng.nextDouble() * math.pi * 2.0,
          twinkleSpeed: twinkleSpeed,
          parallaxFactor: parallaxFactor,
          color: palette[rng.nextInt(palette.length)],
          isHeroSparkle: isHeroSparkle,
        ),
      );
    }
    return List<_BackdropStar>.unmodifiable(stars);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;
  }

  @override
  void render(Canvas canvas) {
    final width = game.size.x;
    final height = game.size.y;
    if (width <= 0 || height <= 0) {
      return;
    }

    final camPos = game.camera.viewfinder.position;
    final paint = Paint()..style = PaintingStyle.fill;
    final haloPaint = Paint()..style = PaintingStyle.fill;

    for (final star in _stars) {
      final rawX = star.normX * width - camPos.x * star.parallaxFactor;
      final rawY = star.normY * height - camPos.y * star.parallaxFactor;
      final x = _wrap(rawX, width);
      final y = _wrap(rawY, height);

      final twinkle =
          0.62 +
          0.38 * math.sin(_elapsed * star.twinkleSpeed + star.twinklePhase);
      final alpha = (star.baseAlpha * twinkle).clamp(0.0, 0.55);

      if (star.isHeroSparkle) {
        haloPaint.color = star.color.withValues(alpha: alpha * 0.28);
        canvas.drawCircle(Offset(x, y), star.radius * 3.1, haloPaint);
        _drawSubtleCross(
          canvas,
          Offset(x, y),
          outerRadius: star.radius * 2.4 * twinkle,
          innerRadius: star.radius * 0.55,
          color: star.color.withValues(alpha: alpha),
        );
      } else {
        paint.color = star.color.withValues(alpha: alpha);
        canvas.drawCircle(Offset(x, y), star.radius, paint);
      }
    }
  }

  double _wrap(double value, double span) {
    final mod = value % span;
    return mod < 0 ? mod + span : mod;
  }

  void _drawSubtleCross(
    Canvas canvas,
    Offset center, {
    required double outerRadius,
    required double innerRadius,
    required Color color,
  }) {
    final path = Path()
      ..moveTo(center.dx, center.dy - outerRadius)
      ..lineTo(center.dx + innerRadius, center.dy - innerRadius)
      ..lineTo(center.dx + outerRadius, center.dy)
      ..lineTo(center.dx + innerRadius, center.dy + innerRadius)
      ..lineTo(center.dx, center.dy + outerRadius)
      ..lineTo(center.dx - innerRadius, center.dy + innerRadius)
      ..lineTo(center.dx - outerRadius, center.dy)
      ..lineTo(center.dx - innerRadius, center.dy - innerRadius)
      ..close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, paint);
  }
}
