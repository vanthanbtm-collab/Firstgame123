import 'package:flutter_test/flutter_test.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/game_core/game_core.dart';

void main() {
  group('RNG (Mulberry32 + FNV-1a)', () {
    test('fnv1a32 is deterministic and sensitive to level, seed, subSeed', () {
      final int h1 = fnv1a32(1, 42);
      final int h2 = fnv1a32(1, 42);
      final int hDiffLevel = fnv1a32(2, 42);
      final int hDiffSeed = fnv1a32(1, 43);
      final int hDiffSubSeed = fnv1a32(1, 42, subSeed: 1);

      expect(h1, equals(h2));
      expect(h1, isNot(equals(hDiffLevel)));
      expect(h1, isNot(equals(hDiffSeed)));
      expect(h1, isNot(equals(hDiffSubSeed)));
    });

    test('Mulberry32 produces identical sequences for identical seeds', () {
      final Mulberry32 a = Mulberry32.fromLevel(levelNumber: 7, seed: 1337);
      final Mulberry32 b = Mulberry32.fromLevel(levelNumber: 7, seed: 1337);
      final Mulberry32 c = Mulberry32.fromLevel(levelNumber: 7, seed: 1338);

      final List<int> seqA = List<int>.generate(20, (_) => a.nextUint32());
      final List<int> seqB = List<int>.generate(20, (_) => b.nextUint32());
      final List<int> seqC = List<int>.generate(20, (_) => c.nextUint32());

      expect(seqA, equals(seqB));
      expect(seqA, isNot(equals(seqC)));
    });

    test(
      'Mulberry32 helper methods respect bounds and shuffle deterministically',
      () {
        final Mulberry32 rng = Mulberry32(98765);
        for (int i = 0; i < 200; i++) {
          final double d = rng.nextDouble();
          expect(d, greaterThanOrEqualTo(0.0));
          expect(d, lessThan(1.0));

          final int n = rng.nextInt(13);
          expect(n, greaterThanOrEqualTo(0));
          expect(n, lessThan(13));
        }

        final List<int> list1 = <int>[1, 2, 3, 4, 5, 6, 7, 8];
        final List<int> list2 = <int>[1, 2, 3, 4, 5, 6, 7, 8];
        Mulberry32(555).shuffle(list1);
        Mulberry32(555).shuffle(list2);
        expect(list1, equals(list2));
        expect(list1.toSet(), equals(<int>{1, 2, 3, 4, 5, 6, 7, 8}));
      },
    );
  });

  group('ShapeMasks catalog', () {
    test(
      'contains exactly 20 masks: 10 constellations, 5 landmarks, 5 retro',
      () {
        expect(ShapeMasks.all.length, equals(20));
        expect(
          ShapeMasks.byCategory(ShapeMasks.categoryConstellation).length,
          equals(10),
        );
        expect(
          ShapeMasks.byCategory(ShapeMasks.categoryLandmark).length,
          equals(5),
        );
        expect(
          ShapeMasks.byCategory(ShapeMasks.categoryRetro).length,
          equals(5),
        );
      },
    );

    test('every mask has valid geometry, starNodes, funFact, and no isolated cells', () {
      final Set<String> seenIds = <String>{};

      for (final ShapeMask mask in ShapeMasks.all) {
        expect(
          seenIds.add(mask.maskId),
          isTrue,
          reason: 'Duplicate ${mask.maskId}',
        );
        expect(mask.title.trim(), isNotEmpty);
        expect(mask.funFact.trim(), isNotEmpty);
        expect(mask.funFact.endsWith('.'), isTrue);
        expect(mask.width, greaterThan(0));
        expect(mask.height, greaterThan(0));
        expect(mask.activeCells.length, greaterThanOrEqualTo(15));
        expect(mask.starNodes.length, greaterThanOrEqualTo(4));
        expect(ShapeMasks.byId(mask.maskId), same(mask));

        for (final GridPoint cell in mask.activeCells) {
          expect(cell.x, inInclusiveRange(0, mask.width - 1));
          expect(cell.y, inInclusiveRange(0, mask.height - 1));

          final bool hasLinePeer = mask.activeCells.any(
            (GridPoint other) =>
                other != cell && (other.x == cell.x || other.y == cell.y),
          );
          expect(
            hasLinePeer,
            isTrue,
            reason: 'Isolated cell $cell in ${mask.maskId}',
          );
        }

        for (final GridPoint star in mask.starNodes) {
          expect(
            mask.activeCells.contains(star),
            isTrue,
            reason: 'Star node $star outside activeCells in ${mask.maskId}',
          );
        }
      }
    });
  });

  group('KahnSolver', () {
    const KahnSolver solver = KahnSolver();

    final ShapeMask testMask = parseAsciiShapeMask(
      maskId: 'test_mask',
      title: 'Test Mask',
      category: 'test',
      funFact: 'Test mask for solver unit tests.',
      rows: const <String>['1##', '###', '##2'],
    );

    test(
      'canArrowEscape checks all four directions and ignores cleared blockers',
      () {
        final LevelData level = LevelData(
          levelNumber: 1,
          seed: 1,
          mask: testMask,
          arrows: const <ArrowTile>[
            ArrowTile(
              id: 'top',
              position: GridPoint(1, 0),
              direction: ArrowDirection.up,
            ),
            ArrowTile(
              id: 'mid',
              position: GridPoint(1, 1),
              direction: ArrowDirection.up,
            ),
            ArrowTile(
              id: 'right',
              position: GridPoint(2, 1),
              direction: ArrowDirection.right,
            ),
            ArrowTile(
              id: 'left',
              position: GridPoint(0, 1),
              direction: ArrowDirection.left,
            ),
            ArrowTile(
              id: 'bot',
              position: GridPoint(1, 2),
              direction: ArrowDirection.down,
            ),
            ArrowTile(
              id: 'cleared',
              position: GridPoint(2, 0),
              direction: ArrowDirection.up,
              isCleared: true,
            ),
          ],
        );

        expect(solver.canArrowEscape(level, 'top'), isTrue);
        expect(solver.canArrowEscape(level, 'mid'), isFalse); // blocked by top
        expect(solver.canArrowEscape(level, 'right'), isTrue);
        expect(solver.canArrowEscape(level, 'left'), isTrue);
        expect(solver.canArrowEscape(level, 'bot'), isTrue);
        expect(solver.canArrowEscape(level, 'cleared'), isFalse);
        expect(solver.canArrowEscape(level, 'missing'), isFalse);

        // Once 'top' is cleared, 'mid' can escape upward.
        final LevelData afterClear = LevelData(
          levelNumber: 1,
          seed: 1,
          mask: testMask,
          arrows: level.arrows
              .map(
                (ArrowTile a) =>
                    a.id == 'top' ? a.copyWith(isCleared: true) : a,
              )
              .toList(),
        );
        expect(solver.canArrowEscape(afterClear, 'mid'), isTrue);
      },
    );

    test(
      'solve computes exact waves, initialFreeCount, and valid solution order',
      () {
        // Chain: a3 -> blocked by a2 -> blocked by a1 (wave 1: a1, wave 2: a2, wave 3: a3)
        final LevelData level = LevelData(
          levelNumber: 1,
          seed: 1,
          mask: testMask,
          arrows: const <ArrowTile>[
            ArrowTile(
              id: 'a1',
              position: GridPoint(2, 0),
              direction: ArrowDirection.right,
            ),
            ArrowTile(
              id: 'a2',
              position: GridPoint(1, 0),
              direction: ArrowDirection.right,
            ),
            ArrowTile(
              id: 'a3',
              position: GridPoint(0, 0),
              direction: ArrowDirection.right,
            ),
          ],
        );

        final LevelSolveMetrics metrics = solver.solve(level);
        expect(metrics.isSolvable, isTrue);
        expect(metrics.initialFreeCount, equals(1));
        expect(metrics.waveCount, equals(3));
        expect(metrics.sampleSolutionOrder, equals(<String>['a1', 'a2', 'a3']));
      },
    );

    test('solve detects head-to-head and 4-cycle deadlocks', () {
      final LevelData headToHead = LevelData(
        levelNumber: 1,
        seed: 1,
        mask: testMask,
        arrows: const <ArrowTile>[
          ArrowTile(
            id: 'a',
            position: GridPoint(0, 0),
            direction: ArrowDirection.right,
          ),
          ArrowTile(
            id: 'b',
            position: GridPoint(2, 0),
            direction: ArrowDirection.left,
          ),
        ],
      );
      expect(solver.solve(headToHead).isSolvable, isFalse);

      final LevelData pinwheel = LevelData(
        levelNumber: 1,
        seed: 1,
        mask: testMask,
        arrows: const <ArrowTile>[
          ArrowTile(
            id: 'tl',
            position: GridPoint(0, 0),
            direction: ArrowDirection.right,
          ),
          ArrowTile(
            id: 'tr',
            position: GridPoint(2, 0),
            direction: ArrowDirection.down,
          ),
          ArrowTile(
            id: 'br',
            position: GridPoint(2, 2),
            direction: ArrowDirection.left,
          ),
          ArrowTile(
            id: 'bl',
            position: GridPoint(0, 2),
            direction: ArrowDirection.up,
          ),
        ],
      );
      final LevelSolveMetrics metrics = solver.solve(pinwheel);
      expect(metrics.isSolvable, isFalse);
      expect(metrics.initialFreeCount, equals(0));
      expect(solver.getBestHintArrowId(pinwheel), isNull);
    });

    test('getBestHintArrowId selects the free arrow unblocking the most newly free arrows', () {
      // 'key' at (1, 1) points up (free). Removing 'key' unblocks 2 arrows:
      // - 'b1' at (0, 1) pointing right
      // - 'b2' at (1, 2) pointing up
      // 'solo' at (2, 0) points right (free) and unblocks 0 arrows.
      final LevelData level = LevelData(
        levelNumber: 1,
        seed: 1,
        mask: testMask,
        arrows: const <ArrowTile>[
          ArrowTile(
            id: 'solo',
            position: GridPoint(2, 0),
            direction: ArrowDirection.right,
          ),
          ArrowTile(
            id: 'key',
            position: GridPoint(1, 1),
            direction: ArrowDirection.up,
          ),
          ArrowTile(
            id: 'b1',
            position: GridPoint(0, 1),
            direction: ArrowDirection.right,
          ),
          ArrowTile(
            id: 'b2',
            position: GridPoint(1, 2),
            direction: ArrowDirection.up,
          ),
        ],
      );

      expect(solver.getBestHintArrowId(level), equals('key'));
    });
  });

  group('LevelGenerator', () {
    const KahnSolver solver = KahnSolver();
    const LevelGenerator generator = LevelGenerator(solver: solver);

    test('500 consecutive generated levels (1..500) across all masks are 100% solvable', () {
      const int baseSeed = 20260401;
      final Set<String> seenMasks = <String>{};

      for (int levelNum = 1; levelNum <= 500; levelNum++) {
        final LevelData level = generator.generateLevel(
          levelNumber: levelNum,
          seed: baseSeed,
        );
        seenMasks.add(level.mask.maskId);

        expect(
          level.arrows.length,
          equals(level.mask.activeCells.length),
          reason: 'Level $levelNum arrow count should match activeCells',
        );

        final LevelSolveMetrics metrics = solver.solve(level);
        expect(
          metrics.isSolvable,
          isTrue,
          reason: 'Level $levelNum (${level.mask.maskId}) must be solvable',
        );
        expect(metrics.sampleSolutionOrder.length, equals(level.arrows.length));

        // Easy scaling check for levels 1..5
        if (levelNum <= 5) {
          expect(
            metrics.initialFreeCount,
            greaterThanOrEqualTo(5),
            reason: 'Easy level $levelNum must have 5+ openers',
          );
        }

        // Boss scaling check for every 10th level
        if (levelNum % 10 == 0) {
          expect(
            metrics.initialFreeCount,
            inInclusiveRange(1, 2),
            reason:
                'Boss level $levelNum (${level.mask.maskId}) must have 1-2 openers',
          );
          expect(
            metrics.waveCount,
            greaterThanOrEqualTo(5),
            reason:
                'Boss level $levelNum (${level.mask.maskId}) must have deep waves',
          );
        }
      }

      expect(seenMasks.length, equals(ShapeMasks.all.length));
    });

    test(
      'is deterministic for identical (levelNumber, seed) and varies with seed',
      () {
        final LevelData a = generator.generateLevel(
          levelNumber: 10,
          seed: 4242,
        );
        final LevelData b = generator.generateLevel(
          levelNumber: 10,
          seed: 4242,
        );
        final LevelData c = generator.generateLevel(
          levelNumber: 10,
          seed: 9999,
        );

        expect(a.mask.maskId, equals(b.mask.maskId));
        expect(a.arrows.length, equals(b.arrows.length));
        for (int i = 0; i < a.arrows.length; i++) {
          expect(a.arrows[i].id, equals(b.arrows[i].id));
          expect(a.arrows[i].position, equals(b.arrows[i].position));
          expect(a.arrows[i].direction, equals(b.arrows[i].direction));
        }

        bool differs = false;
        for (int i = 0; i < a.arrows.length; i++) {
          if (a.arrows[i].direction != c.arrows[i].direction) {
            differs = true;
            break;
          }
        }
        expect(differs, isTrue);
      },
    );

    test(
      'forcedMask works cleanly for all 20 masks on both Easy and Boss tiers',
      () {
        for (final ShapeMask mask in ShapeMasks.all) {
          final LevelData easy = generator.generateLevel(
            levelNumber: 1,
            seed: 777,
            forcedMask: mask,
          );
          final LevelSolveMetrics easyMetrics = solver.solve(easy);
          expect(easy.mask.maskId, equals(mask.maskId));
          expect(easyMetrics.isSolvable, isTrue);
          expect(
            easyMetrics.initialFreeCount,
            greaterThanOrEqualTo(5),
            reason: 'Easy forced mask ${mask.maskId} should have 5+ openers',
          );

          final LevelData boss = generator.generateLevel(
            levelNumber: 10,
            seed: 777,
            forcedMask: mask,
          );
          final LevelSolveMetrics bossMetrics = solver.solve(boss);
          expect(boss.mask.maskId, equals(mask.maskId));
          expect(bossMetrics.isSolvable, isTrue);
          expect(
            bossMetrics.initialFreeCount,
            inInclusiveRange(1, 2),
            reason: 'Boss forced mask ${mask.maskId} should have 1-2 openers',
          );
          expect(
            bossMetrics.waveCount,
            greaterThanOrEqualTo(5),
            reason:
                'Boss forced mask ${mask.maskId} should have deep wave count',
          );
        }
      },
    );
  });

  group('GameSessionController', () {
    final ShapeMask miniMask = parseAsciiShapeMask(
      maskId: 'mini_mask',
      title: 'Mini',
      category: 'test',
      funFact: 'Compact mask for controller tests.',
      rows: const <String>['1##', '###', '##2'],
    );

    LevelData buildSampleLevel() {
      // Layout:
      // (0,0) b1 -> right (blocked by free1)
      // (1,0) free1 -> right (free)
      // (0,1) b2 -> right (blocked by free2)
      // (1,1) free2 -> right (free)
      return LevelData(
        levelNumber: 1,
        seed: 101,
        mask: miniMask,
        maxHearts: 3,
        arrows: const <ArrowTile>[
          ArrowTile(
            id: 'b1',
            position: GridPoint(0, 0),
            direction: ArrowDirection.right,
          ),
          ArrowTile(
            id: 'free1',
            position: GridPoint(1, 0),
            direction: ArrowDirection.right,
          ),
          ArrowTile(
            id: 'b2',
            position: GridPoint(0, 1),
            direction: ArrowDirection.right,
          ),
          ArrowTile(
            id: 'free2',
            position: GridPoint(1, 1),
            direction: ArrowDirection.right,
          ),
        ],
      );
    }

    test('Same-Arrow Mercy Rule prevents double heart loss on consecutive identical blocked taps', () {
      final GameSessionController controller = GameSessionController(
        initialLevel: buildSampleLevel(),
      );

      expect(controller.hearts, equals(3));
      expect(controller.lastBlockedArrowId, isNull);

      // 1st tap on blocked arrow b1 -> deducts 1 heart
      final TapResult r1 = controller.tapArrow('b1');
      expect(r1.outcome, equals(TapOutcome.blockedFirstTime));
      expect(r1.remainingHearts, equals(2));
      expect(r1.levelFailed, isFalse);
      expect(controller.lastBlockedArrowId, equals('b1'));

      // 2nd consecutive tap on b1 -> Mercy rule triggers, NO heart lost
      final TapResult r2 = controller.tapArrow('b1');
      expect(r2.outcome, equals(TapOutcome.blockedRepeatMercy));
      expect(r2.remainingHearts, equals(2));
      expect(r2.levelFailed, isFalse);

      // 3rd consecutive tap on b1 -> Mercy rule still holds
      final TapResult r3 = controller.tapArrow('b1');
      expect(r3.outcome, equals(TapOutcome.blockedRepeatMercy));
      expect(r3.remainingHearts, equals(2));

      // Tap a DIFFERENT blocked arrow b2 -> deducts 1 heart
      final TapResult r4 = controller.tapArrow('b2');
      expect(r4.outcome, equals(TapOutcome.blockedFirstTime));
      expect(r4.remainingHearts, equals(1));
      expect(controller.lastBlockedArrowId, equals('b2'));

      // Clearing a free arrow resets mercy tracking
      final TapResult rClear = controller.tapArrow('free1');
      expect(rClear.outcome, equals(TapOutcome.escaped));
      expect(controller.lastBlockedArrowId, isNull);

      // Now tapping b2 again deducts the last heart -> level failed
      final TapResult rFail = controller.tapArrow('b2');
      expect(rFail.outcome, equals(TapOutcome.blockedFirstTime));
      expect(rFail.remainingHearts, equals(0));
      expect(rFail.levelFailed, isTrue);
    });

    test(
      'heart depletion blocks further progress until restoreHearts is called',
      () {
        final GameSessionController controller = GameSessionController(
          initialLevel: buildSampleLevel(),
        );

        controller.tapArrow('b1'); // 3 -> 2
        controller.tapArrow('b2'); // 2 -> 1
        final TapResult fail = controller.tapArrow('b1'); // 1 -> 0
        expect(fail.remainingHearts, equals(0));
        expect(fail.levelFailed, isTrue);

        // Tapping after failure should not go negative or complete level
        final TapResult afterFail = controller.tapArrow('b2');
        expect(afterFail.remainingHearts, equals(0));
        expect(afterFail.levelFailed, isTrue);
        expect(controller.hearts, equals(0));

        // Restore hearts -> back to maxHearts (3), mercy cleared
        controller.restoreHearts();
        expect(controller.hearts, equals(3));
        expect(controller.lastBlockedArrowId, isNull);

        // Now able to play and finish level
        expect(
          controller.tapArrow('free1').outcome,
          equals(TapOutcome.escaped),
        );
        expect(controller.tapArrow('b1').outcome, equals(TapOutcome.escaped));
        expect(
          controller.tapArrow('free2').outcome,
          equals(TapOutcome.escaped),
        );
        final TapResult win = controller.tapArrow('b2');
        expect(win.outcome, equals(TapOutcome.escaped));
        expect(win.levelCompleted, isTrue);
        expect(win.remainingHearts, equals(3));
      },
    );

    test(
      'undo stack supports 3 default charges and restores cleared arrows',
      () {
        final GameSessionController controller = GameSessionController(
          initialLevel: buildSampleLevel(),
        );

        expect(controller.undoCharges, equals(3));
        expect(controller.undoLastMove(), isFalse); // Nothing to undo yet

        expect(
          controller.tapArrow('free1').outcome,
          equals(TapOutcome.escaped),
        );
        expect(controller.tapArrow('b1').outcome, equals(TapOutcome.escaped));
        expect(
          controller.tapArrow('free2').outcome,
          equals(TapOutcome.escaped),
        );

        // Undo 1: restores free2
        expect(controller.undoLastMove(), isTrue);
        expect(controller.undoCharges, equals(2));
        expect(
          controller.currentLevel.arrows
              .firstWhere((ArrowTile a) => a.id == 'free2')
              .isCleared,
          isFalse,
        );

        // Undo 2: restores b1
        expect(controller.undoLastMove(), isTrue);
        expect(controller.undoCharges, equals(1));
        expect(
          controller.currentLevel.arrows
              .firstWhere((ArrowTile a) => a.id == 'b1')
              .isCleared,
          isFalse,
        );

        // Undo 3: restores free1 (now 0 charges left)
        expect(controller.undoLastMove(), isTrue);
        expect(controller.undoCharges, equals(0));
        expect(
          controller.currentLevel.arrows
              .firstWhere((ArrowTile a) => a.id == 'free1')
              .isCleared,
          isFalse,
        );

        // Escape free1 again, then undo fails because charges == 0
        expect(
          controller.tapArrow('free1').outcome,
          equals(TapOutcome.escaped),
        );
        expect(controller.undoLastMove(), isFalse);
        expect(controller.undoCharges, equals(0));
      },
    );

    test('starBreakArrow removes a blocked arrow without heart loss', () {
      final GameSessionController controller = GameSessionController(
        initialLevel: buildSampleLevel(),
      );

      // b1 is blocked by free1, but starBreak removes b1 directly.
      expect(controller.starBreakArrow('b1'), isTrue);
      expect(controller.hearts, equals(3));
      expect(
        controller.currentLevel.arrows
            .firstWhere((ArrowTile a) => a.id == 'b1')
            .isCleared,
        isTrue,
      );

      // Cannot star-break already cleared or nonexistent arrow.
      expect(controller.starBreakArrow('b1'), isFalse);
      expect(controller.starBreakArrow('unknown'), isFalse);
    });

    test('outOfBounds and alreadyCleared do not deduct hearts', () {
      final GameSessionController controller = GameSessionController(
        initialLevel: buildSampleLevel(),
      );

      final TapResult oob = controller.tapArrow('nonexistent');
      expect(oob.outcome, equals(TapOutcome.outOfBounds));
      expect(oob.remainingHearts, equals(3));

      expect(controller.tapArrow('free1').outcome, equals(TapOutcome.escaped));
      final TapResult again = controller.tapArrow('free1');
      expect(again.outcome, equals(TapOutcome.alreadyCleared));
      expect(again.remainingHearts, equals(3));
    });

    test(
      'requestBestHint solves generated levels end-to-end with zero heart loss',
      () {
        const LevelGenerator generator = LevelGenerator();
        final GameSessionController controller = GameSessionController();

        for (final int levelNum in <int>[1, 5, 10, 20, 42]) {
          final LevelData level = generator.generateLevel(
            levelNumber: levelNum,
            seed: 9001,
          );
          controller.loadLevel(level);

          int steps = 0;
          TapResult? lastResult;
          while (steps < level.arrows.length) {
            final String? hintId = controller.requestBestHint();
            expect(hintId, isNotNull);
            lastResult = controller.tapArrow(hintId!);
            expect(lastResult.outcome, equals(TapOutcome.escaped));
            steps++;
          }

          expect(lastResult?.levelCompleted, isTrue);
          expect(controller.hearts, equals(3));
          expect(controller.requestBestHint(), isNull);
        }
      },
    );
  });
}
