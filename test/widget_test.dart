import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/game_core/game_core.dart';
import 'package:star_arrow_escape/game_engine/starpath_game.dart';
import 'package:star_arrow_escape/main.dart';
import 'package:star_arrow_escape/ui/daily_constellation_screen.dart';
import 'package:star_arrow_escape/ui/hud_overlay.dart';
import 'package:star_arrow_escape/ui/level_complete_sheet.dart';
import 'package:star_arrow_escape/ui/out_of_hearts_dialog.dart';
import 'package:star_arrow_escape/ui/settings_sheet.dart';
import 'package:star_arrow_escape/ui/star_atlas_screen.dart';

class _InMemoryAdService implements IAdService {
  bool rewardResult = true;
  final List<RewardPlacement> rewardedPlacements = <RewardPlacement>[];
  final List<int> interstitialCompletedLevels = <int>[];

  @override
  bool get isInitialized => true;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> maybeShowInterstitial({required int completedLevel}) async {
    interstitialCompletedLevels.add(completedLevel);
  }

  @override
  Future<bool> showRewardedAd(RewardPlacement placement) async {
    rewardedPlacements.add(placement);
    return rewardResult;
  }
}

class _InMemoryPurchaseService implements IPurchaseService {
  bool _zenPassActive = false;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  @override
  bool get isZenPassActive => _zenPassActive;

  @override
  Stream<bool> get zenPassStream => _controller.stream;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> purchaseZenPass() async {
    _zenPassActive = true;
    _controller.add(true);
    return true;
  }

  @override
  Future<bool> restorePurchases() async => _zenPassActive;

  Future<void> dispose() => _controller.close();
}

class _InMemoryAnalyticsService implements IAnalyticsService {
  final List<(int, String)> starts = <(int, String)>[];
  final List<(int, int, int)> completes = <(int, int, int)>[];
  final List<int> fails = <int>[];
  final List<(RewardPlacement, bool)> ads = <(RewardPlacement, bool)>[];

  @override
  void logLevelStart(int levelNumber, String maskId) =>
      starts.add((levelNumber, maskId));

  @override
  void logLevelComplete(int levelNumber, int heartsLeft, int durationSec) =>
      completes.add((levelNumber, heartsLeft, durationSec));

  @override
  void logLevelFail(int levelNumber) => fails.add(levelNumber);

  @override
  void logRewardedAd(RewardPlacement placement, bool completed) =>
      ads.add((placement, completed));
}

class _InMemoryProgressRepository implements IProgressRepository {
  int highestLevel = 1;
  final Set<String> unlockedMasks = <String>{};
  final Set<String> dailyDates = <String>{};

  @override
  Future<int> getHighestUnlockedLevel() async => highestLevel;

  @override
  Future<void> saveHighestUnlockedLevel(int level) async {
    if (level > highestLevel) {
      highestLevel = level;
    }
  }

  @override
  Future<Set<String>> getUnlockedMaskIds() async =>
      Set<String>.from(unlockedMasks);

  @override
  Future<void> unlockMaskId(String maskId) async => unlockedMasks.add(maskId);

  @override
  Future<int> getDailyStreak() async => dailyDates.length;

  @override
  Future<void> markDailyCompleted(String isoDate) async =>
      dailyDates.add(isoDate);
}

class _DeterministicSmallGenerator implements ILevelGenerator {
  @override
  LevelData generateLevel({
    required int levelNumber,
    required int seed,
    ShapeMask? forcedMask,
  }) {
    final ShapeMask mask = forcedMask ?? ShapeMasks.forLevel(levelNumber);
    // Arrow a2 points right into a1, so tapping a2 is blocked while a1 can escape.
    return LevelData(
      levelNumber: levelNumber,
      seed: seed,
      mask: mask,
      maxHearts: 1,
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
      ],
    );
  }
}

