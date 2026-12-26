import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';

import 'arrow_component.dart';
import 'constellation_glow_layer.dart';
import 'escape_particle_burst.dart';
import 'starfield_layer.dart';
import 'zen_theme.dart';

/// Callback fired when remaining hearts change.
typedef HeartsChangedCallback = void Function(int remainingHearts);

/// Callback fired when an arrow escapes, passing the current streak/combo.
typedef ArrowEscapedCallback = void Function(int comboCount);

/// Callback fired when a blocked tap occurs (useful for subtle haptics/SFX).
typedef BlockedTapCallback = void Function(TapOutcome outcome);

/// Subtle OLED dark-mode dot grid framing the current [ShapeMask].
class BoardGridComponent extends PositionComponent {
  BoardGridComponent({
    required this.mask,
    required this.cellSize,
    super.position,
    super.priority = 0,
  }) : super(
         size: Vector2(mask.width * cellSize, mask.height * cellSize),
         anchor: Anchor.topLeft,
       );

  final ShapeMask mask;
  final double cellSize;

  @override
  void render(Canvas canvas) {
    final activeDotPaint = Paint()
      ..color = ZenTheme.gridDot
      ..style = PaintingStyle.fill;
    final faintDotPaint = Paint()
      ..color = ZenTheme.gridDotFaint
      ..style = PaintingStyle.fill;

    final activeRadius = cellSize * 0.068;
    final faintRadius = cellSize * 0.036;

    for (int y = 0; y < mask.height; y++) {
      for (int x = 0; x < mask.width; x++) {
        final center = Offset((x + 0.5) * cellSize, (y + 0.5) * cellSize);
        final isActive = mask.activeCells.contains(GridPoint(x, y));
        canvas.drawCircle(
          center,
          isActive ? activeRadius : faintRadius,
          isActive ? activeDotPaint : faintDotPaint,
        );
      }
    }
  }
}

/// Main Flame 2D OLED Zen constellation puzzle canvas engine.
///
/// Features:
/// - Subtle parallax starfield backdrop behind the OLED grid.
/// - 4 calm Zen directional arrow tones for effortless scanning on large boards.
/// - Live raycast preview laser stopping at the first blocker or extending to
///   the screen edge, plus delicate luminous particle bursts on escape.
/// - Smooth pinch-to-zoom and drag-to-pan via [ScaleDetector].
/// - **NO forced auto-zoom on level start** (preserves calm, user-controlled
///   zoom starting at `1.0`).
/// - Delegates all puzzle rules to [IGameSessionController] via contracts only.
/// - Exposes [onLevelComplete], [onHeartsChanged], and
///   [onArrowEscaped] hooks for UI overlays and audio/haptics.
class StarPathGame extends FlameGame with ScaleDetector {
  StarPathGame({
    required this.controller,
    this.cellSize = ZenTheme.defaultCellSize,
    this.adaptiveCellSize = true,
    this.onLevelComplete,
    this.onHeartsChanged,
    this.onArrowEscaped,
    this.onLevelFailed,
    this.onBlockedTap,
  }) : _effectiveCellSize = cellSize;

  /// Core gameplay session controller (injected via shared contract).
  final IGameSessionController controller;

  /// Base/fallback logical grid cell size in world units.
  final double cellSize;

  /// Whether cell size automatically adapts to viewport size and mask bounds.
  final bool adaptiveCellSize;

  double _effectiveCellSize;

  /// Effective logical grid cell size currently rendered on the board.
  double get effectiveCellSize => _effectiveCellSize;

  /// Fired when the final arrow escapes and the constellation is complete.
  final VoidCallback? onLevelComplete;

  /// Fired whenever the player's remaining hearts count changes.
  final HeartsChangedCallback? onHeartsChanged;

  /// Fired when an arrow successfully escapes, passing the active combo count.
  final ArrowEscapedCallback? onArrowEscaped;

  /// Optional callback fired when hearts hit 0 (`TapResult.levelFailed`).
  final VoidCallback? onLevelFailed;

  /// Optional callback fired when a tapped arrow is blocked.
  final BlockedTapCallback? onBlockedTap;

