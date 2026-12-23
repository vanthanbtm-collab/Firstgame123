import '../contracts/game_contracts.dart';
import 'kahn_solver.dart';

/// Pure Dart implementation of [IGameSessionController].
///
/// Manages active puzzle state, hearts, the Same-Arrow Mercy Rule, Undo stack,
/// Star Break power-up, heart restoration, and Smart Hint delegation.
class GameSessionController implements IGameSessionController {
  static const int defaultInitialUndoCharges = 3;

  final ILevelSolver solver;
  final int _defaultUndoCharges;

  LevelData? _currentLevel;
  int _hearts = 0;
  int _undoCharges = 0;
  String? _lastBlockedArrowId;
  final List<String> _undoStack = <String>[];

  GameSessionController({
    this.solver = const KahnSolver(),
    int defaultUndoCharges = defaultInitialUndoCharges,
    LevelData? initialLevel,
  }) : _defaultUndoCharges = defaultUndoCharges {
    if (defaultUndoCharges < 0) {
      throw ArgumentError.value(
        defaultUndoCharges,
        'defaultUndoCharges',
        'Must be non-negative',
      );
    }
    if (initialLevel != null) {
      loadLevel(initialLevel);
    }
  }

  @override
  LevelData get currentLevel => _requireLevel();

  @override
  int get hearts => _hearts;

  @override
  int get undoCharges => _undoCharges;

  @override
  String? get lastBlockedArrowId => _lastBlockedArrowId;

  bool get isLevelCompleted {
    final LevelData level = _requireLevel();
    return level.arrows.every((ArrowTile a) => a.isCleared);
  }

  bool get isLevelFailed => _hearts <= 0;

  @override
  void loadLevel(LevelData level) {
    _currentLevel = LevelData(
      levelNumber: level.levelNumber,
      seed: level.seed,
      mask: level.mask,
      arrows: List<ArrowTile>.unmodifiable(level.arrows),
      maxHearts: level.maxHearts,
    );
    _hearts = level.maxHearts;
    _undoCharges = _defaultUndoCharges;
    _lastBlockedArrowId = null;
    _undoStack.clear();
  }

  @override
  TapResult tapArrow(String arrowId) {
    final LevelData level = _requireLevel();
    final int arrowIndex = _findArrowIndex(level, arrowId);

    if (arrowIndex == -1) {
      return TapResult(
        outcome: TapOutcome.outOfBounds,
        arrowId: arrowId,
        remainingHearts: _hearts,
        levelCompleted: isLevelCompleted,
        levelFailed: isLevelFailed,
      );
    }

    final ArrowTile arrow = level.arrows[arrowIndex];
    if (arrow.isCleared) {
      return TapResult(
        outcome: TapOutcome.alreadyCleared,
        arrowId: arrowId,
        remainingHearts: _hearts,
        levelCompleted: isLevelCompleted,
        levelFailed: isLevelFailed,
      );
    }

    if (isLevelFailed) {
      final bool canEscape = solver.canArrowEscape(level, arrowId);
      final TapOutcome outcome = canEscape
          ? TapOutcome.outOfBounds
          : (_lastBlockedArrowId == arrowId
                ? TapOutcome.blockedRepeatMercy
                : TapOutcome.blockedFirstTime);
      return TapResult(
        outcome: outcome,
        arrowId: arrowId,
        remainingHearts: 0,
        levelCompleted: false,
        levelFailed: true,
      );
    }

    if (solver.canArrowEscape(level, arrowId)) {
      _setArrowCleared(arrowIndex, isCleared: true);
      _undoStack.add(arrowId);
      _lastBlockedArrowId = null;

      return TapResult(
        outcome: TapOutcome.escaped,
        arrowId: arrowId,
        remainingHearts: _hearts,
        levelCompleted: isLevelCompleted,
        levelFailed: false,
      );
    }

    // Same-Arrow Mercy Rule: tapping the exact same blocked arrow consecutively
    // does not deduct a second heart.
    if (_lastBlockedArrowId == arrowId) {
      return TapResult(
        outcome: TapOutcome.blockedRepeatMercy,
        arrowId: arrowId,
        remainingHearts: _hearts,
        levelCompleted: false,
        levelFailed: isLevelFailed,
      );
    }

    _lastBlockedArrowId = arrowId;
    if (_hearts > 0) {
      _hearts--;
    }

    return TapResult(
      outcome: TapOutcome.blockedFirstTime,
      arrowId: arrowId,
      remainingHearts: _hearts,
      levelCompleted: false,
      levelFailed: isLevelFailed,
    );
  }

  @override
  bool undoLastMove() {
    final LevelData level = _requireLevel();
    if (isLevelFailed || _undoCharges <= 0 || _undoStack.isEmpty) {
      return false;
    }

    final String lastArrowId = _undoStack.removeLast();
    final int arrowIndex = _findArrowIndex(level, lastArrowId);
    if (arrowIndex == -1) {
      return false;
    }

    _setArrowCleared(arrowIndex, isCleared: false);
    _undoCharges--;
    _lastBlockedArrowId = null;
    return true;
  }

  @override
  bool starBreakArrow(String arrowId) {
    final LevelData level = _requireLevel();
    if (isLevelFailed) {
      return false;
    }

    final int arrowIndex = _findArrowIndex(level, arrowId);
    if (arrowIndex == -1 || level.arrows[arrowIndex].isCleared) {
      return false;
    }

    _setArrowCleared(arrowIndex, isCleared: true);
    _undoStack.add(arrowId);
    _lastBlockedArrowId = null;
    return true;
  }

  @override
  void restoreHearts() {
    final LevelData level = _requireLevel();
    _hearts = level.maxHearts;
    _lastBlockedArrowId = null;
  }

  @override
  String? requestBestHint() {
    final LevelData level = _requireLevel();
    return solver.getBestHintArrowId(level);
  }

  LevelData _requireLevel() {
    final LevelData? level = _currentLevel;
    if (level == null) {
      throw StateError('No level loaded. Call loadLevel() before playing.');
    }
    return level;
  }

  int _findArrowIndex(LevelData level, String arrowId) {
    for (int i = 0; i < level.arrows.length; i++) {
      if (level.arrows[i].id == arrowId) {
        return i;
      }
    }
    return -1;
  }

  void _setArrowCleared(int index, {required bool isCleared}) {
    final LevelData level = _requireLevel();
    final List<ArrowTile> updated = List<ArrowTile>.of(level.arrows);
    updated[index] = updated[index].copyWith(isCleared: isCleared);
    _currentLevel = LevelData(
      levelNumber: level.levelNumber,
      seed: level.seed,
      mask: level.mask,
      arrows: List<ArrowTile>.unmodifiable(updated),
      maxHearts: level.maxHearts,
    );
  }
}
