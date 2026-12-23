import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';

import 'zen_theme.dart';

class _TwinkleParticle {
  const _TwinkleParticle({
    required this.position,
    required this.baseRadius,
    required this.phase,
    required this.speed,
    required this.revealThreshold,
  });

  final Vector2 position;
  final double baseRadius;
  final double phase;
  final double speed;
  final double revealThreshold;
}

/// Renders glowing starlight amber (`#FCD34D`) constellation lines connecting
/// [ShapeMask.starNodes] together with twinkling star particles when a level
/// is completed.
class ConstellationGlowLayer extends PositionComponent {
  ConstellationGlowLayer({
    required this.mask,
    required this.cellSize,
    super.position,
    super.priority = 20,
  }) : _starNodePositions = _computeStarNodePositions(mask, cellSize),
       _particles = _generateParticles(mask, cellSize),
       super(
         size: Vector2(mask.width * cellSize, mask.height * cellSize),
         anchor: Anchor.topLeft,
       );

  /// Active level shape mask providing [ShapeMask.starNodes].
  final ShapeMask mask;

  /// Logical size of each grid cell in world units.
  final double cellSize;

  final List<Vector2> _starNodePositions;
  final List<_TwinkleParticle> _particles;

  bool _isRevealing = false;
  double _revealElapsed = 0.0;
  double _elapsed = 0.0;

  /// Whether the completion glow animation has been triggered.
  bool get isRevealing => _isRevealing;

  /// Normalized line-trace reveal progress `[0.0, 1.0]`.
  double get revealProgress => _isRevealing
      ? (_revealElapsed / ZenTheme.constellationRevealDuration).clamp(0.0, 1.0)
      : 0.0;

  /// Local board positions of the star nodes connected by golden lines.
  List<Vector2> get starNodePositions => List.unmodifiable(_starNodePositions);

  /// Total number of twinkling ambient star particles managed by this layer.
  int get particleCount => _particles.length;

  /// Starts the constellation golden line-connect and twinkling star animation.
  void triggerReveal() {
    if (_isRevealing) {
      return;
    }
    _isRevealing = true;
    _revealElapsed = 0.0;
    _elapsed = 0.0;
  }

  /// Resets the layer back to hidden idle state.
  void reset() {
    _isRevealing = false;
    _revealElapsed = 0.0;
    _elapsed = 0.0;
  }

  static List<Vector2> _computeStarNodePositions(
    ShapeMask mask,
    double cellSize,
  ) {
    return mask.starNodes
        .map(
          (node) =>
              Vector2((node.x + 0.5) * cellSize, (node.y + 0.5) * cellSize),
        )
        .toList(growable: false);
  }

