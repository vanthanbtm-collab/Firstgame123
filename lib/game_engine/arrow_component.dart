import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';

import 'zen_theme.dart';

/// Result of raycasting an arrow's directional preview laser.
class PreviewRayHit {
  const PreviewRayHit({required this.distance, required this.isBlocked});

  /// Distance in world units from the arrow's center to either the front edge
  /// of the first blocking arrow or the visible edge of the viewport.
  final double distance;

  /// Whether another active arrow currently blocks this ray.
  final bool isBlocked;
}

/// Custom Flame [PositionComponent] rendering a sleek, resolution-independent
/// rounded vector arrow on the OLED Zen board.
///
/// Implements **Zero Accidental Tap UX**:
/// - On tap-down: highlights the arrow and renders a soft dashed directional
///   laser ray extending precisely to the first blocking arrow (with a soft
///   impact marker) or all the way to the viewport edge if clear.
/// - On tap-up: invokes [onTapConfirmed] ONLY if the pointer stayed within
///   [forgivenessRadius] of the tap-down point and was not cancelled by a pan
///   or pinch gesture.
/// - On escape: immediately becomes non-blocking visually and for hit-testing
///   (simultaneous safe release) while performing a 220ms cubic-out slide-off.
/// - On blocked tap: plays a 180ms damped horizontal shake with a coral pulse.
class ArrowComponent extends PositionComponent with TapCallbacks {
  ArrowComponent({
    required this.tile,
    required this.cellSize,
    required Vector2 basePosition,
    required this.onTapConfirmed,
    this.previewLaserLength = 240.0,
    this.resolvePreviewRay,
    this.forgivenessRadius = ZenTheme.tapForgivenessRadius,
    this.canAcceptTap,
    this.onPreviewStarted,
    this.onEscapeFinished,
    super.priority = 10,
  }) : _basePosition = basePosition.clone(),
       super(
         position: basePosition.clone(),
         size: Vector2.all(cellSize),
         anchor: Anchor.center,
       );

  /// Immutable metadata describing this arrow's grid position and direction.
  final ArrowTile tile;

  /// Logical cell size in world units.
  final double cellSize;

  /// Callback fired ONLY on confirmed tap-up within [forgivenessRadius].
  final void Function(String arrowId) onTapConfirmed;

  /// Fallback length (in world units) of the dashed directional preview laser
  /// when [resolvePreviewRay] is not provided.
  final double previewLaserLength;

  /// Optional live raycast resolver returning the exact distance to the first
  /// blocking arrow or to the viewport edge.
  final PreviewRayHit Function(ArrowTile tile)? resolvePreviewRay;

  /// Maximum pointer drift (in canvas pixels) allowed between tap-down and
  /// tap-up to still count as an intentional tap.
  final double forgivenessRadius;

  /// Optional external guard preventing taps (e.g. after level completion).
  final bool Function()? canAcceptTap;

  /// Optional callback fired when tap-down preview begins.
  final void Function(String arrowId)? onPreviewStarted;

  /// Optional callback fired once the exit animation finishes and the
  /// component removes itself from the world.
  final void Function(String arrowId)? onEscapeFinished;

  final Vector2 _basePosition;

  int? _activePointerId;
  Vector2? _tapDownCanvasPosition;
  PreviewRayHit? _activePreviewRay;

  bool _isPressed = false;
  bool _isHinted = false;
  bool _isStarBreakTargeted = false;
  bool _isCleared = false;

  bool _isEscaping = false;
  double _escapeElapsed = 0.0;
  double _escapeTravelDistance = 0.0;

  bool _isStarBreaking = false;
  double _starBreakElapsed = 0.0;
  double _starBreakScale = 1.0;

  bool _isShaking = false;
  double _shakeElapsed = 0.0;
  double _coralPulse = 0.0;

  double _opacity = 1.0;
  double _elapsed = 0.0;

  /// Whether the user is currently holding down on this arrow and seeing the
  /// dashed directional laser preview.
  bool get isPreviewing => _isPressed;

  /// Latest raycast hit computed while previewing this arrow, if any.
  PreviewRayHit? get currentPreviewRay => _activePreviewRay;