void main() {
  testWidgets(
    'StarPathApp wires GameWidget, ZenHudOverlay, Smart Hint, Star Break, Star Atlas, Daily & Settings',
    (WidgetTester tester) async {
      const ILevelSolver solver = KahnSolver();
      const ILevelGenerator generator = LevelGenerator(solver: solver);
      final IGameSessionController controller = GameSessionController(
        solver: solver,
      );
      final _InMemoryAdService adService = _InMemoryAdService();
      final _InMemoryPurchaseService purchaseService =
          _InMemoryPurchaseService();
      final _InMemoryAnalyticsService analytics = _InMemoryAnalyticsService();
      final _InMemoryProgressRepository progress =
          _InMemoryProgressRepository();

      addTearDown(purchaseService.dispose);

      final StarPathDependencies deps = StarPathDependencies(
        solver: solver,
        generator: generator,
        sessionController: controller,
        progressRepository: progress,
        purchaseService: purchaseService,
        adService: adService,
        analyticsService: analytics,
        initialLevelNumber: 1,
      );

      await tester.pumpWidget(
        StarPathApp(dependencies: deps, levelCompleteSheetDelay: Duration.zero),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Verify HUD renders level 1 and Orion mask from Core.
      expect(find.text('LV 1'), findsOneWidget);
      expect(find.text(ShapeMasks.orion.title), findsOneWidget);
      expect(analytics.starts.length, 1);

      // Tap Smart Hint -> calls IAdService.showRewardedAd(smartHint).
      await tester.tap(find.byKey(ZenHudOverlay.smartHintButtonKey));
      await tester.pump();
      expect(adService.rewardedPlacements, contains(RewardPlacement.smartHint));

      // Tap Star Break -> calls IAdService.showRewardedAd(starBreak) and shows active banner.
      await tester.tap(find.byKey(ZenHudOverlay.starBreakButtonKey));
      await tester.pump();
      expect(adService.rewardedPlacements, contains(RewardPlacement.starBreak));
      expect(
        find.text('Star Break active — tap any arrow to clear'),
        findsOneWidget,
      );

      // Open Star Atlas and return.
      await tester.tap(find.byKey(ZenHudOverlay.starAtlasButtonKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(StarAtlasScreen), findsOneWidget);
      expect(find.text('0 / 20 Discovered'), findsOneWidget);
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(StarAtlasScreen), findsNothing);

      // Open Daily Constellation and return.
      await tester.tap(find.byKey(ZenHudOverlay.dailyButtonKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(DailyConstellationScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(DailyConstellationScreen), findsNothing);

      // Open Settings Sheet.
      await tester.tap(find.byKey(ZenHudOverlay.settingsButtonKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SettingsSheet), findsOneWidget);
    },
  );

  testWidgets(
    'Out of hearts restores via rewarded ad, and level complete unlocks Atlas, saves progress, and calls maybeShowInterstitial',
    (WidgetTester tester) async {
      const ILevelSolver solver = KahnSolver();
      final ILevelGenerator generator = _DeterministicSmallGenerator();
      final IGameSessionController controller = GameSessionController(
        solver: solver,
      );
      final _InMemoryAdService adService = _InMemoryAdService();
      final _InMemoryPurchaseService purchaseService =
          _InMemoryPurchaseService();
      final _InMemoryAnalyticsService analytics = _InMemoryAnalyticsService();
      final _InMemoryProgressRepository progress =
          _InMemoryProgressRepository();

      addTearDown(purchaseService.dispose);

      final StarPathDependencies deps = StarPathDependencies(
        solver: solver,
        generator: generator,
        sessionController: controller,
        progressRepository: progress,
        purchaseService: purchaseService,
        adService: adService,
        analyticsService: analytics,
        initialLevelNumber: 1,
      );

      await tester.pumpWidget(
        StarPathApp(dependencies: deps, levelCompleteSheetDelay: Duration.zero),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final GameWidget<StarPathGame> gameWidget = tester.widget(
        find.byType(GameWidget<StarPathGame>),
      );
      final StarPathGame game = gameWidget.game!;

      // 1. Tap blocked arrow 'a2' with maxHearts=1 -> OutOfHeartsDialog opens.
      game.handleArrowTap('a2');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(OutOfHeartsDialog), findsOneWidget);
      expect(analytics.fails, <int>[1]);

      // 2. Tap Watch Ad to Restore -> calls showRewardedAd(restoreHearts) & restores hearts.
      await tester.tap(find.byKey(OutOfHeartsDialog.restoreButtonKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        adService.rewardedPlacements,
        contains(RewardPlacement.restoreHearts),
      );
      expect(controller.hearts, 1);
      expect(find.byType(OutOfHeartsDialog), findsNothing);

      // 3. Clear both arrows ('a1', then 'a2') -> LevelCompleteSheet opens,
      //    progress saved, mask unlocked in Star Atlas.
      game.handleArrowTap('a1');
      game.handleArrowTap('a2');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(LevelCompleteSheet), findsOneWidget);
      expect(progress.highestLevel, 2);
      expect(progress.unlockedMasks, contains(ShapeMasks.orion.maskId));
      expect(analytics.completes.length, 1);

      // 4. Tap Next Constellation -> calls maybeShowInterstitial(completedLevel: 1)
      //    and loads Level 2.
      await tester.tap(find.byKey(LevelCompleteSheet.nextButtonKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(adService.interstitialCompletedLevels, <int>[1]);
      expect(find.text('LV 2'), findsOneWidget);
      expect(find.text(ShapeMasks.ursaMajor.title), findsOneWidget);
    },
  );
}
