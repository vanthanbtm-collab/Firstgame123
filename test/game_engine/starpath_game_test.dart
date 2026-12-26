import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/game_engine/constellation_glow_layer.dart';
import 'package:star_arrow_escape/game_engine/starpath_game.dart';
import 'package:star_arrow_escape/game_engine/zen_theme.dart';

/// Lightweight in-memory [IGameSessionController] fake for isolated engine
/// tests (zero dependency on `lib/game_core/`).
class _FakeGameSessionController implements IGameSessionController {
  _FakeGameSessionController(LevelData initialLevel)
    : _currentLevel = initialLevel,
      _hearts = initialLevel.maxHearts;

  LevelData _currentLevel;
  int _hearts;
  int _undoCharges = 3;
  String? _lastBlockedArrowId;
  final List<String> _clearedHistory = <String>[];
  final List<String> tappedIds = <String>[];

  @override
  LevelData get currentLevel => _currentLevel;

  @override
  int get hearts => _hearts;

  @override
  int get undoCharges => _undoCharges;

  @override
  String? get lastBlockedArrowId => _lastBlockedArrowId;

  @override
  void loadLevel(LevelData level) {
    _currentLevel = level;
    _hearts = level.maxHearts;
    _lastBlockedArrowId = null;
    _clearedHistory.clear();
  }

  bool _canEscape(ArrowTile target) {
    final dx = switch (target.direction) {
      ArrowDirection.left => -1,
      ArrowDirection.right => 1,
      ArrowDirection.up || ArrowDirection.down => 0,
    };
    final dy = switch (target.direction) {
      ArrowDirection.up => -1,
      ArrowDirection.down => 1,
      ArrowDirection.left || ArrowDirection.right => 0,
    };

    for (final other in _currentLevel.arrows) {
      if (other.id == target.id || other.isCleared) {
        continue;
      }
      final rx = other.position.x - target.position.x;
      final ry = other.position.y - target.position.y;
      if (dx != 0 && ry == 0 && (rx * dx) > 0) {
        return false;
      }
      if (dy != 0 && rx == 0 && (ry * dy) > 0) {
        return false;
      }
    }
    return true;
  }

  @override
  TapResult tapArrow(String arrowId) {
    tappedIds.add(arrowId);
    final index = _currentLevel.arrows.indexWhere((a) => a.id == arrowId);
    if (index < 0) {
      return TapResult(
        outcome: TapOutcome.outOfBounds,
        arrowId: arrowId,
        remainingHearts: _hearts,
        levelCompleted: false,
        levelFailed: _hearts <= 0,
      );
    }

    final target = _currentLevel.arrows[index];
    if (target.isCleared) {
      return TapResult(
        outcome: TapOutcome.alreadyCleared,
        arrowId: arrowId,
        remainingHearts: _hearts,
        levelCompleted: _currentLevel.arrows.every((a) => a.isCleared),
        levelFailed: _hearts <= 0,
      );
    }

    if (_canEscape(target)) {
      final updatedArrows = List<ArrowTile>.from(_currentLevel.arrows);
      updatedArrows[index] = target.copyWith(isCleared: true);
      _currentLevel = LevelData(
        levelNumber: _currentLevel.levelNumber,
        seed: _currentLevel.seed,
        mask: _currentLevel.mask,
        arrows: updatedArrows,
        maxHearts: _currentLevel.maxHearts,
      );
      _clearedHistory.add(arrowId);
      _lastBlockedArrowId = null;

      final completed = _currentLevel.arrows.every((a) => a.isCleared);
      return TapResult(
        outcome: TapOutcome.escaped,
        arrowId: arrowId,
        remainingHearts: _hearts,
        levelCompleted: completed,
        levelFailed: false,
      );
    }

    // Blocked: apply repeat-tap mercy rule on same consecutive arrow.
    if (_lastBlockedArrowId == arrowId) {
      return TapResult(
        outcome: TapOutcome.blockedRepeatMercy,
        arrowId: arrowId,
        remainingHearts: _hearts,
        levelCompleted: false,
        levelFailed: _hearts <= 0,
      );
    }

    _lastBlockedArrowId = arrowId;
    _hearts = (_hearts - 1).clamp(0, _currentLevel.maxHearts);
    return TapResult(
      outcome: TapOutcome.blockedFirstTime,
      arrowId: arrowId,
      remainingHearts: _hearts,
      levelCompleted: false,
      levelFailed: _hearts <= 0,
    );
  }

