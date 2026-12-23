import '../contracts/game_contracts.dart';
import 'kahn_solver.dart';
import 'rng.dart';
import 'shape_masks.dart';

/// Pure Dart deadlock-free procedural level generator implementing
/// [ILevelGenerator].
///
/// Uses constructive acyclic peel placement verified by [KahnSolver], with
/// deterministic sub-seed retries (up to 50 strict attempts before gentle
/// relaxation) to satisfy difficulty constraints across all masks.
class LevelGenerator implements ILevelGenerator {
  static const int maxStrictAttempts = 50;
  static const int maxRelaxedAttempts = 20;

  final ILevelSolver solver;

  const LevelGenerator({this.solver = const KahnSolver()});

  @override
  LevelData generateLevel({
    required int levelNumber,
    required int seed,
    ShapeMask? forcedMask,
  }) {
    final ShapeMask mask = forcedMask ?? ShapeMasks.forLevel(levelNumber);
    final List<GridPoint> sortedCells = mask.activeCells.toList()
      ..sort(_comparePoints);

    if (sortedCells.isEmpty) {
      return LevelData(
        levelNumber: levelNumber,
        seed: seed,
        mask: mask,
        arrows: const <ArrowTile>[],
      );
    }

    final _DifficultyProfile strictProfile = _profileFor(
      levelNumber: levelNumber,
      cellCount: sortedCells.length,
      relaxed: false,
    );
    final _PrecomputedMask precomputed = _PrecomputedMask.fromCells(
      sortedCells,
    );

    LevelData? bestFallback;
    int bestPenalty = 1 << 30;

    for (int subSeed = 0; subSeed < maxStrictAttempts; subSeed++) {
      final Mulberry32 rng = Mulberry32.fromLevel(
        levelNumber: levelNumber,
        seed: seed,
        subSeed: subSeed,
      );
      final LevelData candidate = _buildAcyclicBoard(
        levelNumber: levelNumber,
        seed: seed,
        mask: mask,
        precomputed: precomputed,
        profile: strictProfile,
        rng: rng,
      );
      final LevelSolveMetrics metrics = solver.solve(candidate);
      if (!metrics.isSolvable) {
        continue;
      }

      if (strictProfile.matches(metrics)) {
        return candidate;
      }

      final int penalty = strictProfile.penalty(metrics);
      if (penalty < bestPenalty) {
        bestPenalty = penalty;
        bestFallback = candidate;
      }
    }

    // Relax constraints slightly if strict constraints weren't met in 50 tries.
    final _DifficultyProfile relaxedProfile = _profileFor(
      levelNumber: levelNumber,
      cellCount: sortedCells.length,
      relaxed: true,
    );

    for (
      int subSeed = maxStrictAttempts;
      subSeed < maxStrictAttempts + maxRelaxedAttempts;
      subSeed++
    ) {
      final Mulberry32 rng = Mulberry32.fromLevel(
        levelNumber: levelNumber,
        seed: seed,
        subSeed: subSeed,
      );
      final LevelData candidate = _buildAcyclicBoard(
        levelNumber: levelNumber,
        seed: seed,
        mask: mask,
        precomputed: precomputed,
        profile: relaxedProfile,
        rng: rng,
      );
      final LevelSolveMetrics metrics = solver.solve(candidate);
      if (!metrics.isSolvable) {
        continue;
      }

      if (relaxedProfile.matches(metrics)) {
        return candidate;
      }

      final int penalty = relaxedProfile.penalty(metrics);
      if (penalty < bestPenalty) {
        bestPenalty = penalty;
        bestFallback = candidate;
      }
    }

    if (bestFallback != null) {
      return bestFallback;
    }

    // Mathematical guarantee: constructive peel always yields a solvable board.
    return _buildAcyclicBoard(
      levelNumber: levelNumber,
      seed: seed,
      mask: mask,
      precomputed: precomputed,
      profile: relaxedProfile,
      rng: Mulberry32.fromLevel(levelNumber: levelNumber, seed: seed),
    );
  }

