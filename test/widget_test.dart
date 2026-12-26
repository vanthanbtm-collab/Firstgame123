import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/game_core/game_core.dart';
import 'package:star_arrow_escape/game_engine/starpath_game.dart';
import 'package:star_arrow_escape/main.dart';
import 'package:star_arrow_escape/services/player_profile_store.dart';
import 'package:star_arrow_escape/ui/daily_constellation_screen.dart';
import 'package:star_arrow_escape/ui/hud_overlay.dart';
import 'package:star_arrow_escape/ui/level_complete_sheet.dart';
import 'package:star_arrow_escape/ui/out_of_hearts_dialog.dart';
import 'package:star_arrow_escape/ui/pilot_name_dialog.dart';
import 'package:star_arrow_escape/ui/settings_sheet.dart';
import 'package:star_arrow_escape/ui/star_atlas_screen.dart';
import 'package:star_arrow_escape/ui/time_up_dialog.dart';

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

  test('calculateLevelTimeLimitSeconds starts generous on Level 1 and tightens on higher levels', () {
    const LevelGenerator generator = LevelGenerator();
    final LevelData lv1 = generator.generateLevel(
      levelNumber: 1,
      seed: 101,
      forcedMask: ShapeMasks.orion,
    );
    final LevelData lv10 = generator.generateLevel(
      levelNumber: 10,
      seed: 101,
      forcedMask: ShapeMasks.orion,
    );
    final LevelData lv25 = generator.generateLevel(
      levelNumber: 25,
      seed: 101,
      forcedMask: ShapeMasks.orion,
    );

    final int t1 = calculateLevelTimeLimitSeconds(lv1);
    final int t10 = calculateLevelTimeLimitSeconds(lv10);
    final int t25 = calculateLevelTimeLimitSeconds(lv25);

    expect(t1, greaterThan(t10));
    expect(t10, greaterThan(t25));
    expect(t25, greaterThanOrEqualTo(30));
  });

  testWidgets(
    'Pikachu-style countdown ticks down, opens TimeUpDialog at 0s, and grants +30s via rewarded ad',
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
        StarPathApp(
          dependencies: deps,
          levelCompleteSheetDelay: Duration.zero,
          timeLimitOverrideSeconds: 2,
        ),
      );
      await tester.pump();

      expect(find.byKey(ZenHudOverlay.timerBadgeKey), findsOneWidget);
      expect(find.byKey(ZenHudOverlay.timerBarKey), findsOneWidget);
      expect(find.text('00:02'), findsOneWidget);

      // Tick 1 second -> 00:01
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:01'), findsOneWidget);

      // Tick final second -> 00:00 and TimeUpDialog opens.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(TimeUpDialog), findsOneWidget);
      expect(analytics.fails, <int>[1]);

      // Tap Watch Ad for +30s -> grants +30s and dismisses dialog.
      await tester.tap(find.byKey(TimeUpDialog.extraTimeButtonKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(TimeUpDialog), findsNothing);
      expect(find.text('00:30'), findsOneWidget);
      expect(
        adService.rewardedPlacements,
        contains(RewardPlacement.restoreHearts),
      );
    },
  );

  testWidgets(
    'First-time player sets pilot callsign while timer pauses, sees LV 1 tutorial hint, and persists name & sound toggle',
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
      final InMemoryPlayerProfileStore profileStore =
          InMemoryPlayerProfileStore(initialProfile: const PlayerProfile());

      addTearDown(purchaseService.dispose);

      final StarPathDependencies deps = StarPathDependencies(
        solver: solver,
        generator: generator,
        sessionController: controller,
        progressRepository: progress,
        purchaseService: purchaseService,
        adService: adService,
        analyticsService: analytics,
        profileStore: profileStore,
        initialProfile: const PlayerProfile(),
        initialLevelNumber: 1,
      );

      await tester.pumpWidget(
        StarPathApp(
          dependencies: deps,
          levelCompleteSheetDelay: Duration.zero,
          timeLimitOverrideSeconds: 10,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Onboarding dialog appears for first-time player & timer stays paused at 00:10.
      expect(find.byType(PilotNameDialog), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('00:10'), findsOneWidget);

      // Enter pilot name and start drifting.
      await tester.enterText(find.byKey(PilotNameDialog.nameFieldKey), 'Minh');
      await tester.tap(find.byKey(PilotNameDialog.confirmButtonKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(PilotNameDialog), findsNothing);
      expect(profileStore.profile.playerName, 'Minh');

      // LV 1 tutorial hint is shown until first arrow escapes.
      expect(find.byKey(ZenHudOverlay.tutorialHintKey), findsOneWidget);

      final GameWidget<StarPathGame> gameWidget = tester.widget(
        find.byType(GameWidget<StarPathGame>),
      );
      gameWidget.game!.handleArrowTap('a1');
      await tester.pump();

      expect(find.byKey(ZenHudOverlay.tutorialHintKey), findsNothing);
      expect(profileStore.profile.hasSeenTutorialHint, isTrue);

      // Open Star Atlas and verify pilot callsign is shown.
      await tester.tap(find.byKey(ZenHudOverlay.starAtlasButtonKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('PILOT • MINH'), findsOneWidget);
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Open Settings, toggle Sound off, and verify persistence in profileStore.
      await tester.tap(find.byKey(ZenHudOverlay.settingsButtonKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Minh'), findsOneWidget);
      await tester.tap(find.byKey(SettingsSheet.soundSwitchKey));
      await tester.pump();
      expect(profileStore.profile.soundEnabled, isFalse);
    },
  );
}