  final PositionComponent _boardRoot = PositionComponent();
  final Map<String, ArrowComponent> _activeArrows = <String, ArrowComponent>{};

  StarfieldBackgroundComponent? _starfieldLayer;
  BoardGridComponent? _gridComponent;
  ConstellationGlowLayer? _constellationGlowLayer;

  double _startZoom = 1.0;
  double _targetZoom = 1.0;
  final Vector2 _targetCameraPosition = Vector2.zero();

  int _comboCount = 0;
  int _lastReportedHearts = 0;
  bool _isLevelCompleted = false;
  bool _isLevelFailed = false;
  bool _isStarBreakMode = false;
  String? _hintedArrowId;
  bool _boardInitialized = false;

  /// Current consecutive arrow escape combo count.
  int get comboCount => _comboCount;

  /// Number of currently un-cleared, visually blocking arrows on the board.
  int get activeArrowCount => _activeArrows.length;

  /// Number of luminous escape particle bursts currently animating.
  int get activeBurstCount =>
      _boardRoot.children.whereType<EscapeParticleBurstComponent>().length;

  /// Whether the active level has been completed.
  bool get isLevelCompleted => _isLevelCompleted;

  /// Whether the active level has failed (out of hearts).
  bool get isLevelFailed => _isLevelFailed;

  /// Whether Star Break targeting mode is active.
  bool get isStarBreakMode => _isStarBreakMode;

  /// Currently highlighted Smart Hint arrow id, if any.
  String? get hintedArrowId => _hintedArrowId;

  /// Current target camera zoom level (smoothed in [update]).
  double get targetZoom => _targetZoom;

  /// Current target camera center position in world coordinates.
  Vector2 get targetCameraPosition => _targetCameraPosition.clone();

  /// Active parallax starfield backdrop layer, if loaded.
  StarfieldBackgroundComponent? get starfieldLayer => _starfieldLayer;

  /// Active [ConstellationGlowLayer] for the current level, if loaded.
  ConstellationGlowLayer? get constellationGlowLayer => _constellationGlowLayer;

  /// Active [BoardGridComponent] for the current level, if loaded.
  BoardGridComponent? get boardGridComponent => _gridComponent;

  /// Looks up a currently active (non-escaped) [ArrowComponent] by [arrowId].
  ArrowComponent? arrowById(String arrowId) => _activeArrows[arrowId];

  @override
  Color backgroundColor() => ZenTheme.background;

  /// Computes a responsive logical cell size so any [mask] fits comfortably
  /// inside the safe playable area between the top and bottom HUD on phones,
  /// tablets, and desktop screens — without forcing camera zoom.
  static double computeAdaptiveCellSize({
    required Vector2 viewportSize,
    required ShapeMask mask,
    double fallbackCellSize = ZenTheme.defaultCellSize,
  }) {
    if (viewportSize.x <= 0 ||
        viewportSize.y <= 0 ||
        mask.width <= 0 ||
        mask.height <= 0) {
      return fallbackCellSize;
    }

    final horizontalPadding = (viewportSize.x * 0.06).clamp(20.0, 64.0);
    final verticalReserved = (viewportSize.y * 0.30).clamp(210.0, 290.0);
    final availableWidth = math.max(120.0, viewportSize.x - horizontalPadding);
    final availableHeight = math.max(120.0, viewportSize.y - verticalReserved);

    final fitSize = math.min(
      availableWidth / mask.width,
      availableHeight / mask.height,
    );
    final comfortCap = (viewportSize.x / 7.4).clamp(
      ZenTheme.defaultCellSize,
      ZenTheme.maxCellSize,
    );

    return fitSize.clamp(ZenTheme.minCellSize, comfortCap).toDouble();
  }