  /// Current resolved directional/state stroke color for this arrow.
  Color get resolvedStrokeColor => _resolveStrokeColor();

  /// Whether this arrow is currently running its 220ms cubic-out exit slide.
  bool get isEscaping => _isEscaping;

  /// Whether this arrow is currently running its Star Break golden dissolve.
  bool get isStarBreaking => _isStarBreaking;

  /// Whether this arrow is currently running its 180ms blocked shake.
  bool get isShaking => _isShaking;

  /// Whether this arrow is highlighted by Smart Hint.
  bool get isHinted => _isHinted;

  /// Whether Star Break targeting mode is highlighting this arrow.
  bool get isStarBreakTargeted => _isStarBreakTargeted;

  /// Simultaneous safe release: once an arrow starts its exit animation (or
  /// Star Break dissolve), it is immediately non-blocking visually and for
  /// hit-testing.
  bool get isVisuallyBlocking =>
      !_isEscaping && !_isStarBreaking && !_isCleared;

  /// Normalized progress `[0.0, 1.0]` of the escape animation.
  double get escapeProgress =>
      (_escapeElapsed / ZenTheme.escapeAnimationDuration).clamp(0.0, 1.0);

  /// Normalized progress `[0.0, 1.0]` of the blocked shake animation.
  double get shakeProgress =>
      (_shakeElapsed / ZenTheme.blockedShakeDuration).clamp(0.0, 1.0);

  /// Current render opacity `[0.0, 1.0]`.
  double get renderOpacity => _opacity;

  /// Returns a unit vector for [direction] in Flame world coordinates.
  static Vector2 directionUnitVector(ArrowDirection direction) {
    return switch (direction) {
      ArrowDirection.up => Vector2(0, -1),
      ArrowDirection.down => Vector2(0, 1),
      ArrowDirection.left => Vector2(-1, 0),
      ArrowDirection.right => Vector2(1, 0),
    };
  }

  /// Returns the rotation angle (radians) from `+X` for [direction].
  static double directionAngle(ArrowDirection direction) {
    return switch (direction) {
      ArrowDirection.right => 0.0,
      ArrowDirection.down => math.pi / 2.0,
      ArrowDirection.left => math.pi,
      ArrowDirection.up => -math.pi / 2.0,
    };
  }

  /// Toggles Smart Hint amber highlight on this arrow.
  void setHinted(bool value) {
    _isHinted = value;
  }

  /// Toggles Star Break targetable amber aura on this arrow.
  void setStarBreakTargeted(bool value) {
    _isStarBreakTargeted = value;
  }

  /// Cancels any active tap-down preview (e.g. when pan or pinch begins).
  void cancelPreview() {
    _isPressed = false;
    _activePointerId = null;
    _tapDownCanvasPosition = null;
    _activePreviewRay = null;
  }

  /// Starts the 220ms cubic-out slide-off animation along [tile.direction].
  /// Immediately marks this arrow non-blocking visually and for hit-testing.
  void triggerEscape({required double travelDistance}) {
    if (_isEscaping || _isStarBreaking) {
      return;
    }
    _isEscaping = true;
    _isCleared = true;
    _isShaking = false;
    _coralPulse = 0.0;
    _isHinted = false;
    _isStarBreakTargeted = false;
    cancelPreview();

    _escapeElapsed = 0.0;
    _escapeTravelDistance = travelDistance;
    position.setFrom(_basePosition);
  }

  /// Starts a smooth golden dissolve when removed via Star Break.
  /// Immediately marks this arrow non-blocking visually and for hit-testing.
  void triggerStarBreak() {
    if (_isEscaping || _isStarBreaking) {
      return;
    }
    _isStarBreaking = true;
    _isCleared = true;
    _isShaking = false;
    _coralPulse = 0.0;
    _isHinted = false;
    _isStarBreakTargeted = false;
    cancelPreview();

    _starBreakElapsed = 0.0;
    _starBreakScale = 1.0;
    position.setFrom(_basePosition);
  }

