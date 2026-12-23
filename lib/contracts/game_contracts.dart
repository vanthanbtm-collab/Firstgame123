/// FROZEN SHARED CONTRACTS — Phase 0 Single Source of Truth.
/// Worker agents (Agent 1..4) MUST treat this file as READ-ONLY.
/// Zero Flutter / Flame imports so pure Dart unit tests run in milliseconds.

enum ArrowDirection { up, down, left, right }

enum RewardPlacement {
  smartHint,
  starBreak,
  restoreHearts,
  dailyArchive,
}

enum TapOutcome {
  escaped,
  blockedFirstTime,
  blockedRepeatMercy,
  alreadyCleared,
  outOfBounds,
}

class GridPoint {
  final int x;
  final int y;

  const GridPoint(this.x, this.y);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GridPoint && x == other.x && y == other.y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '($x, $y)';
}

class ArrowTile {
  final String id;
  final GridPoint position;
  final ArrowDirection direction;
  final bool isCleared;

  const ArrowTile({
    required this.id,
    required this.position,
    required this.direction,
    this.isCleared = false,
  });

  ArrowTile copyWith({bool? isCleared}) => ArrowTile(
        id: id,
        position: position,
        direction: direction,
        isCleared: isCleared ?? this.isCleared,
      );
}

class ShapeMask {
  final String maskId;
  final String title;
  final String category; // e.g., "constellation", "landmark", "retro"
  final String funFact;
  final int width;
  final int height;
  final Set<GridPoint> activeCells;
  final List<GridPoint> starNodes; // Coordinates connected on level complete

  const ShapeMask({
    required this.maskId,
    required this.title,
    required this.category,
    required this.funFact,
    required this.width,
    required this.height,
    required this.activeCells,
    this.starNodes = const [],
  });
}

class LevelData {
  final int levelNumber;
  final int seed;
  final ShapeMask mask;
  final List<ArrowTile> arrows;
  final int maxHearts;

  const LevelData({
    required this.levelNumber,
    required this.seed,
    required this.mask,
    required this.arrows,
    this.maxHearts = 3,
  });
}

class LevelSolveMetrics {
  final bool isSolvable;
  final int waveCount;
  final int initialFreeCount;
  final List<String> sampleSolutionOrder;

  const LevelSolveMetrics({
    required this.isSolvable,
    required this.waveCount,
    required this.initialFreeCount,
    required this.sampleSolutionOrder,
  });
}

class TapResult {
  final TapOutcome outcome;
  final String? arrowId;
  final int remainingHearts;
  final bool levelCompleted;
  final bool levelFailed;

  const TapResult({
    required this.outcome,
    required this.remainingHearts,
    required this.levelCompleted,
    required this.levelFailed,
    this.arrowId,
  });
}

/// Implemented by Agent 1 (lib/game_core/)
abstract interface class ILevelSolver {
  bool canArrowEscape(LevelData level, String arrowId);
  LevelSolveMetrics solve(LevelData level);
  String? getBestHintArrowId(LevelData level);
}

/// Implemented by Agent 1 (lib/game_core/)
abstract interface class ILevelGenerator {
  LevelData generateLevel({
    required int levelNumber,
    required int seed,
    ShapeMask? forcedMask,
  });
}

/// Implemented by Agent 1 (lib/game_core/)
abstract interface class IGameSessionController {
  LevelData get currentLevel;
  int get hearts;
  int get undoCharges;
  String? get lastBlockedArrowId;

  void loadLevel(LevelData level);
  TapResult tapArrow(String arrowId);
  bool undoLastMove();
  bool starBreakArrow(String arrowId);
  void restoreHearts();
  String? requestBestHint();
}

/// Implemented by Agent 4 (lib/services/)
abstract interface class IAdService {
  bool get isInitialized;
  Future<void> initialize();
  Future<bool> showRewardedAd(RewardPlacement placement);
  Future<void> maybeShowInterstitial({required int completedLevel});
}

/// Implemented by Agent 4 (lib/services/)
abstract interface class IPurchaseService {
  bool get isZenPassActive;
  Stream<bool> get zenPassStream;
  Future<void> initialize();
  Future<bool> purchaseZenPass();
  Future<bool> restorePurchases();
}

/// Implemented by Agent 4 (lib/services/)
abstract interface class IAnalyticsService {
  void logLevelStart(int levelNumber, String maskId);
  void logLevelComplete(int levelNumber, int heartsLeft, int durationSec);
  void logLevelFail(int levelNumber);
  void logRewardedAd(RewardPlacement placement, bool completed);
}

/// Implemented by Agent 4 (lib/services/)
abstract interface class IProgressRepository {
  Future<int> getHighestUnlockedLevel();
  Future<void> saveHighestUnlockedLevel(int level);
  Future<Set<String>> getUnlockedMaskIds();
  Future<void> unlockMaskId(String maskId);
  Future<int> getDailyStreak();
  Future<void> markDailyCompleted(String isoDate);
}