  @override
  bool undoLastMove() {
    if (_clearedHistory.isEmpty || _undoCharges <= 0) {
      return false;
    }
    final lastId = _clearedHistory.removeLast();
    _undoCharges -= 1;
    final updatedArrows = _currentLevel.arrows
        .map((a) => a.id == lastId ? a.copyWith(isCleared: false) : a)
        .toList(growable: false);
    _currentLevel = LevelData(
      levelNumber: _currentLevel.levelNumber,
      seed: _currentLevel.seed,
      mask: _currentLevel.mask,
      arrows: updatedArrows,
      maxHearts: _currentLevel.maxHearts,
    );
    return true;
  }

  @override
  bool starBreakArrow(String arrowId) {
    final index = _currentLevel.arrows.indexWhere((a) => a.id == arrowId);
    if (index < 0 || _currentLevel.arrows[index].isCleared) {
      return false;
    }
    final updatedArrows = List<ArrowTile>.from(_currentLevel.arrows);
    updatedArrows[index] = updatedArrows[index].copyWith(isCleared: true);
    _currentLevel = LevelData(
      levelNumber: _currentLevel.levelNumber,
      seed: _currentLevel.seed,
      mask: _currentLevel.mask,
      arrows: updatedArrows,
      maxHearts: _currentLevel.maxHearts,
    );
    _clearedHistory.add(arrowId);
    _lastBlockedArrowId = null;
    return true;
  }

  @override
  void restoreHearts() {
    _hearts = _currentLevel.maxHearts;
    _lastBlockedArrowId = null;
  }

  @override
  String? requestBestHint() {
    for (final arrow in _currentLevel.arrows) {
      if (!arrow.isCleared && _canEscape(arrow)) {
        return arrow.id;
      }
    }
    return null;
  }
}

LevelData _buildSampleLevel({
  int width = 5,
  int height = 5,
  bool includeStarNodes = true,
}) {
  final activeCells = <GridPoint>{
    const GridPoint(1, 1),
    const GridPoint(2, 1),
    const GridPoint(3, 1),
    const GridPoint(2, 2),
  };

  final mask = ShapeMask(
    maskId: 'orion_belt_sample',
    title: 'Orion Belt',
    category: 'constellation',
    funFact: 'Alnitak, Alnilam, and Mintaka form the iconic Belt of Orion.',
    width: width,
    height: height,
    activeCells: activeCells,
    starNodes: includeStarNodes
        ? const [
            GridPoint(1, 1),
            GridPoint(2, 1),
            GridPoint(3, 1),
            GridPoint(2, 2),
          ]
        : const [],
  );

  // Layout:
  // - a1 at (1, 1) facing right -> blocked initially by a2 at (2, 1) & a3 at (3, 1)
  // - a2 at (2, 1) facing right -> blocked initially by a3 at (3, 1)
  // - a3 at (3, 1) facing right -> FREE to escape immediately
  // - a4 at (2, 2) facing up -> blocked initially by a2 at (2, 1)
  return LevelData(
    levelNumber: 1,
    seed: 42,
    mask: mask,
    arrows: const [
      ArrowTile(
        id: 'a1',
        position: GridPoint(1, 1),
        direction: ArrowDirection.right,
      ),
      ArrowTile(
        id: 'a2',
        position: GridPoint(2, 1),
        direction: ArrowDirection.right,
      ),
      ArrowTile(
        id: 'a3',
        position: GridPoint(3, 1),
        direction: ArrowDirection.right,
      ),
      ArrowTile(
        id: 'a4',
        position: GridPoint(2, 2),
        direction: ArrowDirection.up,
      ),
    ],
    maxHearts: 3,
  );
}

Future<void> _pumpGame(WidgetTester tester, StarPathGame game) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(width: 400, height: 800, child: GameWidget(game: game)),
    ),
  );
  // Allow Flame onLoad and initial mount/update frames to complete.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
}

