import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';

import 'arrow_component.dart';
import 'zen_theme.dart';

class _SparkParticle {
  _SparkParticle({
    required this.offset,
    required this.velocity,
    required this.radius,
    required this.color,
    required this.isDiamond,
  });

  final Vector2 offset;
  final Vector2 velocity;
  final double radius;
  final Color color;
  final bool isDiamond;
}

/// Delicate luminous particle burst + expanding ripple spawned when an arrow
/// escapes the board or dissolves via Star Break.
///
/// Automatically removes itself from the component tree once its animation
/// completes so long play sessions stay completely leak-free.
class EscapeParticleBurstComponent extends PositionComponent {
  EscapeParticleBurstComponent({
    required Vector2 origin,
    required this.direction,
    required this.accentColor,
    required this.cellSize,
    int particleCount = 14,
    int? seed,
    super.priority = 15,
  }) : _particles = _buildParticles(
         direction: direction,
         accentColor: accentColor,
         cellSize: cellSize,
         count: particleCount,
         seed:
             seed ??
             (origin.x.round() * 73856093 ^ origin.y.round() * 19349663),
       ),
       super(position: origin.clone(), anchor: Anchor.center);

  final ArrowDirection direction;
  final Color accentColor;
  final double cellSize;
  final List<_SparkParticle> _particles;

  double _elapsed = 0.0;

  /// Number of luminous particles in this burst.
  int get particleCount => _particles.length;

  /// Normalized lifetime progress `[0.0, 1.0]`.
  double get progress =>
      (_elapsed / ZenTheme.escapeBurstDuration).clamp(0.0, 1.0);

  static List<_SparkParticle> _buildParticles({
    required ArrowDirection direction,
    required Color accentColor,
    required double cellSize,
    required int count,
    required int seed,
  }) {
    final rng = math.Random(seed);
    final forward = ArrowComponent.directionUnitVector(direction);
    final particles = <_SparkParticle>[];

    for (int i = 0; i < count; i++) {
      final angle =
          (i / count) * math.pi * 2.0 + (rng.nextDouble() - 0.5) * 0.45;
      final speed = cellSize * (1.15 + rng.nextDouble() * 1.45);
      final vx = math.cos(angle) * speed + forward.x * cellSize * 0.75;
      final vy = math.sin(angle) * speed + forward.y * cellSize * 0.75;

      final useCore = i % 3 == 0;
      particles.add(
        _SparkParticle(
          offset: Vector2(
            (rng.nextDouble() - 0.5) * cellSize * 0.22,
            (rng.nextDouble() - 0.5) * cellSize * 0.22,
          ),
          velocity: Vector2(vx, vy),
          radius: cellSize * (0.040 + rng.nextDouble() * 0.045),
          color: useCore ? ZenTheme.starlightCore : accentColor,
          isDiamond: i % 4 == 0,
        ),
      );
    }
    return particles;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;

    // Gentle air-resistance damping so sparks drift softly then fade away.
    final damping = math.exp(-4.8 * dt);
    for (final p in _particles) {
      p.offset.x += p.velocity.x * dt;
      p.offset.y += p.velocity.y * dt;
      p.velocity.scale(damping);
    }

    if (_elapsed >= ZenTheme.escapeBurstDuration) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final t = progress;
    if (t >= 1.0) {
      return;
    }

    final fade = math.pow(1.0 - t, 1.65).toDouble().clamp(0.0, 1.0);

    // Subtle expanding starlight ripple at the launch cell.
    final ringT = (t / 0.65).clamp(0.0, 1.0);
    if (ringT < 1.0) {
      final easedRing = 1.0 - math.pow(1.0 - ringT, 3).toDouble();
      final ringRadius = cellSize * (0.24 + 0.52 * easedRing);
      final ringAlpha = (0.34 * (1.0 - ringT)).clamp(0.0, 1.0);
      final ringPaint = Paint()
        ..color = accentColor.withValues(alpha: ringAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (cellSize * 0.042 * (1.0 - ringT * 0.65)).clamp(
          0.6,
          3.0,
        );
      canvas.drawCircle(Offset.zero, ringRadius, ringPaint);
    }

    final glowPaint = Paint()..style = PaintingStyle.fill;
    final corePaint = Paint()..style = PaintingStyle.fill;

    for (final p in _particles) {
      final center = Offset(p.offset.x, p.offset.y);
      final r = p.radius * (0.45 + 0.55 * (1.0 - t));

      glowPaint.color = p.color.withValues(alpha: 0.26 * fade);
      canvas.drawCircle(center, r * 2.1, glowPaint);

      if (p.isDiamond) {
        _drawDiamondSpark(
          canvas,
          center,
          outerRadius: r * 1.8,
          innerRadius: r * 0.52,
          color: p.color.withValues(alpha: 0.90 * fade),
        );
      } else {
        corePaint.color = p.color.withValues(alpha: 0.88 * fade);
        canvas.drawCircle(center, r, corePaint);
      }
    }
  }

  void _drawDiamondSpark(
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