  double _resolveCellSize(ShapeMask mask) {
    if (!adaptiveCellSize) {
      return cellSize;
    }
    return computeAdaptiveCellSize(
      viewportSize: size,
      mask: mask,
      fallbackCellSize: cellSize,
    );
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (!adaptiveCellSize || !_boardInitialized) {
      return;
    }
    final nextCellSize = _resolveCellSize(controller.currentLevel.mask);
    if ((nextCellSize - _effectiveCellSize).abs() > 0.5) {
      _rebuildBoardFromCurrentLevel(resetCameraPosition: false);
    }
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    camera.viewfinder.anchor = Anchor.center;
    camera.viewfinder.position = Vector2.zero();
    // Explicit rule: NO forced auto-zoom on level start.
    camera.viewfinder.zoom = 1.0;
    _targetZoom = 1.0;
    _targetCameraPosition.setZero();

    final starfield = StarfieldBackgroundComponent();
    _starfieldLayer = starfield;
    await camera.backdrop.add(starfield);

    await world.add(_boardRoot);
    _boardInitialized = true;
    _rebuildBoardFromCurrentLevel(resetCameraPosition: true);
  }

  /// Loads a new [LevelData] into [controller] and rebuilds the Zen board
  /// without forcing any automatic camera zoom.
  void loadLevel(LevelData level, {bool syncController = true}) {
    if (syncController) {
      controller.loadLevel(level);
    }
    _comboCount = 0;
    _isLevelCompleted = false;
    _isLevelFailed = false;
    _isStarBreakMode = false;
    _hintedArrowId = null;
    _lastReportedHearts = controller.hearts;

    if (_boardInitialized) {
      _rebuildBoardFromCurrentLevel(resetCameraPosition: true);
    }
  }

  /// Rebuilds the visual board to match [controller.currentLevel] (for example
  /// after an undo or restart) without modifying the user's zoom level.
  void syncFromController() {
    _isLevelFailed = controller.hearts <= 0;
    _isLevelCompleted = controller.currentLevel.arrows.every(
      (a) => a.isCleared,
    );
    _lastReportedHearts = controller.hearts;
    if (_boardInitialized) {
      _rebuildBoardFromCurrentLevel(resetCameraPosition: false);
    }
  }

  /// Undoes the last move through [controller] and refreshes the board.
  bool undoLastMove() {
    final undone = controller.undoLastMove();
    if (!undone) {
      return false;
    }
    _comboCount = 0;
    _hintedArrowId = null;
    _isStarBreakMode = false;
    _isLevelCompleted = false;
    _isLevelFailed = controller.hearts <= 0;
    if (_boardInitialized) {
      _rebuildBoardFromCurrentLevel(resetCameraPosition: false);
    }
    return true;
  }

  /// Requests the best hint arrow from [controller] and highlights it in
  /// starlight amber (`#FCD34D`).
  String? showBestHint() {
    clearHint();
    final bestId = controller.requestBestHint();
    if (bestId == null) {
      return null;
    }
    _hintedArrowId = bestId;
    _activeArrows[bestId]?.setHinted(true);
    return bestId;
  }

  /// Clears any active Smart Hint highlight.
  void clearHint() {
    if (_hintedArrowId != null) {
      _activeArrows[_hintedArrowId]?.setHinted(false);
      _hintedArrowId = null;
    }
  }

  /// Enables or disables Star Break targeting mode.
  void setStarBreakMode(bool enabled) {
    _isStarBreakMode = enabled;
    for (final arrow in _activeArrows.values) {
      arrow.setStarBreakTargeted(enabled);
    }
  }

  /// Restores player hearts via [controller] and notifies [onHeartsChanged].
  void restoreHearts() {
    controller.restoreHearts();
    _isLevelFailed = false;
    _reportHeartsIfChanged(controller.hearts, force: true);
  }

  /// Smoothly recenters the camera pan offset and resets zoom to `1.0`.
  void resetCamera() {
    _targetZoom = 1.0;
    _targetCameraPosition.setZero();
  }