  /// Starts the 180ms horizontal shake and gentle coral pulse animation.
  void triggerBlockedShake() {
    if (!isVisuallyBlocking) {
      return;
    }
    cancelPreview();
    _isShaking = true;
    _shakeElapsed = 0.0;
    _coralPulse = 1.0;
    position.setFrom(_basePosition);
  }

  PreviewRayHit _computeCurrentPreviewRay() {
    final resolver = resolvePreviewRay;
    if (resolver != null) {
      return resolver(tile);
    }
    return PreviewRayHit(distance: previewLaserLength, isBlocked: false);
  }

  @override
  bool containsLocalPoint(Vector2 point) {
    if (!isVisuallyBlocking) {
      return false;
    }
    return super.containsLocalPoint(point);
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (!isVisuallyBlocking || !(canAcceptTap?.call() ?? true)) {
      return;
    }
    _activePointerId = event.pointerId;
    _tapDownCanvasPosition = event.canvasPosition.clone();
    _isPressed = true;
    _activePreviewRay = _computeCurrentPreviewRay();
    onPreviewStarted?.call(tile.id);
  }

  @override
  void onTapCancel(TapCancelEvent event) {
    if (_activePointerId == event.pointerId) {
      cancelPreview();
    }
  }

  @override
  void onTapUp(TapUpEvent event) {
    if (!_isPressed ||
        _activePointerId != event.pointerId ||
        _tapDownCanvasPosition == null) {
      return;
    }

    final movedDistance = event.canvasPosition.distanceTo(
      _tapDownCanvasPosition!,
    );
    cancelPreview();

    if (!isVisuallyBlocking || !(canAcceptTap?.call() ?? true)) {
      return;
    }
    if (movedDistance <= forgivenessRadius) {
      onTapConfirmed(tile.id);
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;

    if (_isEscaping) {
      _escapeElapsed += dt;
      final t = escapeProgress;
      final eased = 1.0 - math.pow(1.0 - t, 3).toDouble();
      final dir = directionUnitVector(tile.direction);

      position.setValues(
        _basePosition.x + dir.x * _escapeTravelDistance * eased,
        _basePosition.y + dir.y * _escapeTravelDistance * eased,
      );
      _opacity = (1.0 - math.pow(t, 2.2).toDouble()).clamp(0.0, 1.0);

      if (t >= 1.0) {
        onEscapeFinished?.call(tile.id);
        removeFromParent();
      }
      return;
    }

    if (_isStarBreaking) {
      _starBreakElapsed += dt;
      final t = (_starBreakElapsed / ZenTheme.starBreakDuration).clamp(
        0.0,
        1.0,
      );
      final eased = 1.0 - math.pow(1.0 - t, 3).toDouble();
      _starBreakScale = 1.0 + 0.35 * eased;
      _opacity = (1.0 - t).clamp(0.0, 1.0);

      if (t >= 1.0) {
        onEscapeFinished?.call(tile.id);
        removeFromParent();
      }
      return;
    }

    if (_isShaking) {
      _shakeElapsed += dt;
      final t = shakeProgress;
      final offsetX =
          math.sin(t * math.pi * 4.0) *
          (1.0 - t) *
          ZenTheme.blockedShakeAmplitude;
      position.setValues(_basePosition.x + offsetX, _basePosition.y);
      _coralPulse = math.sin(t * math.pi).clamp(0.0, 1.0);

      if (t >= 1.0) {
        _isShaking = false;
        _coralPulse = 0.0;
        position.setFrom(_basePosition);
      }
    }
  }

  @override
  void render(Canvas canvas) {
    if (_opacity <= 0.001) {
      return;
    }

    final half = size.x * 0.5;
    final angle = directionAngle(tile.direction);
    final hintPulse = _isHinted ? 0.5 + 0.5 * math.sin(_elapsed * 4.5) : 0.0;

    final baseStrokeColor = _resolveStrokeColor();

    canvas.save();
    canvas.translate(half, half);

    // Subtle directional laser preview rendered on tap-down all the way to the
    // first blocking arrow (with impact marker) or off to the viewport edge.
    if (_isPressed && isVisuallyBlocking) {
      final ray = _computeCurrentPreviewRay();
      _activePreviewRay = ray;
      canvas.save();
      canvas.rotate(angle);
      _renderPreviewLaser(canvas, baseStrokeColor, ray);
      canvas.restore();
    }

    // Subtle tactile press / hint / star-break scale.
    double visualScale = 1.0;
    if (_isStarBreaking) {
      visualScale = _starBreakScale;
    } else if (_isPressed) {
      visualScale = 1.06;
    } else if (_isHinted) {
      visualScale = 1.0 + 0.045 * hintPulse;
    }
    if (visualScale != 1.0) {
      canvas.scale(visualScale, visualScale);
    }

    // Tile backdrop (unrotated rounded square for clean grid rhythm).
    _renderTileBackdrop(canvas, baseStrokeColor, hintPulse);

    // Rotated sleek rounded vector arrow (crisp at any DPI).
    canvas.rotate(angle);

    if (_isEscaping) {
      _renderEscapeTrail(canvas, baseStrokeColor);
    }

    _renderVectorArrow(canvas, baseStrokeColor, hintPulse);
    canvas.restore();
  }

  Color _resolveStrokeColor() {
    Color color = ZenTheme.arrowColorFor(tile.direction);
    if (_isStarBreaking || _isHinted || _isStarBreakTargeted) {
      color = ZenTheme.starlightAmber;
    } else if (_isPressed) {
      color = ZenTheme.arrowPressedColorFor(tile.direction);
    }

    if (_coralPulse > 0.0) {
      color = Color.lerp(color, ZenTheme.blockedCoral, _coralPulse) ?? color;
    }
    return color;
  }

  void _renderTileBackdrop(Canvas canvas, Color accentColor, double hintPulse) {
    final tileExtent = cellSize * 0.80;
    final halfExtent = tileExtent * 0.5;
    final radius = Radius.circular(cellSize * 0.22);
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTRB(-halfExtent, -halfExtent, halfExtent, halfExtent),
      radius,
    );

    // Ambient OLED aura behind pressed, hinted, shaking, or star-break tiles.
    final auraAlpha = _isPressed
        ? 0.24
        : _coralPulse > 0.0
        ? 0.30 * _coralPulse
        : _isHinted
        ? 0.16 + 0.18 * hintPulse
        : _isStarBreakTargeted
        ? 0.16
        : 0.0;

    if (auraAlpha > 0.0) {
      final auraPaint = Paint()
        ..color = accentColor.withValues(alpha: auraAlpha * _opacity)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(rrect.inflate(cellSize * 0.06), auraPaint);
    }

    final fillPaint = Paint()
      ..color = ZenTheme.arrowTileSurface.withValues(alpha: 0.88 * _opacity)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rrect, fillPaint);