  /// Constructs an acyclic board in topological peel order:
  /// At each step `k`, we choose a remaining cell `p` and direction `d` whose
  /// escape ray contains zero other remaining cells. Therefore `p` can only be
  /// blocked by cells already cleared in steps `1..k-1`, guaranteeing zero
  /// dependency cycles and allowing exact real-time wave tracking.
  LevelData _buildAcyclicBoard({
    required int levelNumber,
    required int seed,
    required ShapeMask mask,
    required _PrecomputedMask precomputed,
    required _DifficultyProfile profile,
    required Mulberry32 rng,
  }) {
    final int n = precomputed.cells.length;
    final List<bool> isRemaining = List<bool>.filled(n, true);
    final List<int> assignedWave = List<int>.filled(n, 0);
    final List<ArrowDirection?> assignedDir = List<ArrowDirection?>.filled(
      n,
      null,
    );

    int remainingCount = n;
    int openerCount = 0;

    final int desiredOpeners = profile.minOpeners == profile.maxOpeners
        ? profile.minOpeners
        : profile.minOpeners +
              rng.nextInt(profile.maxOpeners - profile.minOpeners + 1);

    // For boss levels, occasionally allow 2 openers instead of always 1 so
    // boss puzzles stay varied within the 1-2 opener target.
    final int targetOpeners = desiredOpeners.clamp(1, n);

    while (remainingCount > 0) {
      final List<_CandidateMove> openerMoves = <_CandidateMove>[];
      final List<_CandidateMove> blockedMoves = <_CandidateMove>[];

      for (int cellIdx = 0; cellIdx < n; cellIdx++) {
        if (!isRemaining[cellIdx]) {
          continue;
        }
        for (int dirIdx = 0; dirIdx < ArrowDirection.values.length; dirIdx++) {
          final List<int> rayPeers = precomputed.rayPeers[cellIdx][dirIdx];
          bool blockedByRemaining = false;
          int maxClearedWave = 0;
          int clearedBlockers = 0;

          for (final int peerIdx in rayPeers) {
            if (isRemaining[peerIdx]) {
              blockedByRemaining = true;
              break;
            }
            clearedBlockers++;
            final int w = assignedWave[peerIdx];
            if (w > maxClearedWave) {
              maxClearedWave = w;
            }
          }

          if (blockedByRemaining) {
            continue;
          }

          final int wave = clearedBlockers == 0 ? 1 : maxClearedWave + 1;
          final _CandidateMove move = _CandidateMove(
            cellIdx: cellIdx,
            direction: ArrowDirection.values[dirIdx],
            wave: wave,
            clearedBlockers: clearedBlockers,
            oppositeLineRemaining: _countRemainingOnOppositeLine(
              precomputed: precomputed,
              cellIdx: cellIdx,
              dirIdx: dirIdx,
              isRemaining: isRemaining,
            ),
          );

          if (wave == 1) {
            openerMoves.add(move);
          } else {
            blockedMoves.add(move);
          }
        }
      }

      final _CandidateMove chosen = _selectCandidate(
        openerMoves: openerMoves,
        blockedMoves: blockedMoves,
        openerCount: openerCount,
        targetOpeners: targetOpeners,
        profile: profile,
        rng: rng,
      );

      isRemaining[chosen.cellIdx] = false;
      assignedDir[chosen.cellIdx] = chosen.direction;
      assignedWave[chosen.cellIdx] = chosen.wave;
      remainingCount--;
      if (chosen.wave == 1) {
        openerCount++;
      }
    }

    final List<ArrowTile> arrows = List<ArrowTile>.generate(n, (int i) {
      final GridPoint point = precomputed.cells[i];
      return ArrowTile(
        id: 'a_${point.x}_${point.y}',
        position: point,
        direction: assignedDir[i]!,
      );
    }, growable: false);

    return LevelData(
      levelNumber: levelNumber,
      seed: seed,
      mask: mask,
      arrows: List<ArrowTile>.unmodifiable(arrows),
    );
  }