  /// Computes the preview laser raycast for [tile], stopping at the front edge
  /// of the closest blocking arrow or extending all the way to the viewport
  /// edge when the escape lane is clear.
  PreviewRayHit computePreviewRay(ArrowTile tile) {
    int? minBlockingSteps;
    final pos = tile.position;

    for (final otherComponent in _activeArrows.values) {
      if (!otherComponent.isVisuallyBlocking) {
        continue;
      }
      final otherTile = otherComponent.tile;
      if (otherTile.id == tile.id) {
        continue;
      }

      final otherPos = otherTile.position;
      final int? steps = switch (tile.direction) {
        ArrowDirection.up =>
          otherPos.x == pos.x && otherPos.y < pos.y ? pos.y - otherPos.y : null,
        ArrowDirection.down =>
          otherPos.x == pos.x && otherPos.y > pos.y ? otherPos.y - pos.y : null,
        ArrowDirection.left =>
          otherPos.y == pos.y && otherPos.x < pos.x ? pos.x - otherPos.x : null,
        ArrowDirection.right =>
          otherPos.y == pos.y && otherPos.x > pos.x ? otherPos.x - pos.x : null,
      };

      if (steps != null &&
          (minBlockingSteps == null || steps < minBlockingSteps)) {
        minBlockingSteps = steps;
      }
    }

    if (minBlockingSteps != null) {
      // Stop right at the facing edge of the blocking tile.
      final hitDistance = math.max(
        _effectiveCellSize * 0.48,
        (minBlockingSteps - 0.42) * _effectiveCellSize,
      );
      return PreviewRayHit(distance: hitDistance, isBlocked: true);
    }

    return PreviewRayHit(
      distance: _distanceToScreenEdge(tile),
      isBlocked: false,
    );
  }

  double _distanceToScreenEdge(ArrowTile tile) {
    final mask = controller.currentLevel.mask;
    final boardSpan = math.max(mask.width, mask.height) * _effectiveCellSize;
    final component = _activeArrows[tile.id];

    if (component == null || size.x <= 0 || size.y <= 0) {
      return boardSpan + _effectiveCellSize * 3.0;
    }

    final zoom = camera.viewfinder.zoom.clamp(
      ZenTheme.minZoom,
      ZenTheme.maxZoom,
    );
    final halfViewW = (size.x * 0.5) / zoom;
    final halfViewH = (size.y * 0.5) / zoom;
    final camPos = camera.viewfinder.position;
    final worldPos = component.position;

    final rawEdgeDistance = switch (tile.direction) {
      ArrowDirection.up => worldPos.y - (camPos.y - halfViewH),
      ArrowDirection.down => (camPos.y + halfViewH) - worldPos.y,
      ArrowDirection.left => worldPos.x - (camPos.x - halfViewW),
      ArrowDirection.right => (camPos.x + halfViewW) - worldPos.x,
    };

    return math.max(
      _effectiveCellSize * 1.5,
      rawEdgeDistance + _effectiveCellSize,
    );
  }

  void _spawnEscapeBurst(ArrowComponent component, {required Color color}) {
    final burst = EscapeParticleBurstComponent(
      origin: component.position,
      direction: component.tile.direction,
      accentColor: color,
      cellSize: _effectiveCellSize,
      priority: 15,
    );
    _boardRoot.add(burst);
  }

  /// Processes a confirmed tap on [arrowId] (invoked by [ArrowComponent] on
  /// tap-up within forgiveness radius, and directly callable in tests).
  TapResult handleArrowTap(String arrowId) {
    if (_isLevelCompleted || _isLevelFailed) {
      return TapResult(
        outcome: TapOutcome.alreadyCleared,
        arrowId: arrowId,
        remainingHearts: controller.hearts,
        levelCompleted: _isLevelCompleted,
        levelFailed: _isLevelFailed,
      );
    }

    if (_isStarBreakMode) {
      return _handleStarBreakTap(arrowId);
    }

    final result = controller.tapArrow(arrowId);
    final component = _activeArrows[arrowId];

    if (_hintedArrowId == arrowId || result.outcome == TapOutcome.escaped) {
      clearHint();
    }

    switch (result.outcome) {
      case TapOutcome.escaped:
        _comboCount += 1;
        // Simultaneous safe release: remove from active map immediately so
        // adjacent/behind arrows can be tapped while this arrow glides off.
        _activeArrows.remove(arrowId);
        if (component != null) {
          _spawnEscapeBurst(
            component,
            color: ZenTheme.arrowColorFor(component.tile.direction),
          );
          component.triggerEscape(travelDistance: _escapeTravelDistance());
        }
        onArrowEscaped?.call(_comboCount);

        if (result.levelCompleted) {
          _triggerLevelCompletion();
        }
      case TapOutcome.blockedFirstTime:
        _comboCount = 0;
        component?.triggerBlockedShake();
        _reportHeartsIfChanged(result.remainingHearts);
        onBlockedTap?.call(result.outcome);
        if (result.levelFailed) {
          _isLevelFailed = true;
          onLevelFailed?.call();
        }
      case TapOutcome.blockedRepeatMercy:
        _comboCount = 0;
        component?.triggerBlockedShake();
        _reportHeartsIfChanged(result.remainingHearts);
        onBlockedTap?.call(result.outcome);
      case TapOutcome.alreadyCleared:
      case TapOutcome.outOfBounds:
        break;
    }

    return result;
  }