    // Subtle directional tint on the idle border aids fast scanning on large boards.
    final isEmphasized = _isPressed || _isHinted || _coralPulse > 0.0;
    final idleTint =
        Color.lerp(ZenTheme.arrowTileBorder, accentColor, 0.28) ??
        ZenTheme.arrowTileBorder;
    final borderColor = isEmphasized
        ? accentColor.withValues(alpha: 0.78 * _opacity)
        : idleTint.withValues(alpha: 0.56 * _opacity);
    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = isEmphasized ? 1.5 : 1.0;
    canvas.drawRRect(rrect, borderPaint);
  }

  void _renderPreviewLaser(Canvas canvas, Color baseColor, PreviewRayHit ray) {
    final startX = cellSize * 0.42;
    final endX = math.max(startX + cellSize * 0.12, ray.distance);
    final span = math.max(1.0, endX - startX);

    final laserColor = ray.isBlocked
        ? (Color.lerp(baseColor, ZenTheme.blockedCoral, 0.45) ?? baseColor)
        : baseColor;

    // Continuous ultra-soft beam sheen underneath the dashed guide.
    final beamPaint = Paint()
      ..shader = Gradient.linear(Offset(startX, 0), Offset(endX, 0), <Color>[
        laserColor.withValues(alpha: 0.22 * _opacity),
        laserColor.withValues(alpha: (ray.isBlocked ? 0.16 : 0.03) * _opacity),
      ])
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = cellSize * 0.13;
    canvas.drawLine(Offset(startX, 0), Offset(endX, 0), beamPaint);

    final dashLength = cellSize * 0.18;
    final gapLength = cellSize * 0.14;
    final step = dashLength + gapLength;

    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = cellSize * 0.095;

    final corePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = cellSize * 0.038;

    double cursor = startX;
    while (cursor < endX) {
      final segEnd = math.min(cursor + dashLength, endX);
      final progress = ((cursor - startX) / span).clamp(0.0, 1.0);
      final fade =
          (ray.isBlocked ? 1.0 - progress * 0.25 : 1.0 - progress * 0.80) *
          _opacity;

      glowPaint.color = laserColor.withValues(alpha: 0.22 * fade);
      corePaint.color = laserColor.withValues(alpha: 0.70 * fade);

      final p1 = Offset(cursor, 0);
      final p2 = Offset(segEnd, 0);
      canvas.drawLine(p1, p2, glowPaint);
      canvas.drawLine(p1, p2, corePaint);

      cursor += step;
    }

    // Subtle impact point glow when the ray hits a blocking arrow.
    if (ray.isBlocked) {
      final hitCenter = Offset(endX, 0);
      final haloPaint = Paint()
        ..color = ZenTheme.blockedCoral.withValues(alpha: 0.30 * _opacity)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(hitCenter, cellSize * 0.14, haloPaint);

      final ringPaint = Paint()
        ..color = ZenTheme.blockedCoral.withValues(alpha: 0.85 * _opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      canvas.drawCircle(hitCenter, cellSize * 0.085, ringPaint);

      final dotPaint = Paint()
        ..color = ZenTheme.starlightCore.withValues(alpha: 0.92 * _opacity)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(hitCenter, cellSize * 0.04, dotPaint);
    }
  }

  void _renderEscapeTrail(Canvas canvas, Color trailColor) {
    final t = escapeProgress;
    final trailLength = cellSize * (0.65 + 0.9 * (1.0 - t));
    final trailAlpha = (0.42 * (1.0 - t) * _opacity).clamp(0.0, 1.0);
    if (trailAlpha <= 0.001) {
      return;
    }

    final trailPaint = Paint()
      ..color = trailColor.withValues(alpha: trailAlpha)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = cellSize * 0.10;

    canvas.drawLine(
      Offset(-cellSize * 0.24, 0),
      Offset(-cellSize * 0.24 - trailLength, 0),
      trailPaint,
    );
  }

  void _renderVectorArrow(Canvas canvas, Color strokeColor, double hintPulse) {
    final r = cellSize * 0.30;
    final shaftStart = Offset(-r * 0.78, 0);
    final tip = Offset(r * 0.78, 0);
    final headWingX = r * 0.14;
    final headWingY = r * 0.62;

    final arrowPath = Path()
      ..moveTo(shaftStart.dx, shaftStart.dy)
      ..lineTo(tip.dx - cellSize * 0.02, tip.dy)
      ..moveTo(headWingX, -headWingY)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(headWingX, headWingY);

    // Outer soft OLED bloom pass.
    final bloomAlpha = (_isPressed ? 0.34 : 0.20 + 0.14 * hintPulse) * _opacity;
    final bloomPaint = Paint()
      ..color = strokeColor.withValues(alpha: bloomAlpha.clamp(0.0, 1.0))
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = cellSize * 0.20;
    canvas.drawPath(arrowPath, bloomPaint);

    // Crisp sleek rounded foreground arrow.
    final mainPaint = Paint()
      ..color = strokeColor.withValues(alpha: _opacity)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = cellSize * 0.098;
    canvas.drawPath(arrowPath, mainPaint);

    // Subtle specular core highlight for OLED polish.
    final corePaint = Paint()
      ..color = ZenTheme.starlightCore.withValues(
        alpha: (_isPressed ? 0.65 : 0.35) * _opacity,
      )
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = cellSize * 0.032;
    canvas.drawPath(arrowPath, corePaint);
  }
}