  _CandidateMove _selectCandidate({
    required List<_CandidateMove> openerMoves,
    required List<_CandidateMove> blockedMoves,
    required int openerCount,
    required int targetOpeners,
    required _DifficultyProfile profile,
    required Mulberry32 rng,
  }) {
    final bool needMoreOpeners = openerCount < targetOpeners;

    if (blockedMoves.isEmpty) {
      return _pickOpener(openerMoves, profile, rng);
    }

    if (openerMoves.isEmpty) {
      return _pickBlocked(blockedMoves, profile, rng);
    }

    if (profile.isEasy && needMoreOpeners) {
      // Easy levels establish generous openers early.
      return _pickOpener(openerMoves, profile, rng);
    }

    if (needMoreOpeners) {
      // For boss/standard levels, seed additional openers early so they can
      // anchor independent dependency chains.
      final double openerChance = profile.isBoss ? 0.35 : 0.65;
      if (openerCount == 0 || rng.nextBool(openerChance)) {
        return _pickOpener(openerMoves, profile, rng);
      }
    }

    // Once opener target is met, strictly prefer blocked moves so we don't
    // exceed maxOpeners unnecessarily.
    return _pickBlocked(blockedMoves, profile, rng);
  }

  _CandidateMove _pickOpener(
    List<_CandidateMove> openerMoves,
    _DifficultyProfile profile,
    Mulberry32 rng,
  ) {
    if (profile.isBoss) {
      // Prefer openers with rich remaining cells behind/adjacent to them so
      // removing the opener unlocks deep chains without needing more openers.
      openerMoves.sort((_CandidateMove a, _CandidateMove b) {
        final int cmp = b.oppositeLineRemaining.compareTo(
          a.oppositeLineRemaining,
        );
        if (cmp != 0) return cmp;
        final int cellCmp = a.cellIdx.compareTo(b.cellIdx);
        if (cellCmp != 0) return cellCmp;
        return a.direction.index.compareTo(b.direction.index);
      });
      final int topK = openerMoves.length < 4 ? openerMoves.length : 4;
      return openerMoves[rng.nextInt(topK)];
    }

    return rng.pick(openerMoves);
  }

  _CandidateMove _pickBlocked(
    List<_CandidateMove> blockedMoves,
    _DifficultyProfile profile,
    Mulberry32 rng,
  ) {
    if (profile.isBoss) {
      // Bias strongly toward deeper waves for satisfying boss chain reactions.
      blockedMoves.sort((_CandidateMove a, _CandidateMove b) {
        final int waveCmp = b.wave.compareTo(a.wave);
        if (waveCmp != 0) return waveCmp;
        final int peerCmp = b.oppositeLineRemaining.compareTo(
          a.oppositeLineRemaining,
        );
        if (peerCmp != 0) return peerCmp;
        final int cellCmp = a.cellIdx.compareTo(b.cellIdx);
        if (cellCmp != 0) return cellCmp;
        return a.direction.index.compareTo(b.direction.index);
      });
      final int poolSize = blockedMoves.length < 5 ? blockedMoves.length : 5;
      return blockedMoves[rng.nextInt(poolSize)];
    }

    if (profile.isEasy) {
      // Keep easy levels approachable with shallower wave chains.
      blockedMoves.sort((_CandidateMove a, _CandidateMove b) {
        final int waveCmp = a.wave.compareTo(b.wave);
        if (waveCmp != 0) return waveCmp;
        final int cellCmp = a.cellIdx.compareTo(b.cellIdx);
        if (cellCmp != 0) return cellCmp;
        return a.direction.index.compareTo(b.direction.index);
      });
      final int poolSize = blockedMoves.length < 6 ? blockedMoves.length : 6;
      return blockedMoves[rng.nextInt(poolSize)];
    }

    // Standard levels: mix wave depths with mild preference for medium-high
    // wave progression as levels climb.
    if (rng.nextBool(profile.deepBias)) {
      blockedMoves.sort((_CandidateMove a, _CandidateMove b) {
        final int waveCmp = b.wave.compareTo(a.wave);
        if (waveCmp != 0) return waveCmp;
        final int cellCmp = a.cellIdx.compareTo(b.cellIdx);
        if (cellCmp != 0) return cellCmp;
        return a.direction.index.compareTo(b.direction.index);
      });
      final int poolSize = blockedMoves.length < 6 ? blockedMoves.length : 6;
      return blockedMoves[rng.nextInt(poolSize)];
    }

    return rng.pick(blockedMoves);
  }