  TapResult _handleStarBreakTap(String arrowId) {
    setStarBreakMode(false);
    final broken = controller.starBreakArrow(arrowId);
    if (!broken) {
      return TapResult(
        outcome: TapOutcome.alreadyCleared,
        arrowId: arrowId,
        remainingHearts: controller.hearts,
        levelCompleted: _isLevelCompleted,
        levelFailed: _isLevelFailed,
      );
    }

    clearHint();
    _comboCount += 1;
    final component = _activeArrows.remove(arrowId);
    if (component != null) {
      _spawnEscapeBurst(component, color: ZenTheme.starlightAmber);
      component.triggerStarBreak();
    }
    onArrowEscaped?.call(_comboCount);

    final completed = controller.currentLevel.arrows.every((a) => a.isCleared);
    if (completed) {
      _triggerLevelCompletion();
    }

    return TapResult(
      outcome: TapOutcome.escaped,
      arrowId: arrowId,
      remainingHearts: controller.hearts,
      levelCompleted: completed,
      levelFailed: false,
    );
  }

  void _triggerLevelCompletion() {
    if (_isLevelCompleted) {
      return;
    }
    _isLevelCompleted = true;
    clearHint();
    setStarBreakMode(false);
    _constellationGlowLayer?.triggerReveal();
    onLevelComplete?.call();
  }

  void _reportHeartsIfChanged(int hearts, {bool force = false}) {
    if (force || hearts != _lastReportedHearts) {
      _lastReportedHearts = hearts;
      onHeartsChanged?.call(hearts);
    }
  }

  void _rebuildBoardFromCurrentLevel({required bool resetCameraPosition}) {
    for (final child in _boardRoot.children.toList(growable: false)) {
      child.removeFromParent();
    }
    _activeArrows.clear();

    final level = controller.currentLevel;
    final mask = level.mask;
    _effectiveCellSize = _resolveCellSize(mask);
    _lastReportedHearts = controller.hearts;

    final boardWidth = mask.width * _effectiveCellSize;
    final boardHeight = mask.height * _effectiveCellSize;
    final boardTopLeft = Vector2(-boardWidth * 0.5, -boardHeight * 0.5);

    if (resetCameraPosition) {
      _targetCameraPosition.setZero();
      camera.viewfinder.position = Vector2.zero();
    }

    final grid = BoardGridComponent(
      mask: mask,
      cellSize: _effectiveCellSize,
      position: boardTopLeft,
      priority: 0,
    );
    _gridComponent = grid;
    _boardRoot.add(grid);

    final glowLayer = ConstellationGlowLayer(
      mask: mask,
      cellSize: _effectiveCellSize,
      position: boardTopLeft,
      priority: 20,
    );
    _constellationGlowLayer = glowLayer;
    _boardRoot.add(glowLayer);

    final previewLength =
        math.max(boardWidth, boardHeight) + _effectiveCellSize * 2.0;

    for (final tile in level.arrows) {
      if (tile.isCleared) {
        continue;
      }

      final centerPos = Vector2(
        boardTopLeft.x + (tile.position.x + 0.5) * _effectiveCellSize,
        boardTopLeft.y + (tile.position.y + 0.5) * _effectiveCellSize,
      );

      final arrowComponent = ArrowComponent(
        tile: tile,
        cellSize: _effectiveCellSize,
        basePosition: centerPos,
        previewLaserLength: previewLength,
        resolvePreviewRay: computePreviewRay,
        onTapConfirmed: handleArrowTap,
        canAcceptTap: () => !_isLevelCompleted && !_isLevelFailed,
        onPreviewStarted: _cancelOtherArrowPreviews,
        priority: 10,
      );

      if (_isStarBreakMode) {
        arrowComponent.setStarBreakTargeted(true);
      }
      if (_hintedArrowId == tile.id) {
        arrowComponent.setHinted(true);
      }

      _activeArrows[tile.id] = arrowComponent;
      _boardRoot.add(arrowComponent);
    }

    if (_isLevelCompleted) {
      glowLayer.triggerReveal();
    }
  }

