import '../contracts/game_contracts.dart';

/// Pure Dart implementation of [ILevelSolver] using directional raycasts and
/// wave-by-wave Kahn's topological peeling.
class KahnSolver implements ILevelSolver {
  const KahnSolver();

  @override
  bool canArrowEscape(LevelData level, String arrowId) {
    ArrowTile? target;
    for (final ArrowTile arrow in level.arrows) {
      if (arrow.id == arrowId) {
        target = arrow;
        break;
      }
    }
    if (target == null || target.isCleared) {
      return false;
    }

    for (final ArrowTile other in level.arrows) {
      if (other.isCleared || other.id == target.id) {
        continue;
      }
      if (_isOnEscapeRay(target, other.position)) {
        return false;
      }
    }
    return true;
  }

  @override
  LevelSolveMetrics solve(LevelData level) {
    final _DependencyGraph graph = _buildDependencyGraph(level);
    final int count = graph.activeArrows.length;
    if (count == 0) {
      return const LevelSolveMetrics(
        isSolvable: true,
        waveCount: 0,
        initialFreeCount: 0,
        sampleSolutionOrder: <String>[],
      );
    }

    final List<int> inDegree = List<int>.of(graph.inDegree);
    List<int> currentWave = <int>[
      for (int i = 0; i < count; i++)
        if (inDegree[i] == 0) i,
    ];
    final int initialFreeCount = currentWave.length;
    int waveCount = 0;
    final List<String> solutionOrder = <String>[];

    while (currentWave.isNotEmpty) {
      waveCount++;
      final List<int> nextWave = <int>[];
      for (final int freedIdx in currentWave) {
        solutionOrder.add(graph.activeArrows[freedIdx].id);
        for (final int dependentIdx in graph.dependents[freedIdx]) {
          inDegree[dependentIdx]--;
          if (inDegree[dependentIdx] == 0) {
            nextWave.add(dependentIdx);
          }
        }
      }
      nextWave.sort();
      currentWave = nextWave;
    }

    return LevelSolveMetrics(
      isSolvable: solutionOrder.length == count,
      waveCount: waveCount,
      initialFreeCount: initialFreeCount,
      sampleSolutionOrder: List<String>.unmodifiable(solutionOrder),
    );
  }

  @override
  String? getBestHintArrowId(LevelData level) {
    final _DependencyGraph graph = _buildDependencyGraph(level);
    final int count = graph.activeArrows.length;
    if (count == 0) {
      return null;
    }

    int bestIdx = -1;
    int bestNewlyUnblocked = -1;
    int bestTotalDependents = -1;

    for (int i = 0; i < count; i++) {
      if (graph.inDegree[i] != 0) {
        continue;
      }

      int newlyUnblocked = 0;
      final List<int> deps = graph.dependents[i];
      for (final int dependentIdx in deps) {
        if (graph.inDegree[dependentIdx] == 1) {
          newlyUnblocked++;
        }
      }

      final bool isBetter =
          bestIdx == -1 ||
          newlyUnblocked > bestNewlyUnblocked ||
          (newlyUnblocked == bestNewlyUnblocked &&
              deps.length > bestTotalDependents);

      if (isBetter) {
        bestIdx = i;
        bestNewlyUnblocked = newlyUnblocked;
        bestTotalDependents = deps.length;
      }
    }

    if (bestIdx == -1) {
      return null;
    }
    return graph.activeArrows[bestIdx].id;
  }

  _DependencyGraph _buildDependencyGraph(LevelData level) {
    final List<ArrowTile> activeArrows = <ArrowTile>[
      for (final ArrowTile arrow in level.arrows)
        if (!arrow.isCleared) arrow,
    ];
    final int count = activeArrows.length;
    final List<int> inDegree = List<int>.filled(count, 0);
    final List<List<int>> dependents = List<List<int>>.generate(
      count,
      (_) => <int>[],
    );

    final Map<int, List<int>> byRow = <int, List<int>>{};
    final Map<int, List<int>> byCol = <int, List<int>>{};

    for (int i = 0; i < count; i++) {
      final GridPoint pos = activeArrows[i].position;
      byRow.putIfAbsent(pos.y, () => <int>[]).add(i);
      byCol.putIfAbsent(pos.x, () => <int>[]).add(i);
    }

    for (int i = 0; i < count; i++) {
      final ArrowTile arrow = activeArrows[i];
      final List<int> linePeers =
          (arrow.direction == ArrowDirection.up ||
              arrow.direction == ArrowDirection.down)
          ? byCol[arrow.position.x]!
          : byRow[arrow.position.y]!;

      for (final int blockerIdx in linePeers) {
        if (blockerIdx == i) {
          continue;
        }
        if (_isOnEscapeRay(arrow, activeArrows[blockerIdx].position)) {
          inDegree[i]++;
          dependents[blockerIdx].add(i);
        }
      }
    }

    return _DependencyGraph(
      activeArrows: activeArrows,
      inDegree: inDegree,
      dependents: dependents,
    );
  }

  static bool _isOnEscapeRay(ArrowTile arrow, GridPoint other) {
    final GridPoint pos = arrow.position;
    return switch (arrow.direction) {
      ArrowDirection.up => other.x == pos.x && other.y < pos.y,
      ArrowDirection.down => other.x == pos.x && other.y > pos.y,
      ArrowDirection.left => other.y == pos.y && other.x < pos.x,
      ArrowDirection.right => other.y == pos.y && other.x > pos.x,
    };
  }
}

class _DependencyGraph {
  final List<ArrowTile> activeArrows;
  final List<int> inDegree;
  final List<List<int>> dependents;

  const _DependencyGraph({
    required this.activeArrows,
    required this.inDegree,
    required this.dependents,
  });
}