  static int _countRemainingOnOppositeLine({
    required _PrecomputedMask precomputed,
    required int cellIdx,
    required int dirIdx,
    required List<bool> isRemaining,
  }) {
    final int oppositeDirIdx = switch (ArrowDirection.values[dirIdx]) {
      ArrowDirection.up => ArrowDirection.down.index,
      ArrowDirection.down => ArrowDirection.up.index,
      ArrowDirection.left => ArrowDirection.right.index,
      ArrowDirection.right => ArrowDirection.left.index,
    };

    int count = 0;
    for (final int peerIdx in precomputed.rayPeers[cellIdx][oppositeDirIdx]) {
      if (isRemaining[peerIdx]) {
        count++;
      }
    }
    return count;
  }

  static _DifficultyProfile _profileFor({
    required int levelNumber,
    required int cellCount,
    required bool relaxed,
  }) {
    final bool isBoss = levelNumber > 0 && levelNumber % 10 == 0;
    final bool isEasy = levelNumber >= 1 && levelNumber <= 5;

    if (isEasy) {
      final int minOpeners = (relaxed ? 4 : 5).clamp(1, cellCount);
      final int maxOpeners = (minOpeners + (relaxed ? 8 : 5)).clamp(
        minOpeners,
        cellCount,
      );
      final int minWaves = (cellCount >= 6 ? 2 : 1).clamp(1, cellCount);
      final int maxWaves = (relaxed ? cellCount : 8).clamp(minWaves, cellCount);
      return _DifficultyProfile(
        isEasy: true,
        isBoss: false,
        minOpeners: minOpeners,
        maxOpeners: maxOpeners,
        minWaves: minWaves,
        maxWaves: maxWaves,
        deepBias: 0.15,
      );
    }

    if (isBoss) {
      final int minOpeners = 1;
      final int maxOpeners = (relaxed ? 3 : 2).clamp(1, cellCount);
      final int baseMinWaves = cellCount >= 22 ? 6 : (cellCount >= 12 ? 4 : 2);
      final int minWaves = (relaxed ? baseMinWaves - 2 : baseMinWaves).clamp(
        1,
        cellCount,
      );
      return _DifficultyProfile(
        isEasy: false,
        isBoss: true,
        minOpeners: minOpeners,
        maxOpeners: maxOpeners,
        minWaves: minWaves,
        maxWaves: cellCount,
        deepBias: 0.9,
      );
    }

    // Standard levels (6+, non-boss) scale smoothly with levelNumber.
    final int tier = levelNumber <= 15
        ? 0
        : (levelNumber <= 35 ? 1 : (levelNumber <= 75 ? 2 : 3));
    final int baseMinOpeners = tier == 0 ? 3 : 2;
    final int baseMaxOpeners = switch (tier) {
      0 => 6,
      1 => 5,
      2 => 4,
      _ => 4,
    };
    final int baseMinWaves = switch (tier) {
      0 => 3,
      1 => 4,
      2 => 5,
      _ => 5,
    };

    final int minOpeners = (relaxed ? baseMinOpeners - 1 : baseMinOpeners)
        .clamp(1, cellCount);
    final int maxOpeners = (relaxed ? baseMaxOpeners + 2 : baseMaxOpeners)
        .clamp(minOpeners, cellCount);
    final int minWaves = (relaxed ? baseMinWaves - 2 : baseMinWaves).clamp(
      1,
      cellCount,
    );

    return _DifficultyProfile(
      isEasy: false,
      isBoss: false,
      minOpeners: minOpeners,
      maxOpeners: maxOpeners,
      minWaves: minWaves,
      maxWaves: cellCount,
      deepBias: 0.35 + tier * 0.15,
    );
  }