  static List<_TwinkleParticle> _generateParticles(
    ShapeMask mask,
    double cellSize,
  ) {
    final rng = math.Random(mask.maskId.hashCode ^ (mask.width * 31));
    final anchors = mask.starNodes.isNotEmpty
        ? mask.starNodes
        : mask.activeCells.take(8).toList(growable: false);

    if (anchors.isEmpty) {
      return const [];
    }

    final particles = <_TwinkleParticle>[];
    for (int i = 0; i < anchors.length; i++) {
      final anchor = anchors[i];
      final centerX = (anchor.x + 0.5) * cellSize;
      final centerY = (anchor.y + 0.5) * cellSize;
      final threshold = anchors.length <= 1
          ? 0.0
          : (i / (anchors.length - 1)).clamp(0.0, 1.0);

      for (int p = 0; p < 3; p++) {
        final angle = rng.nextDouble() * math.pi * 2.0;
        final dist = cellSize * (0.18 + rng.nextDouble() * 0.42);
        particles.add(
          _TwinkleParticle(
            position: Vector2(
              centerX + math.cos(angle) * dist,
              centerY + math.sin(angle) * dist,
            ),
            baseRadius: cellSize * (0.032 + rng.nextDouble() * 0.035),
            phase: rng.nextDouble() * math.pi * 2.0,
            speed: 2.2 + rng.nextDouble() * 3.0,
            revealThreshold: threshold * 0.85,
          ),
        );
      }
    }
    return particles;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!_isRevealing) {
      return;
    }
    _elapsed += dt;
    if (_revealElapsed < ZenTheme.constellationRevealDuration) {
      _revealElapsed = math.min(
        _revealElapsed + dt,
        ZenTheme.constellationRevealDuration,
      );
    }
  }

  @override
  void render(Canvas canvas) {
    if (!_isRevealing) {
      return;
    }

    final rawProgress = revealProgress;
    final eased = 1.0 - math.pow(1.0 - rawProgress, 3).toDouble();

    _renderConnectingLines(canvas, eased);
    _renderStarNodes(canvas, eased);
    _renderTwinkleParticles(canvas, eased);
  }

  void _renderConnectingLines(Canvas canvas, double eased) {
    if (_starNodePositions.length < 2) {
      return;
    }

    final segmentCount = _starNodePositions.length - 1;
    final scaledProgress = eased * segmentCount;

    final outerBloom = Paint()
      ..color = ZenTheme.starlightAmber.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = cellSize * 0.22;

    final midGlow = Paint()
      ..color = ZenTheme.starlightAmber.withValues(alpha: 0.42)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = cellSize * 0.095;

    final coreLine = Paint()
      ..color = ZenTheme.starlightCore.withValues(alpha: 0.92)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = cellSize * 0.038;

    for (int i = 0; i < segmentCount; i++) {
      final segT = (scaledProgress - i).clamp(0.0, 1.0);
      if (segT <= 0.0) {
        break;
      }

      final start = _starNodePositions[i];
      final end = _starNodePositions[i + 1];
      final currentEnd = Offset(
        start.x + (end.x - start.x) * segT,
        start.y + (end.y - start.y) * segT,
      );
      final pStart = Offset(start.x, start.y);

      canvas.drawLine(pStart, currentEnd, outerBloom);
      canvas.drawLine(pStart, currentEnd, midGlow);
      canvas.drawLine(pStart, currentEnd, coreLine);
    }
  }

  void _renderStarNodes(Canvas canvas, double eased) {
    if (_starNodePositions.isEmpty) {
      return;
    }

    final nodeCount = _starNodePositions.length;
    for (int i = 0; i < nodeCount; i++) {
      final threshold = nodeCount <= 1 ? 0.0 : i / (nodeCount - 1);
      final localAppear = ((eased - threshold * 0.85) / 0.15).clamp(0.0, 1.0);
      if (localAppear <= 0.0) {
        continue;
      }

      final pos = _starNodePositions[i];
      final twinkle = 0.72 + 0.28 * math.sin(_elapsed * 3.4 + i * 1.15);
      final alpha = localAppear * twinkle;

      // Soft radial golden halo.
      final haloPaint = Paint()
        ..color = ZenTheme.starlightAmber.withValues(alpha: 0.24 * alpha)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(
        Offset(pos.x, pos.y),
        cellSize * (0.20 + 0.05 * twinkle) * localAppear,
        haloPaint,
      );

      // Crisp 4-point twinkling star diamond.
      _drawFourPointStar(
        canvas,
        Offset(pos.x, pos.y),
        outerRadius: cellSize * 0.16 * localAppear * twinkle,
        innerRadius: cellSize * 0.048 * localAppear,
        color: ZenTheme.starlightAmber.withValues(alpha: 0.90 * alpha),
      );

      // Bright pale-gold center core.
      final corePaint = Paint()
        ..color = ZenTheme.starlightCore.withValues(alpha: 0.96 * localAppear)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(
        Offset(pos.x, pos.y),
        cellSize * 0.055 * localAppear,
        corePaint,
      );
    }
  }

  void _renderTwinkleParticles(Canvas canvas, double eased) {
    for (final particle in _particles) {
      if (eased < particle.revealThreshold) {
        continue;
      }

      final fadeIn = ((eased - particle.revealThreshold) / 0.20).clamp(
        0.0,
        1.0,
      );
      final twinkle =
          0.30 +
          0.70 *
              (0.5 +
                  0.5 * math.sin(_elapsed * particle.speed + particle.phase));
      final alpha = (fadeIn * twinkle * 0.85).clamp(0.0, 1.0);
      final radius = particle.baseRadius * (0.65 + 0.55 * twinkle);

      _drawFourPointStar(
        canvas,
        Offset(particle.position.x, particle.position.y),
        outerRadius: radius * 1.9,
        innerRadius: radius * 0.52,
        color: ZenTheme.starlightAmber.withValues(alpha: alpha),
      );
    }
  }

  void _drawFourPointStar(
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
