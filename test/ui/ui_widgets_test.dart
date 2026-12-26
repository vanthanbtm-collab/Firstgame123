import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/ui/daily_constellation_screen.dart';
import 'package:star_arrow_escape/ui/hud_overlay.dart';
import 'package:star_arrow_escape/ui/level_complete_sheet.dart';
import 'package:star_arrow_escape/ui/out_of_hearts_dialog.dart';
import 'package:star_arrow_escape/ui/settings_sheet.dart';
import 'package:star_arrow_escape/ui/star_atlas_screen.dart';

class _FakeAdService implements IAdService {
  bool rewardResult;
  final List<RewardPlacement> requestedPlacements = <RewardPlacement>[];

  _FakeAdService({this.rewardResult = true});

  @override
  bool get isInitialized => true;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> maybeShowInterstitial({required int completedLevel}) async {}

  @override
  Future<bool> showRewardedAd(RewardPlacement placement) async {
    requestedPlacements.add(placement);
    return rewardResult;
  }
}

class _FakePurchaseService implements IPurchaseService {
  bool _zenPassActive;
  bool purchaseResult;
  bool restoreResult;
  int purchaseCalls = 0;
  int restoreCalls = 0;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  _FakePurchaseService({this.purchaseResult = true, this.restoreResult = true})
    : _zenPassActive = false;

  @override
  bool get isZenPassActive => _zenPassActive;

  @override
  Stream<bool> get zenPassStream => _controller.stream;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> purchaseZenPass() async {
    purchaseCalls++;
    if (purchaseResult) {
      _zenPassActive = true;
      _controller.add(true);
    }
    return purchaseResult;
  }

  @override
  Future<bool> restorePurchases() async {
    restoreCalls++;
    if (restoreResult) {
      _zenPassActive = true;
      _controller.add(true);
    }
    return restoreResult;
  }

  void dispose() {
    _controller.close();
  }
}

class _FakeProgressRepository implements IProgressRepository {
  int highestLevel = 5;
  final Set<String> unlockedMasks;
  int streak;
  final Set<String> completedDailies = <String>{};

  _FakeProgressRepository({Set<String>? unlockedMasks, this.streak = 4})
    : unlockedMasks = unlockedMasks ?? <String>{'orion'};

  @override
  Future<int> getHighestUnlockedLevel() async => highestLevel;

  @override
  Future<void> saveHighestUnlockedLevel(int level) async {
    highestLevel = level;
  }

  @override
  Future<Set<String>> getUnlockedMaskIds() async =>
      Set<String>.from(unlockedMasks);

  @override
  Future<void> unlockMaskId(String maskId) async {
    unlockedMasks.add(maskId);
  }

  @override
  Future<int> getDailyStreak() async => streak;

  @override
  Future<void> markDailyCompleted(String isoDate) async {
    completedDailies.add(isoDate);
  }
}

ShapeMask _sampleMask(
  String id,
  String title, {
  String category = 'constellation',
}) {
  return ShapeMask(
    maskId: id,
    title: title,
    category: category,
    funFact: '$title is visible in the night sky and guides travelers.',
    width: 5,
    height: 5,
    activeCells: <GridPoint>{
      const GridPoint(1, 1),
      const GridPoint(2, 2),
      const GridPoint(3, 1),
      const GridPoint(2, 3),
    },
    starNodes: const <GridPoint>[
      GridPoint(1, 1),
      GridPoint(2, 2),
      GridPoint(3, 1),
    ],
  );
}

Widget _wrapApp(Widget child) {
  return MaterialApp(
    theme: ThemeData.dark(),
    home: Scaffold(body: child),
  );
}