  static int _comparePoints(GridPoint a, GridPoint b) {
    final int yCmp = a.y.compareTo(b.y);
    return yCmp != 0 ? yCmp : a.x.compareTo(b.x);
  }
}

class _DifficultyProfile {
  final bool isEasy;
  final bool isBoss;
  final int minOpeners;
  final int maxOpeners;
  final int minWaves;
  final int maxWaves;
  final double deepBias;

  const _DifficultyProfile({
    required this.isEasy,
    required this.isBoss,
    required this.minOpeners,
    required this.maxOpeners,
    required this.minWaves,
    required this.maxWaves,
    required this.deepBias,
  });

  bool matches(LevelSolveMetrics metrics) {
    return metrics.initialFreeCount >= minOpeners &&
        metrics.initialFreeCount <= maxOpeners &&
        metrics.waveCount >= minWaves &&
        metrics.waveCount <= maxWaves;
  }

  int penalty(LevelSolveMetrics metrics) {
    int p = 0;
    if (metrics.initialFreeCount < minOpeners) {
      p += (minOpeners - metrics.initialFreeCount) * 10;
    } else if (metrics.initialFreeCount > maxOpeners) {
      p += (metrics.initialFreeCount - maxOpeners) * 10;
    }
    if (metrics.waveCount < minWaves) {
      p += (minWaves - metrics.waveCount) * 4;
    } else if (metrics.waveCount > maxWaves) {
      p += (metrics.waveCount - maxWaves) * 2;
    }
    return p;
  }
}

class _CandidateMove {
  final int cellIdx;
  final ArrowDirection direction;
  final int wave;
  final int clearedBlockers;
  final int oppositeLineRemaining;

  const _CandidateMove({
    required this.cellIdx,
    required this.direction,
    required this.wave,
    required this.clearedBlockers,
    required this.oppositeLineRemaining,
  });
}

class _PrecomputedMask {
  final List<GridPoint> cells;

  /// `rayPeers[cellIdx][dirIdx]` holds indices of all other cells lying on the
  /// ray from `cells[cellIdx]` in `ArrowDirection.values[dirIdx]`.
  final List<List<List<int>>> rayPeers;

  const _PrecomputedMask({required this.cells, required this.rayPeers});

  factory _PrecomputedMask.fromCells(List<GridPoint> cells) {
    final int n = cells.length;
    final List<List<List<int>>> rayPeers = List<List<List<int>>>.generate(
      n,
      (_) => List<List<int>>.generate(
        ArrowDirection.values.length,
        (_) => <int>[],
      ),
    );

    for (int i = 0; i < n; i++) {
      final GridPoint a = cells[i];
      for (int j = 0; j < n; j++) {
        if (i == j) continue;
        final GridPoint b = cells[j];
        if (b.x == a.x) {
          if (b.y < a.y) {
            rayPeers[i][ArrowDirection.up.index].add(j);
          } else if (b.y > a.y) {
            rayPeers[i][ArrowDirection.down.index].add(j);
          }
        } else if (b.y == a.y) {
          if (b.x < a.x) {
            rayPeers[i][ArrowDirection.left.index].add(j);
          } else if (b.x > a.x) {
            rayPeers[i][ArrowDirection.right.index].add(j);
          }
        }
      }
    }

    return _PrecomputedMask(cells: cells, rayPeers: rayPeers);
  }
}