  void _cancelOtherArrowPreviews(String activeArrowId) {
    for (final entry in _activeArrows.entries) {
      if (entry.key != activeArrowId) {
        entry.value.cancelPreview();
      }
    }
  }

  void _cancelAllArrowPreviews() {
    for (final arrow in _activeArrows.values) {
      arrow.cancelPreview();
    }
  }

  double _escapeTravelDistance() {
    final mask = controller.currentLevel.mask;
    final boardSpan = math.max(mask.width, mask.height) * _effectiveCellSize;
    return boardSpan + _effectiveCellSize * 3.5;
  }

  Vector2 _clampCameraPosition(Vector2 rawPosition) {
    final mask = controller.currentLevel.mask;
    final maxPanX =
        (mask.width * _effectiveCellSize) * 0.65 + _effectiveCellSize * 2.0;
    final maxPanY =
        (mask.height * _effectiveCellSize) * 0.65 + _effectiveCellSize * 2.0;
    return Vector2(
      rawPosition.x.clamp(-maxPanX, maxPanX).toDouble(),
      rawPosition.y.clamp(-maxPanY, maxPanY).toDouble(),
    );
  }

  @override
  void onScaleStart(ScaleStartInfo info) {
    _startZoom = _targetZoom;
    _cancelAllArrowPreviews();
  }

  @override
  void onScaleUpdate(ScaleUpdateInfo info) {
    // Pinch-to-zoom (supports 2+ finger scale gestures).
    final scaleFactor = info.raw.scale;
    if (info.pointerCount >= 2 || (scaleFactor - 1.0).abs() > 0.001) {
      _targetZoom = (_startZoom * scaleFactor).clamp(
        ZenTheme.minZoom,
        ZenTheme.maxZoom,
      );
    }

    // Drag-to-pan (works smoothly for both 1-finger drag and 2-finger pan).
    final focalDelta = info.delta.global;
    if (!focalDelta.isZero()) {
      final zoom = camera.viewfinder.zoom.clamp(
        ZenTheme.minZoom,
        ZenTheme.maxZoom,
      );
      final nextPosition = _targetCameraPosition - (focalDelta / zoom);
      _targetCameraPosition.setFrom(_clampCameraPosition(nextPosition));
    }
  }

  @override
  void onScaleEnd(ScaleEndInfo info) {
    _startZoom = _targetZoom;
  }

  @override
  void update(double dt) {
    super.update(dt);

    // Frame-rate independent exponential smoothing for pinch-to-zoom & pan.
    final alpha = (1.0 - math.exp(-ZenTheme.cameraSmoothing * dt)).clamp(
      0.0,
      1.0,
    );

    final currentZoom = camera.viewfinder.zoom;
    if ((_targetZoom - currentZoom).abs() > 0.0005) {
      camera.viewfinder.zoom =
          currentZoom + (_targetZoom - currentZoom) * alpha;
    } else if (currentZoom != _targetZoom) {
      camera.viewfinder.zoom = _targetZoom;
    }

    final currentPos = camera.viewfinder.position;
    if (currentPos.distanceToSquared(_targetCameraPosition) > 0.01) {
      camera.viewfinder.position = Vector2(
        currentPos.x + (_targetCameraPosition.x - currentPos.x) * alpha,
        currentPos.y + (_targetCameraPosition.y - currentPos.y) * alpha,
      );
    } else if (currentPos != _targetCameraPosition) {
      camera.viewfinder.position = _targetCameraPosition.clone();
    }
  }
}