void main() {
  group('ZenTheme', () {
    test('defines exact OLED dark-mode palette hex values', () {
      expect(ZenTheme.background, const Color(0xFF090D16));
      expect(ZenTheme.gridDot, const Color(0xFF1E293B));
      expect(ZenTheme.activeArrow, const Color(0xFF38BDF8));
      expect(ZenTheme.starlightAmber, const Color(0xFFFCD34D));
      expect(ZenTheme.blockedCoral, const Color(0xFFF87171));
    });

    test('defines 4 distinct calm Zen directional colors', () {
      final colors = <Color>{
        ZenTheme.arrowColorFor(ArrowDirection.up),
        ZenTheme.arrowColorFor(ArrowDirection.down),
        ZenTheme.arrowColorFor(ArrowDirection.left),
        ZenTheme.arrowColorFor(ArrowDirection.right),
      };
      expect(colors.length, 4);
      expect(ZenTheme.arrowColorFor(ArrowDirection.up), ZenTheme.arrowUp);
      expect(ZenTheme.arrowColorFor(ArrowDirection.down), ZenTheme.arrowDown);
      expect(ZenTheme.arrowColorFor(ArrowDirection.left), ZenTheme.arrowLeft);
      expect(ZenTheme.arrowColorFor(ArrowDirection.right), ZenTheme.arrowRight);
    });
  });

  group('StarPathGame board & lifecycle', () {
    testWidgets(
      'builds board cleanly from sample LevelData with NO forced auto-zoom',
      (tester) async {
        final controller = _FakeGameSessionController(
          _buildSampleLevel(width: 12, height: 12),
        );
        final game = StarPathGame(controller: controller);

        await _pumpGame(tester, game);

        expect(game.backgroundColor(), ZenTheme.background);
        expect(game.activeArrowCount, 4);
        expect(game.boardGridComponent, isNotNull);
        expect(game.constellationGlowLayer, isNotNull);
        expect(game.constellationGlowLayer!.isRevealing, isFalse);

        // Explicit requirement: NO forced auto-zoom on level start.
        expect(game.camera.viewfinder.zoom, 1.0);
        expect(game.targetZoom, 1.0);
        expect(game.camera.viewfinder.position, Vector2.zero());
      },
    );

    testWidgets('loadLevel rebuilds board cleanly without altering user zoom', (
      tester,
    ) async {
      final controller = _FakeGameSessionController(_buildSampleLevel());
      final game = StarPathGame(controller: controller);
      await _pumpGame(tester, game);

      // Simulate user zooming in manually.
      game.camera.viewfinder.zoom = 1.4;
      game.onScaleStart(ScaleStartInfo.fromDetails(game, ScaleStartDetails()));
      game.onScaleUpdate(
        ScaleUpdateInfo.fromDetails(
          game,
          ScaleUpdateDetails(scale: 1.4, pointerCount: 2),
        ),
      );
      game.update(0.5);

      final zoomBeforeLoad = game.targetZoom;
      game.loadLevel(_buildSampleLevel(width: 9, height: 9));
      await tester.pump(const Duration(milliseconds: 16));

      expect(game.activeArrowCount, 4);
      expect(game.targetZoom, zoomBeforeLoad);
    });
  });

  group('Zero Accidental Tap UX & ArrowComponent animations', () {
    testWidgets(
      'tap-down shows preview without executing tapArrow; tap-cancel aborts',
      (tester) async {
        final controller = _FakeGameSessionController(_buildSampleLevel());
        final game = StarPathGame(controller: controller);
        await _pumpGame(tester, game);

        final arrow = game.arrowById('a3')!;
        final downEvent = TapDownEvent(
          1,
          game,
          TapDownDetails(globalPosition: const Offset(200, 400)),
        );

        arrow.onTapDown(downEvent);
        expect(arrow.isPreviewing, isTrue);
        expect(controller.tappedIds, isEmpty);

        // Render frame with active dashed laser preview to verify zero errors.
        await tester.pump(const Duration(milliseconds: 16));

        arrow.onTapCancel(TapCancelEvent(1));
        expect(arrow.isPreviewing, isFalse);
        expect(controller.tappedIds, isEmpty);
      },
    );

    testWidgets(
      'tap-up outside forgivenessRadius does NOT execute controller.tapArrow',
      (tester) async {
        final controller = _FakeGameSessionController(_buildSampleLevel());
        final game = StarPathGame(controller: controller);
        await _pumpGame(tester, game);

        final arrow = game.arrowById('a3')!;
        arrow.onTapDown(
          TapDownEvent(
            7,
            game,
            TapDownDetails(globalPosition: const Offset(200, 400)),
          ),
        );
        expect(arrow.isPreviewing, isTrue);

        // Drift beyond ZenTheme.tapForgivenessRadius (28px).
        arrow.onTapUp(
          TapUpEvent(
            7,
            game,
            TapUpDetails(
              kind: PointerDeviceKind.touch,
              globalPosition: const Offset(260, 400),
            ),
          ),
        );

        expect(arrow.isPreviewing, isFalse);
        expect(controller.tappedIds, isEmpty);
        expect(game.activeArrowCount, 4);
      },
    );

    testWidgets(
      'tap-up within forgivenessRadius executes tapArrow, triggers 220ms '
      'slide-off, simultaneous safe release, and fires onArrowEscaped',
      (tester) async {
        final controller = _FakeGameSessionController(_buildSampleLevel());
        final escapedCombos = <int>[];
        final game = StarPathGame(
          controller: controller,
          onArrowEscaped: escapedCombos.add,
        );
        await _pumpGame(tester, game);

        final a3 = game.arrowById('a3')!;
        final a3StartX = a3.position.x;

        a3.onTapDown(
          TapDownEvent(
            2,
            game,
            TapDownDetails(globalPosition: const Offset(200, 400)),
          ),
        );
        a3.onTapUp(
          TapUpEvent(
            2,
            game,
            TapUpDetails(
              kind: PointerDeviceKind.touch,
              globalPosition: const Offset(206, 404),
            ),
          ),
        );

        expect(controller.tappedIds, ['a3']);
        expect(a3.isEscaping, isTrue);
        // Simultaneous safe release: immediately non-blocking visually & hit-test.
        expect(a3.isVisuallyBlocking, isFalse);
        expect(a3.containsLocalPoint(Vector2(20, 20)), isFalse);
        expect(escapedCombos, [1]);

        // Advance mid-animation (110ms) and verify arrow slid right smoothly.
        game.update(0.110);
        await tester.pump(const Duration(milliseconds: 16));
        expect(a3.position.x, greaterThan(a3StartX));

        // Immediately tap a2 while a3 is still mid-exit (simultaneous safe release).
        final a2Result = game.handleArrowTap('a2');
        expect(a2Result.outcome, TapOutcome.escaped);
        expect(escapedCombos, [1, 2]);
        expect(game.comboCount, 2);

        // Finish a3's 220ms exit animation -> removed cleanly from parent.
        game.update(0.150);
        await tester.pump(const Duration(milliseconds: 16));
        expect(a3.isMounted, isFalse);
      },
    );

    testWidgets(
      'blocked tap plays 180ms horizontal shake + coral pulse, respects mercy '
      'rule, and notifies onHeartsChanged / onLevelFailed',
      (tester) async {
        final controller = _FakeGameSessionController(_buildSampleLevel());
        final heartEvents = <int>[];
        var levelFailedCalls = 0;

        final game = StarPathGame(
          controller: controller,
          onHeartsChanged: heartEvents.add,
          onLevelFailed: () => levelFailedCalls += 1,
        );
        await _pumpGame(tester, game);

        final a1 = game.arrowById('a1')!;
        final basePos = a1.position.clone();

        // First blocked tap on a1 -> loses 1 heart (3 -> 2).
        final r1 = game.handleArrowTap('a1');
        expect(r1.outcome, TapOutcome.blockedFirstTime);
        expect(a1.isShaking, isTrue);
        expect(heartEvents, [2]);

        // Mid-shake frame renders without throwing.
        game.update(0.045);
        await tester.pump(const Duration(milliseconds: 16));
        expect(a1.position.y, basePos.y);

        // Complete 180ms shake -> returns cleanly to base position.
        game.update(0.160);
        expect(a1.isShaking, isFalse);
        expect(a1.position.x, closeTo(basePos.x, 0.001));

        // Repeat tap on same blocked arrow -> mercy rule (hearts stay 2).
        final r2 = game.handleArrowTap('a1');
        expect(r2.outcome, TapOutcome.blockedRepeatMercy);
        expect(a1.isShaking, isTrue);
        expect(heartEvents, [2]);

        // Tap different blocked arrows until hearts reach 0.
        game.handleArrowTap('a4'); // 2 -> 1
        game.handleArrowTap('a2'); // 1 -> 0
        expect(heartEvents, [2, 1, 0]);
        expect(game.isLevelFailed, isTrue);
        expect(levelFailedCalls, 1);

        // Restore hearts re-enables play and notifies UI.
        game.restoreHearts();
        expect(game.isLevelFailed, isFalse);
        expect(heartEvents, [2, 1, 0, 3]);
      },
    );
  });

  group('ConstellationGlowLayer & level completion', () {
    testWidgets(
      'completing the last arrow triggers golden constellation glow and '
      'onLevelComplete callback',
      (tester) async {
        final controller = _FakeGameSessionController(_buildSampleLevel());
        var completeCount = 0;
        final escapedCombos = <int>[];

        final game = StarPathGame(
          controller: controller,
          onLevelComplete: () => completeCount += 1,
          onArrowEscaped: escapedCombos.add,
        );
        await _pumpGame(tester, game);

        // Solve in valid order: a3 -> a2 -> a1 -> a4.
        expect(game.handleArrowTap('a3').outcome, TapOutcome.escaped);
        expect(game.handleArrowTap('a2').outcome, TapOutcome.escaped);
        expect(game.handleArrowTap('a1').outcome, TapOutcome.escaped);
        expect(game.isLevelCompleted, isFalse);
        expect(completeCount, 0);

        final finalResult = game.handleArrowTap('a4');
        expect(finalResult.outcome, TapOutcome.escaped);
        expect(finalResult.levelCompleted, isTrue);
        expect(game.isLevelCompleted, isTrue);
        expect(completeCount, 1);
        expect(escapedCombos, [1, 2, 3, 4]);

        final glow = game.constellationGlowLayer!;
        expect(glow.isRevealing, isTrue);
        expect(glow.starNodePositions.length, 4);
        expect(glow.particleCount, greaterThan(0));

        // Pump through full constellation reveal + twinkling frames.
        for (int i = 0; i < 12; i++) {
          game.update(0.10);
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(glow.revealProgress, 1.0);
      },
    );

    testWidgets('ConstellationGlowLayer handles empty starNodes gracefully', (
      tester,
    ) async {
      final level = _buildSampleLevel(includeStarNodes: false);
      final glow = ConstellationGlowLayer(
        mask: level.mask,
        cellSize: ZenTheme.defaultCellSize,
      );
      final controller = _FakeGameSessionController(level);
      final game = StarPathGame(controller: controller);
      await _pumpGame(tester, game);

      await game.world.add(glow);
      glow.triggerReveal();
      game.update(0.5);
      await tester.pump(const Duration(milliseconds: 16));

      expect(glow.isRevealing, isTrue);
      expect(glow.starNodePositions, isEmpty);
    });
  });

  group('Hint, Undo, Star Break & Camera Gestures', () {
    testWidgets(
      'showBestHint, undoLastMove, and Star Break mode work cleanly',
      (tester) async {
        final controller = _FakeGameSessionController(_buildSampleLevel());
        final game = StarPathGame(controller: controller);
        await _pumpGame(tester, game);

        // Smart Hint highlights free arrow 'a3'.
        final hintedId = game.showBestHint();
        expect(hintedId, 'a3');
        expect(game.arrowById('a3')!.isHinted, isTrue);
        await tester.pump(const Duration(milliseconds: 16));

        // Tap hinted arrow -> clears hint & escapes.
        game.handleArrowTap('a3');
        expect(game.hintedArrowId, isNull);
        expect(game.activeArrowCount, 3);

        // Undo brings 'a3' back onto the board cleanly.
        expect(game.undoLastMove(), isTrue);
        await tester.pump(const Duration(milliseconds: 16));
        expect(game.activeArrowCount, 4);
        expect(game.arrowById('a3'), isNotNull);

        // Star Break mode breaks even a blocked arrow ('a1') without losing hearts.
        game.setStarBreakMode(true);
        expect(game.isStarBreakMode, isTrue);
        expect(game.arrowById('a1')!.isStarBreakTargeted, isTrue);

        final breakResult = game.handleArrowTap('a1');
        expect(breakResult.outcome, TapOutcome.escaped);
        expect(game.isStarBreakMode, isFalse);
        expect(controller.hearts, 3);
        expect(game.activeArrowCount, 3);

        // Finish Star Break dissolve animation cleanly.
        game.update(0.30);
        await tester.pump(const Duration(milliseconds: 16));
      },
    );

    testWidgets(
      'ScaleDetector handles pinch-to-zoom, drag-to-pan, and cancels previews',
      (tester) async {
        final controller = _FakeGameSessionController(_buildSampleLevel());
        final game = StarPathGame(controller: controller);
        await _pumpGame(tester, game);

        // Start tap preview on an arrow, then start a scale/pan gesture.
        final a3 = game.arrowById('a3')!;
        a3.onTapDown(
          TapDownEvent(
            9,
            game,
            TapDownDetails(globalPosition: const Offset(200, 400)),
          ),
        );
        expect(a3.isPreviewing, isTrue);

        game.onScaleStart(
          ScaleStartInfo.fromDetails(game, ScaleStartDetails(pointerCount: 2)),
        );
        expect(a3.isPreviewing, isFalse);

        // Pinch zoom in + pan delta.
        game.onScaleUpdate(
          ScaleUpdateInfo.fromDetails(
            game,
            ScaleUpdateDetails(
              scale: 1.8,
              pointerCount: 2,
              focalPointDelta: const Offset(30, -20),
            ),
          ),
        );
        game.onScaleEnd(ScaleEndInfo.fromDetails(ScaleEndDetails()));

        expect(game.targetZoom, closeTo(1.8, 0.001));
        expect(game.targetCameraPosition.x, lessThan(0));
        expect(game.targetCameraPosition.y, greaterThan(0));

        // Smooth camera damping approaches target cleanly.
        for (int i = 0; i < 20; i++) {
          game.update(0.05);
        }
        expect(game.camera.viewfinder.zoom, closeTo(1.8, 0.01));

        // Clamping check beyond maxZoom.
        game.onScaleStart(
          ScaleStartInfo.fromDetails(game, ScaleStartDetails(pointerCount: 2)),
        );
        game.onScaleUpdate(
          ScaleUpdateInfo.fromDetails(
            game,
            ScaleUpdateDetails(scale: 10.0, pointerCount: 2),
          ),
        );
        expect(game.targetZoom, ZenTheme.maxZoom);

        game.resetCamera();
        expect(game.targetZoom, 1.0);
        expect(game.targetCameraPosition, Vector2.zero());
      },
    );

    testWidgets(
      'end-to-end GameWidget pointer tap previews on down and escapes on up, '
      'while dragging from an arrow cancels tap and pans cleanly',
      (tester) async {
        final controller = _FakeGameSessionController(_buildSampleLevel());
        final escapedCombos = <int>[];
        final game = StarPathGame(
          controller: controller,
          onArrowEscaped: escapedCombos.add,
        );
        await _pumpGame(tester, game);

        final gameCenter = tester.getCenter(
          find.byType(GameWidget<StarPathGame>),
        );
        // a3 is at GridPoint(3, 1) on a 5x5 board -> world offset (+52, -52).
        final a3ScreenPos = gameCenter + const Offset(52, -52);

        // 1. Touch down and drag -> should cancel preview & pan camera, NOT tap.
        final dragGesture = await tester.startGesture(a3ScreenPos);
        await tester.pump(const Duration(milliseconds: 50));
        expect(game.arrowById('a3')!.isPreviewing, isTrue);
        expect(controller.tappedIds, isEmpty);

        await dragGesture.moveBy(const Offset(60, 0));
        await tester.pump(const Duration(milliseconds: 50));
        await dragGesture.up();
        await tester.pump(const Duration(milliseconds: 50));

        expect(game.arrowById('a3')!.isPreviewing, isFalse);
        expect(controller.tappedIds, isEmpty);

        // Recenter camera and perform an intentional tap on a3.
        game.resetCamera();
        game.camera.viewfinder.position = Vector2.zero();
        await tester.pump(const Duration(milliseconds: 16));

        final tapGesture = await tester.startGesture(a3ScreenPos);
        await tester.pump(const Duration(milliseconds: 50));
        expect(game.arrowById('a3')!.isPreviewing, isTrue);
        expect(controller.tappedIds, isEmpty);

        await tapGesture.up();
        await tester.pump(const Duration(milliseconds: 50));

        expect(controller.tappedIds, ['a3']);
        expect(escapedCombos, [1]);
        expect(game.activeArrowCount, 3);
      },
    );
  });

  group('Visual Polish: Starfield, Raycast Laser & Escape Particles', () {
    testWidgets(
      'mounts subtle parallax starfield, raycasts blocked vs clear preview '
      'lasers, and spawns self-cleaning particle bursts on escape',
      (tester) async {
        final controller = _FakeGameSessionController(_buildSampleLevel());
        final game = StarPathGame(controller: controller);
        await _pumpGame(tester, game);

        // 1. Subtle parallax starfield mounted in camera backdrop.
        expect(game.starfieldLayer, isNotNull);
        expect(game.starfieldLayer!.isMounted, isTrue);
        expect(game.starfieldLayer!.starCount, greaterThan(0));

        // 2. Raycast preview laser stops at first blocker for blocked arrow a1
        //    and extends to screen edge for clear arrow a3.
        final a1 = game.arrowById('a1')!;
        final a3 = game.arrowById('a3')!;
        expect(a1.resolvedStrokeColor, ZenTheme.arrowRight);
        expect(game.arrowById('a4')!.resolvedStrokeColor, ZenTheme.arrowUp);

        final blockedRay = game.computePreviewRay(a1.tile);
        final clearRay = game.computePreviewRay(a3.tile);
        expect(blockedRay.isBlocked, isTrue);
        expect(clearRay.isBlocked, isFalse);
        expect(clearRay.distance, greaterThan(blockedRay.distance));

        // Render both blocked and clear laser previews cleanly.
        a1.onTapDown(
          TapDownEvent(
            11,
            game,
            TapDownDetails(globalPosition: const Offset(150, 400)),
          ),
        );
        expect(a1.currentPreviewRay?.isBlocked, isTrue);
        await tester.pump(const Duration(milliseconds: 16));
        a1.onTapCancel(TapCancelEvent(11));

        a3.onTapDown(
          TapDownEvent(
            12,
            game,
            TapDownDetails(globalPosition: const Offset(250, 400)),
          ),
        );
        expect(a3.currentPreviewRay?.isBlocked, isFalse);
        await tester.pump(const Duration(milliseconds: 16));
        a3.onTapCancel(TapCancelEvent(12));

        // 3. Escaping arrow spawns a luminous particle burst that cleans itself up.
        expect(game.activeBurstCount, 0);
        game.handleArrowTap('a3');
        await tester.pump(const Duration(milliseconds: 16));
        expect(game.activeBurstCount, 1);

        // Advance beyond escapeBurstDuration -> burst removes itself cleanly.
        for (int i = 0; i < 6; i++) {
          game.update(0.10);
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(game.activeBurstCount, 0);
      },
    );

    test('computeAdaptiveCellSize scales arrows smoothly for compact phones vs wide tablets', () {
      final wideMask = _buildSampleLevel(width: 9, height: 7).mask;
      final phoneCell = StarPathGame.computeAdaptiveCellSize(
        viewportSize: Vector2(360, 792),
        mask: wideMask,
      );
      final desktopCell = StarPathGame.computeAdaptiveCellSize(
        viewportSize: Vector2(1280, 800),
        mask: wideMask,
      );

      // 9 columns fit inside 360dp phone without horizontal clipping.
      expect(phoneCell * wideMask.width, lessThan(360.0));
      expect(phoneCell, greaterThanOrEqualTo(ZenTheme.minCellSize));
      // Desktop/tablet scales larger up to maxCellSize.
      expect(desktopCell, greaterThan(phoneCell));
      expect(desktopCell, lessThanOrEqualTo(ZenTheme.maxCellSize));
    });
  });
}