void main() {
  group('ZenHudOverlay', () {
    testWidgets(
      'renders top bar, hearts, bottom pills and fires all callbacks',
      (WidgetTester tester) async {
        int undoCount = 0;
        int hintCount = 0;
        int starBreakCount = 0;
        int settingsCount = 0;
        int atlasCount = 0;
        int dailyCount = 0;

        await tester.pumpWidget(
          _wrapApp(
            ZenHudOverlay(
              levelNumber: 7,
              maskTitle: 'Orion Belt',
              hearts: 2,
              maxHearts: 3,
              undoCharges: 2,
              isStarBreakMode: false,
              onUndo: () => undoCount++,
              onSmartHint: () => hintCount++,
              onToggleStarBreak: () => starBreakCount++,
              onOpenSettings: () => settingsCount++,
              onOpenStarAtlas: () => atlasCount++,
              onOpenDaily: () => dailyCount++,
            ),
          ),
        );

        expect(find.text('LV 7'), findsOneWidget);
        expect(find.text('Orion Belt'), findsOneWidget);
        expect(find.byIcon(Icons.favorite_rounded), findsNWidgets(2));
        expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);

        expect(find.text('Undo'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('Smart Hint'), findsOneWidget);
        expect(find.text('Star Break'), findsOneWidget);
        // Smart Hint & Star Break show RV badges while Undo still has free charges.
        expect(find.text('RV'), findsNWidgets(2));

        await tester.tap(find.byKey(ZenHudOverlay.undoButtonKey));
        await tester.tap(find.byKey(ZenHudOverlay.smartHintButtonKey));
        await tester.tap(find.byKey(ZenHudOverlay.starBreakButtonKey));
        await tester.tap(find.byKey(ZenHudOverlay.settingsButtonKey));
        await tester.tap(find.byKey(ZenHudOverlay.starAtlasButtonKey));
        await tester.tap(find.byKey(ZenHudOverlay.dailyButtonKey));
        await tester.pump();

        expect(undoCount, 1);
        expect(hintCount, 1);
        expect(starBreakCount, 1);
        expect(settingsCount, 1);
        expect(atlasCount, 1);
        expect(dailyCount, 1);
      },
    );

    testWidgets(
      'shows RV icon on Undo when free charges reach 0 and highlights Star Break mode',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          _wrapApp(
            ZenHudOverlay(
              levelNumber: 3,
              maskTitle: 'Lyra',
              hearts: 3,
              undoCharges: 0,
              isStarBreakMode: true,
              onUndo: () {},
              onSmartHint: () {},
              onToggleStarBreak: () {},
              onOpenSettings: () {},
              onOpenStarAtlas: () {},
            ),
          ),
        );

        expect(
          find.text('Star Break active — tap any arrow to clear'),
          findsOneWidget,
        );
        expect(find.text('ON'), findsOneWidget);
        // Undo (0 charges) + Smart Hint both show RV badge; Star Break shows ON.
        expect(find.text('RV'), findsNWidgets(2));
      },
    );
  });

  group('LevelCompleteSheet', () {
    testWidgets(
      'renders unlocked constellation, funFact, Next button, and Remove Ads pill when not Zen Pass',
      (WidgetTester tester) async {
        final ShapeMask mask = _sampleMask('cassiopeia', 'Cassiopeia');
        bool nextTapped = false;
        bool removeAdsTapped = false;

        await tester.pumpWidget(
          _wrapApp(
            LevelCompleteSheet(
              mask: mask,
              levelNumber: 4,
              heartsRemaining: 3,
              isZenPassActive: false,
              onNextLevel: () => nextTapped = true,
              onRemoveAds: () => removeAdsTapped = true,
            ),
          ),
        );

        expect(find.text('Cassiopeia'), findsOneWidget);
        expect(find.text(mask.funFact), findsOneWidget);
        expect(find.text('Next Constellation'), findsOneWidget);
        expect(find.text('Remove Ads (\$3.99)'), findsOneWidget);

        await tester.tap(find.byKey(LevelCompleteSheet.nextButtonKey));
        await tester.tap(find.byKey(LevelCompleteSheet.removeAdsPillKey));
        await tester.pump();

        expect(nextTapped, isTrue);
        expect(removeAdsTapped, isTrue);
      },
    );

    testWidgets('hides Remove Ads pill when Zen Pass is active', (
      WidgetTester tester,
    ) async {
      final ShapeMask mask = _sampleMask('lyra', 'Lyra');

      await tester.pumpWidget(
        _wrapApp(
          LevelCompleteSheet(
            mask: mask,
            levelNumber: 5,
            isZenPassActive: true,
            onNextLevel: () {},
          ),
        ),
      );

      expect(find.text('Remove Ads (\$3.99)'), findsNothing);
      expect(find.byKey(LevelCompleteSheet.removeAdsPillKey), findsNothing);
    });
  });

  group('OutOfHeartsDialog', () {
    testWidgets(
      'triggers RewardPlacement.restoreHearts and fires restore/restart callbacks',
      (WidgetTester tester) async {
        final _FakeAdService adService = _FakeAdService(rewardResult: true);
        int restoreCalls = 0;
        int restartCalls = 0;

        await tester.pumpWidget(
          _wrapApp(
            OutOfHeartsDialog(
              adService: adService,
              onRestoreHearts: () => restoreCalls++,
              onRestartLevel: () => restartCalls++,
            ),
          ),
        );

        expect(find.text('Out of Hearts'), findsOneWidget);
        expect(find.text('Watch Ad to Restore 3 Hearts'), findsOneWidget);
        expect(find.text('Restart Level (Free)'), findsOneWidget);

        await tester.tap(find.byKey(OutOfHeartsDialog.restoreButtonKey));
        await tester.pumpAndSettle();

        expect(adService.requestedPlacements, <RewardPlacement>[
          RewardPlacement.restoreHearts,
        ]);
        expect(restoreCalls, 1);

        await tester.tap(find.byKey(OutOfHeartsDialog.restartButtonKey));
        await tester.pump();
        expect(restartCalls, 1);
      },
    );

    testWidgets('shows feedback and does not restore when RV ad is dismissed', (
      WidgetTester tester,
    ) async {
      final _FakeAdService adService = _FakeAdService(rewardResult: false);
      int restoreCalls = 0;

      await tester.pumpWidget(
        _wrapApp(
          OutOfHeartsDialog(
            adService: adService,
            onRestoreHearts: () => restoreCalls++,
            onRestartLevel: () {},
          ),
        ),
      );

      await tester.tap(find.byKey(OutOfHeartsDialog.restoreButtonKey));
      await tester.pumpAndSettle();

      expect(restoreCalls, 0);
      expect(
        find.text('Ad was not completed. Try again or restart free.'),
        findsOneWidget,
      );
    });
  });

  group('StarAtlasScreen', () {
    testWidgets(
      'shows discovery progress counter and unlocked vs locked cards',
      (WidgetTester tester) async {
        final List<ShapeMask> masks = <ShapeMask>[
          _sampleMask('orion', 'Orion'),
          _sampleMask('eiffel', 'Eiffel Tower', category: 'landmark'),
          _sampleMask('draco', 'Draco'),
          _sampleMask('arcade', 'Pixel Rocket', category: 'retro'),
        ];
        final _FakeProgressRepository repo = _FakeProgressRepository(
          unlockedMasks: <String>{'orion', 'eiffel'},
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: StarAtlasScreen(allMasks: masks, progressRepository: repo),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('2 / 4 Discovered'), findsOneWidget);
        expect(find.text('Orion'), findsOneWidget);
        expect(find.text('Eiffel Tower'), findsOneWidget);
        expect(find.text('Undiscovered'), findsNWidgets(2));
        expect(find.text('Draco'), findsNothing);

        // Tapping an unlocked constellation opens its detail sheet with funFact.
        await tester.tap(find.byKey(const Key('atlas_card_orion')));
        await tester.pumpAndSettle();

        expect(find.text(masks.first.funFact), findsOneWidget);
      },
    );
  });

  group('DailyConstellationScreen', () {
    testWidgets(
      'displays streak, today puzzle button, and unlocks missed days via dailyArchive RV',
      (WidgetTester tester) async {
        final _FakeAdService adService = _FakeAdService(rewardResult: true);
        final _FakeProgressRepository repo = _FakeProgressRepository(streak: 6);
        final List<String> playedDates = <String>[];
        final List<String> unlockedDates = <String>[];

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: DailyConstellationScreen(
              today: DateTime(2026, 12, 15),
              completedIsoDates: const <String>{'2026-12-14'},
              adService: adService,
              progressRepository: repo,
              onPlayDailyPuzzle: playedDates.add,
              onArchiveUnlocked: unlockedDates.add,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('6 Day Streak'), findsOneWidget);
        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text('Play Today’s Puzzle'), findsOneWidget);

        // Tap Today's puzzle button.
        await tester.tap(
          find.byKey(DailyConstellationScreen.todayPuzzleButtonKey),
        );
        await tester.pump();
        expect(playedDates, <String>['2026-12-15']);

        // Tap a past missed day (2026-12-10) -> triggers RewardPlacement.dailyArchive.
        final Finder missedDayCell = find.byKey(
          DailyConstellationScreen.dayCellKey('2026-12-10'),
        );
        await tester.ensureVisible(missedDayCell);
        await tester.tap(missedDayCell);
        await tester.pumpAndSettle();

        expect(adService.requestedPlacements, <RewardPlacement>[
          RewardPlacement.dailyArchive,
        ]);
        expect(unlockedDates, <String>['2026-12-10']);
        expect(playedDates, <String>['2026-12-15', '2026-12-10']);
      },
    );
  });

  group('SettingsSheet', () {
    testWidgets(
      'renders Sound/Haptics toggles, Zen Pass, mandatory Restore Purchases, and Privacy Policy',
      (WidgetTester tester) async {
        final _FakePurchaseService purchaseService = _FakePurchaseService(
          purchaseResult: true,
          restoreResult: true,
        );
        addTearDown(purchaseService.dispose);

        bool sound = true;
        bool haptics = true;
        bool privacyTapped = false;

        await tester.pumpWidget(
          _wrapApp(
            SettingsSheet(
              soundEnabled: sound,
              hapticsEnabled: haptics,
              purchaseService: purchaseService,
              onSoundChanged: (bool value) => sound = value,
              onHapticsChanged: (bool value) => haptics = value,
              onOpenPrivacyPolicy: () => privacyTapped = true,
            ),
          ),
        );

        expect(find.text('Sound'), findsOneWidget);
        expect(find.text('Haptics'), findsOneWidget);
        expect(find.text('Zen Pass — Remove Ads (\$3.99)'), findsOneWidget);
        expect(find.text('Restore Purchases'), findsOneWidget);
        expect(find.text('Privacy Policy'), findsOneWidget);

        await tester.tap(find.byKey(SettingsSheet.soundSwitchKey));
        await tester.tap(find.byKey(SettingsSheet.hapticsSwitchKey));
        await tester.pump();
        expect(sound, isFalse);
        expect(haptics, isFalse);

        // Mandatory Apple Restore Purchases button works cleanly.
        await tester.tap(find.byKey(SettingsSheet.restorePurchasesButtonKey));
        await tester.pumpAndSettle();

        expect(purchaseService.restoreCalls, 1);
        expect(find.text('Purchases restored successfully.'), findsOneWidget);
        expect(find.text('Zen Pass Active — Ads Removed'), findsOneWidget);

        await tester.tap(find.byKey(SettingsSheet.privacyPolicyButtonKey));
        await tester.pump();
        expect(privacyTapped, isTrue);
      },
    );

    testWidgets('invokes purchaseZenPass when tapping Zen Pass button', (
      WidgetTester tester,
    ) async {
      final _FakePurchaseService purchaseService = _FakePurchaseService(
        purchaseResult: true,
      );
      addTearDown(purchaseService.dispose);

      await tester.pumpWidget(
        _wrapApp(
          SettingsSheet(
            soundEnabled: true,
            hapticsEnabled: true,
            purchaseService: purchaseService,
            onSoundChanged: (_) {},
            onHapticsChanged: (_) {},
          ),
        ),
      );

      await tester.tap(find.byKey(SettingsSheet.zenPassButtonKey));
      await tester.pumpAndSettle();

      expect(purchaseService.purchaseCalls, 1);
      expect(
        find.text('Zen Pass activated. Enjoy ad-free stargazing.'),
        findsOneWidget,
      );
    });
  });

  group('Compact mobile viewport layout', () {
    testWidgets('ZenHudOverlay renders without overflow on 360px wide phone', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapApp(
          ZenHudOverlay(
            levelNumber: 42,
            maskTitle: 'Cassiopeia Constellation',
            hearts: 3,
            undoCharges: 3,
            remainingSeconds: 135,
            totalSeconds: 150,
            isStarBreakMode: true,
            onUndo: () {},
            onSmartHint: () {},
            onToggleStarBreak: () {},
            onOpenSettings: () {},
            onOpenStarAtlas: () {},
            onOpenDaily: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('02:15'), findsOneWidget);
      expect(find.byKey(ZenHudOverlay.timerBarKey), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      expect(find.text('Smart Hint'), findsOneWidget);
      expect(find.text('Star Break'), findsOneWidget);
    });

    testWidgets(
      'ZenHudOverlay constrains top and bottom bars to maxWidth 480 on wide Web/iPad screens',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapApp(
            ZenHudOverlay(
              levelNumber: 7,
              maskTitle: 'Orion',
              hearts: 3,
              undoCharges: 3,
              onUndo: () {},
              onSmartHint: () {},
              onToggleStarBreak: () {},
              onOpenSettings: () {},
              onOpenStarAtlas: () {},
              onOpenDaily: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Rect settingsRect = tester.getRect(
          find.byKey(ZenHudOverlay.settingsButtonKey),
        );
        final Rect starAtlasRect = tester.getRect(
          find.byKey(ZenHudOverlay.starAtlasButtonKey),
        );
        final Rect undoRect = tester.getRect(
          find.byKey(ZenHudOverlay.undoButtonKey),
        );
        final Rect starBreakRect = tester.getRect(
          find.byKey(ZenHudOverlay.starBreakButtonKey),
        );

        // Settings gear sits immediately to the right of Star Atlas.
        expect(settingsRect.left, greaterThan(starAtlasRect.right));
        // Bottom action bar stays within 480px centered width on wide screens.
        expect(starBreakRect.right - undoRect.left, closeTo(480.0, 0.01));
        expect(settingsRect.right, lessThanOrEqualTo((1280 + 480) / 2 + 1));
      },
    );
  });
}
