import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';

import 'arrow_component.dart';
import 'constellation_glow_layer.dart';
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
    this.onLevelComplete,
    this.onHeartsChanged,
    this.onArrowEscaped,
    this.onLevelFailed,
    this.onBlockedTap,
  });

  /// Core gameplay session controller (injected via shared contract).
  final IGameSessionController controller;

  /// Logical grid cell size in world units.
  final double cellSize;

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

  /// Active [ConstellationGlowLayer] for the current level, if loaded.
  ConstellationGlowLayer? get constellationGlowLayer => _constellationGlowLayer;

  /// Active [BoardGridComponent] for the current level, if loaded.
  BoardGridComponent? get boardGridComponent => _gridComponent;

  /// Looks up a currently active (non-escaped) [ArrowComponent] by [arrowId].
  ArrowComponent? arrowById(String arrowId) => _activeArrows[arrowId];

  @override
  Color backgroundColor() => ZenTheme.background;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    camera.viewfinder.anchor = Anchor.center;
    camera.viewfinder.position = Vector2.zero();
    // Explicit rule: NO forced auto-zoom on level start.
    camera.viewfinder.zoom = 1.0;
    _targetZoom = 1.0;
    _targetCameraPosition.setZero();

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
        component?.triggerEscape(travelDistance: _escapeTravelDistance());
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
    component?.triggerStarBreak();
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
    _lastReportedHearts = controller.hearts;

    final boardWidth = mask.width * cellSize;
    final boardHeight = mask.height * cellSize;
    final boardTopLeft = Vector2(-boardWidth * 0.5, -boardHeight * 0.5);

    if (resetCameraPosition) {
      _targetCameraPosition.setZero();
      camera.viewfinder.position = Vector2.zero();
    }

    final grid = BoardGridComponent(
      mask: mask,
      cellSize: cellSize,
      position: boardTopLeft,
      priority: 0,
    );
    _gridComponent = grid;
    _boardRoot.add(grid);

    final glowLayer = ConstellationGlowLayer(
      mask: mask,
      cellSize: cellSize,
      position: boardTopLeft,
      priority: 20,
    );
    _constellationGlowLayer = glowLayer;
    _boardRoot.add(glowLayer);

    final previewLength = math.max(boardWidth, boardHeight) + cellSize * 2.0;

    for (final tile in level.arrows) {
      if (tile.isCleared) {
        continue;
      }

      final centerPos = Vector2(
        boardTopLeft.x + (tile.position.x + 0.5) * cellSize,
        boardTopLeft.y + (tile.position.y + 0.5) * cellSize,
      );

      final arrowComponent = ArrowComponent(
        tile: tile,
        cellSize: cellSize,
        basePosition: centerPos,
        previewLaserLength: previewLength,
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
    final boardSpan = math.max(mask.width, mask.height) * cellSize;
    return boardSpan + cellSize * 3.5;
  }

  Vector2 _clampCameraPosition(Vector2 rawPosition) {
    final mask = controller.currentLevel.mask;
    final maxPanX = (mask.width * cellSize) * 0.65 + cellSize * 2.0;
    final maxPanY = (mask.height * cellSize) * 0.65 + cellSize * 2.0;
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
