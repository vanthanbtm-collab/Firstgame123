import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_core/firebase_core.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/game_core/game_core.dart';
import 'package:star_arrow_escape/game_engine/starpath_game.dart';
import 'package:star_arrow_escape/services/ad_config.dart';
import 'package:star_arrow_escape/services/admob_service.dart';
import 'package:star_arrow_escape/services/firebase_analytics_service.dart';
import 'package:star_arrow_escape/services/local_progress_repository.dart';
import 'package:star_arrow_escape/services/player_profile_store.dart';
import 'package:star_arrow_escape/services/revenuecat_service.dart';
import 'package:star_arrow_escape/services/zen_sound_service.dart';
import 'package:star_arrow_escape/ui/daily_constellation_screen.dart';
import 'package:star_arrow_escape/ui/hud_overlay.dart';
import 'package:star_arrow_escape/ui/level_complete_sheet.dart';
import 'package:star_arrow_escape/ui/out_of_hearts_dialog.dart';
import 'package:star_arrow_escape/ui/pilot_name_dialog.dart';
import 'package:star_arrow_escape/ui/settings_sheet.dart';
import 'package:star_arrow_escape/ui/star_atlas_screen.dart';
import 'package:star_arrow_escape/ui/time_up_dialog.dart';
import 'package:star_arrow_escape/ui/zen_ui_theme.dart';

/// Computes a fair, Pikachu-style countdown limit (in seconds) that starts
/// generous on early levels and progressively tightens as [LevelData.levelNumber]
/// climbs, while always scaling fairly with the board's arrow count.
int calculateLevelTimeLimitSeconds(LevelData level) {
  final int levelIndex = math.max(0, level.levelNumber - 1);
  final int arrowCount = math.max(1, level.arrows.length);

  // Starts at 4.5s/arrow on Level 1 and tightens smoothly down to 1.35s/arrow
  // on high levels (Level 22+).
  final double secondsPerArrow = (4.5 - levelIndex * 0.15)
      .clamp(1.35, 4.5)
      .toDouble();

  // Early-game learning grace buffer (30s on Level 1 -> 0s by Level 16).
  final int graceSeconds = math.max(0, 30 - levelIndex * 2);

  final int rawSeconds = (arrowCount * secondsPerArrow).round() + graceSeconds;
  final int minFairSeconds = math.max(30, (arrowCount * 1.15).ceil());
  return rawSeconds.clamp(minFairSeconds, 180);
}

/// Holds the wired contract implementations for the StarPath application.
class StarPathDependencies {
  final ILevelSolver solver;
  final ILevelGenerator generator;
  final IGameSessionController sessionController;
  final IProgressRepository progressRepository;
  final IPurchaseService purchaseService;
  final IAdService adService;
  final IAnalyticsService analyticsService;
  final IZenSoundService? soundService;
  final IPlayerProfileStore? profileStore;
  final PlayerProfile? initialProfile;
  final int initialLevelNumber;
  final Set<String> initialUnlockedMaskIds;
  final int initialDailyStreak;
  final Set<String> initialCompletedDailyDates;

  const StarPathDependencies({
    required this.solver,
    required this.generator,
    required this.sessionController,
    required this.progressRepository,
    required this.purchaseService,
    required this.adService,
    required this.analyticsService,
    this.soundService,
    this.profileStore,
    this.initialProfile,
    this.initialLevelNumber = 1,
    this.initialUnlockedMaskIds = const <String>{},
    this.initialDailyStreak = 0,
    this.initialCompletedDailyDates = const <String>{},
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: ZenUiColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  final StarPathDependencies dependencies = await bootstrapStarPath();
  runApp(StarPathApp(dependencies: dependencies));
}

/// Composition root initializing Firebase, RevenueCat, AdMob, Local Save, and
/// Pure Dart Game Core with defensive `try-catch` guards so the app boots
/// cleanly even without native Firebase plist/json files or live API keys.
Future<StarPathDependencies> bootstrapStarPath() async {
  // 1. Firebase Core + Analytics (safe fallback if config files are absent).
  try {
    await Firebase.initializeApp();
  } catch (error) {
    debugPrint(
      'StarPath bootstrap: Firebase.initializeApp skipped (missing config or offline): $error',
    );
  }
  const IAnalyticsService analyticsService = FirebaseAnalyticsService();

  // 2. Offline-first Local Progress Repository.
  final LocalProgressRepository progressRepository = LocalProgressRepository();

  // 3. RevenueCat Zen Pass service (graceful offline fallback without API key).
  final RevenueCatService purchaseService = RevenueCatService();
  try {
    await purchaseService.initialize();
  } catch (error) {
    debugPrint('StarPath bootstrap: RevenueCat initialize skipped: $error');
  }

  // 4. AdMob service (uses Google Test IDs automatically in debug mode).
  AdConfig adConfig;
  try {
    adConfig = AdConfig.fromEnvironment();
  } catch (error) {
    debugPrint(
      'StarPath bootstrap: AdConfig falling back to Google Test IDs: $error',
    );
    adConfig = AdConfig(useProdAds: false);
  }

  final AdMobService adService = AdMobService(
    purchaseService: purchaseService,
    adConfig: adConfig,
    analyticsService: analyticsService,
  );
  try {
    await adService.initialize();
  } catch (error) {
    debugPrint('StarPath bootstrap: AdMob initialize skipped: $error');
  }

  // 5. Hydrate persisted player progress (safe fallback to level 1).
  int highestLevel = 1;
  Set<String> unlockedMasks = const <String>{};
  int dailyStreak = 0;
  Set<String> completedDailyDates = const <String>{};

  try {
    highestLevel = await progressRepository.getHighestUnlockedLevel();
    unlockedMasks = await progressRepository.getUnlockedMaskIds();
    dailyStreak = await progressRepository.getDailyStreak();
    completedDailyDates = await progressRepository.getCompletedDailyDates();
  } catch (error) {
    debugPrint('StarPath bootstrap: failed to hydrate local progress: $error');
  }

  // 6. Player profile & Sound/Haptics preferences.
  final LocalPlayerProfileStore profileStore = LocalPlayerProfileStore();
  PlayerProfile initialProfile = const PlayerProfile();
  try {
    initialProfile = await profileStore.loadProfile();
  } catch (error) {
    debugPrint('StarPath bootstrap: failed to load player profile: $error');
  }

  // 7. Zen Pentatonic SFX audio cache (preloaded for zero-latency playback).
  final ZenSoundService soundService = ZenSoundService(
    initialEnabled: initialProfile.soundEnabled,
  );
  try {
    await soundService.preload();
  } catch (error) {
    debugPrint('StarPath bootstrap: audio preload skipped: $error');
  }

  // 8. Pure Dart Game Core (Solver, Generator, Session Controller).
  const ILevelSolver solver = KahnSolver();
  const ILevelGenerator generator = LevelGenerator(solver: solver);
  final IGameSessionController sessionController = GameSessionController(
    solver: solver,
  );

  return StarPathDependencies(
    solver: solver,
    generator: generator,
    sessionController: sessionController,
    progressRepository: progressRepository,
    purchaseService: purchaseService,
    adService: adService,
    analyticsService: analyticsService,
    soundService: soundService,
    profileStore: profileStore,
    initialProfile: initialProfile,
    initialLevelNumber: highestLevel,
    initialUnlockedMaskIds: unlockedMasks,
    initialDailyStreak: dailyStreak,
    initialCompletedDailyDates: completedDailyDates,
  );
}

/// Root Flutter widget for StarPath: Arrow Escape.
class StarPathApp extends StatelessWidget {
  final StarPathDependencies dependencies;
  final Duration levelCompleteSheetDelay;
  final int? timeLimitOverrideSeconds;

  const StarPathApp({
    super.key,
    required this.dependencies,
    this.levelCompleteSheetDelay = const Duration(milliseconds: 650),
    this.timeLimitOverrideSeconds,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CosmoDrift: Arrow Rush',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: ZenUiColors.background,
        colorScheme: const ColorScheme.dark(
          surface: ZenUiColors.surface,
          primary: ZenUiColors.skyCyan,
          secondary: ZenUiColors.starlightGold,
          error: ZenUiColors.coral,
        ),
        useMaterial3: true,
      ),
      home: StarPathPlayScreen(
        dependencies: dependencies,
        levelCompleteSheetDelay: levelCompleteSheetDelay,
        timeLimitOverrideSeconds: timeLimitOverrideSeconds,
      ),
    );
  }
}

/// Main gameplay screen uniting the Flame [StarPathGame] canvas with the Zen
/// floating HUD, completion/failure sheets, Star Atlas, Daily Constellation,
/// and Settings.
class StarPathPlayScreen extends StatefulWidget {
  final StarPathDependencies dependencies;
  final Duration levelCompleteSheetDelay;
  final int? timeLimitOverrideSeconds;

  const StarPathPlayScreen({
    super.key,
    required this.dependencies,
    this.levelCompleteSheetDelay = const Duration(milliseconds: 650),
    this.timeLimitOverrideSeconds,
  });

  @override
  State<StarPathPlayScreen> createState() => _StarPathPlayScreenState();
}

class _StarPathPlayScreenState extends State<StarPathPlayScreen>
    with WidgetsBindingObserver {
  static const int _extraTimeBonusSeconds = 30;

  late final StarPathGame _game;
  StreamSubscription<bool>? _zenPassSubscription;
  Timer? _countdownTimer;

  late LevelData _currentLevel;
  late int _highestUnlockedLevel;
  late Set<String> _unlockedMaskIds;
  late int _dailyStreak;
  late Set<String> _completedDailyDates;
  final Set<String> _unlockedArchiveDates = <String>{};

  int _totalLevelSeconds = 120;
  int _remainingSeconds = 120;
  int _activePlaySeconds = 0;

  String? _activeDailyIsoDate;
  String? _playerName;
  bool _hasSeenTutorialHint = false;
  bool _isReplayMode = false;
  bool _isZenPassActive = false;
  bool _soundEnabled = true;
  bool _hapticsEnabled = true;
  bool _hasPendingStarBreak = false;
  bool _isShowingAd = false;
  bool _isModalOpen = false;
  bool _isSubRouteOpen = false;
  bool _isAppPaused = false;
  bool _isTimeUp = false;

  StarPathDependencies get _deps => widget.dependencies;
  IGameSessionController get _controller => _deps.sessionController;
  late final IZenSoundService _sound;
  late final IPlayerProfileStore _profileStore;

  bool get _isTimerPaused =>
      _isAppPaused ||
      _isModalOpen ||
      _isSubRouteOpen ||
      _isShowingAd ||
      _isTimeUp ||
      _game.isLevelCompleted ||
      _game.isLevelFailed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final bool hasInjectedProfile =
        _deps.profileStore != null || _deps.initialProfile != null;
    final PlayerProfile profile =
        _deps.initialProfile ??
        (hasInjectedProfile
            ? const PlayerProfile()
            : const PlayerProfile(
                playerName: PilotNameDialog.defaultFallbackName,
                hasSeenTutorialHint: true,
              ));
    _profileStore =
        _deps.profileStore ??
        InMemoryPlayerProfileStore(initialProfile: profile);
    _sound = _deps.soundService ?? NoOpZenSoundService();

    _playerName = profile.playerName;
    _soundEnabled = profile.soundEnabled;
    _hapticsEnabled = profile.hapticsEnabled;
    _hasSeenTutorialHint = profile.hasSeenTutorialHint;
    _sound.setEnabled(_soundEnabled);

    _highestUnlockedLevel = math.max(1, _deps.initialLevelNumber);
    _unlockedMaskIds = Set<String>.from(_deps.initialUnlockedMaskIds);
    _dailyStreak = _deps.initialDailyStreak;
    _completedDailyDates = Set<String>.from(_deps.initialCompletedDailyDates);
    _isZenPassActive = _deps.purchaseService.isZenPassActive;

    _zenPassSubscription = _deps.purchaseService.zenPassStream.listen((
      bool isActive,
    ) {
      if (!mounted) return;
      setState(() => _isZenPassActive = isActive);
    });

    final LevelData initialLevel = _generateCampaignLevel(
      _highestUnlockedLevel,
    );
    _currentLevel = initialLevel;
    _resetTimerForLevel(initialLevel);
    _controller.loadLevel(initialLevel);
    _deps.analyticsService.logLevelStart(
      initialLevel.levelNumber,
      initialLevel.mask.maskId,
    );

    _game = StarPathGame(
      controller: _controller,
      onLevelComplete: _handleLevelComplete,
      onHeartsChanged: _handleHeartsChanged,
      onArrowEscaped: _handleArrowEscaped,
      onLevelFailed: _handleLevelFailed,
      onBlockedTap: _handleBlockedTap,
    );

    _startCountdownTicker();

    if (!profile.hasPlayerName) {
      _isModalOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_promptInitialPlayerName());
      });
    }
  }

  Future<void> _promptInitialPlayerName() async {
    if (!mounted) {
      _isModalOpen = false;
      return;
    }
    try {
      final String? chosen = await PilotNameDialog.show(
        context,
        isFirstTime: true,
      );
      final String finalName = (chosen != null && chosen.trim().isNotEmpty)
          ? chosen.trim()
          : PilotNameDialog.defaultFallbackName;
      await _updatePlayerName(finalName);
    } finally {
      _isModalOpen = false;
    }
  }

  Future<void> _updatePlayerName(String name) async {
    final String trimmed = name.trim();
    if (trimmed.isEmpty) return;
    if (mounted) {
      setState(() => _playerName = trimmed);
    }
    try {
      await _profileStore.savePlayerName(trimmed);
    } catch (error) {
      debugPrint('CosmoDrift profile: failed to save player name: $error');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppPaused = state != AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    unawaited(_zenPassSubscription?.cancel());
    super.dispose();
  }

  void _resetTimerForLevel(LevelData level) {
    final int limit =
        widget.timeLimitOverrideSeconds ??
        calculateLevelTimeLimitSeconds(level);
    _totalLevelSeconds = math.max(1, limit);
    _remainingSeconds = _totalLevelSeconds;
    _activePlaySeconds = 0;
    _isTimeUp = false;
  }

  void _startCountdownTicker() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _isTimerPaused) return;

      if (_remainingSeconds <= 1) {
        setState(() {
          _remainingSeconds = 0;
          _activePlaySeconds += 1;
        });
        _handleTimeUp();
        return;
      }

      setState(() {
        _remainingSeconds -= 1;
        _activePlaySeconds += 1;
      });

      // Gentle urgency cue during the final 5 seconds.
      if (_remainingSeconds <= 5 && _hapticsEnabled) {
        unawaited(HapticFeedback.selectionClick());
      }
    });
  }

  void _handleTimeUp() {
    if (!mounted || _isModalOpen || _game.isLevelCompleted) return;
    _isTimeUp = true;
    _isModalOpen = true;
    _hasPendingStarBreak = false;
    _game.setStarBreakMode(false);
    _sound.playLevelFail();
    if (_hapticsEnabled) {
      unawaited(HapticFeedback.heavyImpact());
    }
    _deps.analyticsService.logLevelFail(_currentLevel.levelNumber);
    setState(() {});

    unawaited(
      TimeUpDialog.show(
        context,
        adService: _deps.adService,
        bonusSeconds: _extraTimeBonusSeconds,
        onGrantExtraTime: () {
          Navigator.of(context).pop();
          setState(() {
            _isTimeUp = false;
            _remainingSeconds = _extraTimeBonusSeconds;
            _totalLevelSeconds = math.max(
              _totalLevelSeconds,
              _extraTimeBonusSeconds,
            );
          });
          _sound.playHint();
        },
        onRestartLevel: () {
          Navigator.of(context).pop();
          _restartCurrentLevel();
        },
      ).whenComplete(() {
        _isModalOpen = false;
      }),
    );
  }

  void _restartCurrentLevel() {
    final LevelData freshLevel = _deps.generator.generateLevel(
      levelNumber: _currentLevel.levelNumber,
      seed: _currentLevel.seed,
      forcedMask: _currentLevel.mask,
    );
    _loadLevelIntoGame(
      freshLevel,
      dailyIsoDate: _activeDailyIsoDate,
      isReplayMode: _isReplayMode,
    );
  }

  LevelData _generateCampaignLevel(int levelNumber) {
    final int normalizedLevel = math.max(1, levelNumber);
    final int seed = normalizedLevel * 7919 + 104729;
    return _deps.generator.generateLevel(
      levelNumber: normalizedLevel,
      seed: seed,
    );
  }

  LevelData _generateDailyLevel(String isoDate) {
    final int hash = _stableHash(isoDate);
    final int maskIndex = hash % ShapeMasks.all.length;
    final ShapeMask mask = ShapeMasks.all[maskIndex];
    final int dailyDifficultyLevel = 8 + (hash % 18);
    return _deps.generator.generateLevel(
      levelNumber: dailyDifficultyLevel,
      seed: hash ^ 0x5DA117,
      forcedMask: mask,
    );
  }

  LevelData _generateReplayLevel(ShapeMask mask) {
    final int seed =
        (_stableHash(mask.maskId) ^ DateTime.now().millisecondsSinceEpoch) &
        0x7FFFFFFF;
    return _deps.generator.generateLevel(
      levelNumber: _highestUnlockedLevel,
      seed: seed,
      forcedMask: mask,
    );
  }

  int _stableHash(String input) {
    var hash = 2166136261;
    for (final int unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7FFFFFFF;
    }
    return hash;
  }

  void _loadLevelIntoGame(
    LevelData level, {
    String? dailyIsoDate,
    bool isReplayMode = false,
  }) {
    _currentLevel = level;
    _activeDailyIsoDate = dailyIsoDate;
    _isReplayMode = isReplayMode;
    _hasPendingStarBreak = false;
    _resetTimerForLevel(level);

    _game.loadLevel(level, syncController: true);
    _deps.analyticsService.logLevelStart(level.levelNumber, level.mask.maskId);

    if (mounted) {
      setState(() {});
    }
  }

  void _handleHeartsChanged(int remainingHearts) {
    if (!mounted) return;
    setState(() {});
  }

  void _handleArrowEscaped(int comboCount) {
    if (!_hasSeenTutorialHint) {
      _hasSeenTutorialHint = true;
      unawaited(_profileStore.markTutorialHintSeen());
    }
    final bool wasStarBreak = _hasPendingStarBreak && !_game.isStarBreakMode;
    if (wasStarBreak) {
      _hasPendingStarBreak = false;
      _sound.playStarBreak();
    } else {
      _sound.playEscape(comboCount);
    }
    if (_hapticsEnabled) {
      unawaited(HapticFeedback.lightImpact());
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _handleBlockedTap(TapOutcome outcome) {
    _sound.playBlocked();
    if (_hapticsEnabled) {
      unawaited(
        outcome == TapOutcome.blockedFirstTime
            ? HapticFeedback.mediumImpact()
            : HapticFeedback.selectionClick(),
      );
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _handleUndo() {
    if (_game.isLevelCompleted || _game.isLevelFailed) return;
    final bool undone = _game.undoLastMove();
    if (!undone) {
      final String message = _controller.undoCharges <= 0
          ? 'No free Undo charges left on this level.'
          : 'No moves to undo yet.';
      _showZenToast(message);
    } else {
      _sound.playUndo();
      if (_hapticsEnabled) {
        unawaited(HapticFeedback.selectionClick());
      }
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _handleSmartHint() async {
    if (_isShowingAd || _game.isLevelCompleted || _game.isLevelFailed) {
      return;
    }

    setState(() => _isShowingAd = true);
    bool rewarded = false;
    try {
      rewarded = await _deps.adService.showRewardedAd(
        RewardPlacement.smartHint,
      );
    } catch (error) {
      debugPrint('StarPath Smart Hint ad error: $error');
      rewarded = false;
    } finally {
      if (mounted) {
        setState(() => _isShowingAd = false);
      }
    }

    if (!mounted) return;

    if (!rewarded) {
      _showZenToast('Watch the full ad to reveal a Smart Hint.');
      return;
    }

    final String? hintedArrowId = _game.showBestHint();
    if (hintedArrowId == null) {
      _showZenToast('No hint available right now.');
    } else {
      _sound.playHint();
      if (_hapticsEnabled) {
        unawaited(HapticFeedback.selectionClick());
      }
    }
    setState(() {});
  }

  Future<void> _handleToggleStarBreak() async {
    if (_isShowingAd || _game.isLevelCompleted || _game.isLevelFailed) {
      return;
    }

    // Allow toggling off/on without re-watching an ad once earned.
    if (_game.isStarBreakMode) {
      _game.setStarBreakMode(false);
      setState(() {});
      return;
    }
    if (_hasPendingStarBreak) {
      _game.setStarBreakMode(true);
      setState(() {});
      return;
    }

    setState(() => _isShowingAd = true);
    bool rewarded = false;
    try {
      rewarded = await _deps.adService.showRewardedAd(
        RewardPlacement.starBreak,
      );
    } catch (error) {
      debugPrint('StarPath Star Break ad error: $error');
      rewarded = false;
    } finally {
      if (mounted) {
        setState(() => _isShowingAd = false);
      }
    }

    if (!mounted) return;

    if (!rewarded) {
      _showZenToast('Watch the full ad to charge Star Break.');
      return;
    }

    _hasPendingStarBreak = true;
    _game.setStarBreakMode(true);
    if (_hapticsEnabled) {
      unawaited(HapticFeedback.mediumImpact());
    }
    setState(() {});
  }

  void _handleLevelFailed() {
    if (!mounted || _isModalOpen) return;
    _isModalOpen = true;
    _hasPendingStarBreak = false;
    _sound.playLevelFail();
    _deps.analyticsService.logLevelFail(_currentLevel.levelNumber);
    setState(() {});

    unawaited(
      OutOfHeartsDialog.show(
        context,
        adService: _deps.adService,
        maxHearts: _currentLevel.maxHearts,
        onRestoreHearts: () {
          Navigator.of(context).pop();
          _game.restoreHearts();
          if (mounted) {
            setState(() {});
          }
        },
        onRestartLevel: () {
          Navigator.of(context).pop();
          _restartCurrentLevel();
        },
      ).whenComplete(() {
        _isModalOpen = false;
      }),
    );
  }

  Future<void> _handleLevelComplete() async {
    if (!mounted || _isModalOpen) return;
    _isModalOpen = true;
    _hasPendingStarBreak = false;
    _sound.playLevelComplete();

    if (_hapticsEnabled) {
      unawaited(HapticFeedback.heavyImpact());
    }

    final LevelData completedLevel = _currentLevel;
    final int heartsLeft = _controller.hearts;
    final int durationSec = math.max(1, _activePlaySeconds);
    final int remainingSec = _remainingSeconds;

    _deps.analyticsService.logLevelComplete(
      completedLevel.levelNumber,
      heartsLeft,
      durationSec,
    );

    await _persistLevelCompletion(completedLevel);
    if (mounted) {
      setState(() {});
    }

    if (widget.levelCompleteSheetDelay > Duration.zero) {
      await Future<void>.delayed(widget.levelCompleteSheetDelay);
    }
    if (!mounted) {
      _isModalOpen = false;
      return;
    }

    try {
      await LevelCompleteSheet.show(
        context,
        mask: completedLevel.mask,
        levelNumber: completedLevel.levelNumber,
        heartsRemaining: heartsLeft,
        maxHearts: completedLevel.maxHearts,
        clearDurationSeconds: durationSec,
        remainingSeconds: remainingSec,
        playerName: _playerName,
        isZenPassActive: _isZenPassActive,
        purchaseService: _deps.purchaseService,
        onRemoveAds: _handleRemoveAdsPurchase,
        onNextLevel: () {
          Navigator.of(context).pop();
          unawaited(_advanceAfterLevelComplete(completedLevel));
        },
      );
    } finally {
      _isModalOpen = false;
    }
  }

  Future<void> _persistLevelCompletion(LevelData completedLevel) async {
    final String maskId = completedLevel.mask.maskId;
    try {
      await _deps.progressRepository.unlockMaskId(maskId);
      _unlockedMaskIds = <String>{..._unlockedMaskIds, maskId};
    } catch (error) {
      debugPrint('StarPath save: failed to unlock mask $maskId: $error');
    }

    final String? completedDailyIso = _activeDailyIsoDate;
    if (completedDailyIso != null) {
      try {
        await _deps.progressRepository.markDailyCompleted(completedDailyIso);
        _completedDailyDates = <String>{
          ..._completedDailyDates,
          completedDailyIso,
        };
        _dailyStreak = await _deps.progressRepository.getDailyStreak();
      } catch (error) {
        debugPrint(
          'StarPath save: failed to record daily $completedDailyIso: $error',
        );
      }
      return;
    }

    if (!_isReplayMode) {
      final int nextLevel = completedLevel.levelNumber + 1;
      if (nextLevel > _highestUnlockedLevel) {
        _highestUnlockedLevel = nextLevel;
      }
      try {
        await _deps.progressRepository.saveHighestUnlockedLevel(
          _highestUnlockedLevel,
        );
      } catch (error) {
        debugPrint(
          'StarPath save: failed to persist highest level $_highestUnlockedLevel: $error',
        );
      }
    }
  }

  Future<void> _advanceAfterLevelComplete(LevelData completedLevel) async {
    try {
      await _deps.adService.maybeShowInterstitial(
        completedLevel: completedLevel.levelNumber,
      );
    } catch (error) {
      debugPrint('StarPath interstitial error: $error');
    }

    if (!mounted) return;

    final int nextCampaignLevel = (_activeDailyIsoDate != null || _isReplayMode)
        ? _highestUnlockedLevel
        : completedLevel.levelNumber + 1;
    final LevelData nextLevel = _generateCampaignLevel(nextCampaignLevel);
    _loadLevelIntoGame(nextLevel);
  }

  Future<void> _handleRemoveAdsPurchase() async {
    final bool purchased = await _deps.purchaseService.purchaseZenPass();
    if (!mounted) return;
    setState(() {
      _isZenPassActive = _deps.purchaseService.isZenPassActive || purchased;
    });
    _showZenToast(
      _isZenPassActive
          ? 'Zen Pass activated — Ads removed!'
          : 'Zen Pass purchase was not completed.',
    );
  }

  Future<void> _openStarAtlas() async {
    _isSubRouteOpen = true;
    try {
      try {
        final Set<String> refreshed = await _deps.progressRepository
            .getUnlockedMaskIds();
        if (mounted) {
          setState(() => _unlockedMaskIds = refreshed);
        }
      } catch (_) {
        // Fall back to in-memory set.
      }

      if (!mounted) return;

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext routeContext) => StarAtlasScreen(
            allMasks: ShapeMasks.all,
            unlockedMaskIds: _unlockedMaskIds,
            progressRepository: _deps.progressRepository,
            playerName: _playerName,
            onSelectMask: (ShapeMask mask) {
              Navigator.of(routeContext).pop();
              final LevelData replayLevel = _generateReplayLevel(mask);
              _loadLevelIntoGame(replayLevel, isReplayMode: true);
            },
          ),
        ),
      );
    } finally {
      _isSubRouteOpen = false;
    }
  }

  Future<void> _openDailyConstellation() async {
    _isSubRouteOpen = true;
    try {
      try {
        final int refreshedStreak = await _deps.progressRepository
            .getDailyStreak();
        Set<String> refreshedDates = _completedDailyDates;
        final IProgressRepository repo = _deps.progressRepository;
        if (repo is LocalProgressRepository) {
          refreshedDates = await repo.getCompletedDailyDates();
        }
        if (mounted) {
          setState(() {
            _dailyStreak = refreshedStreak;
            _completedDailyDates = refreshedDates;
          });
        }
      } catch (_) {
        // Fall back to in-memory state.
      }

      if (!mounted) return;

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext routeContext) => DailyConstellationScreen(
            dailyStreak: _dailyStreak,
            completedIsoDates: _completedDailyDates,
            unlockedArchiveIsoDates: _unlockedArchiveDates,
            adService: _deps.adService,
            progressRepository: _deps.progressRepository,
            onArchiveUnlocked: (String isoDate) {
              if (mounted) {
                setState(() => _unlockedArchiveDates.add(isoDate));
              }
            },
            onPlayDailyPuzzle: (String isoDate) {
              Navigator.of(routeContext).pop();
              final LevelData dailyLevel = _generateDailyLevel(isoDate);
              _loadLevelIntoGame(dailyLevel, dailyIsoDate: isoDate);
            },
          ),
        ),
      );
    } finally {
      _isSubRouteOpen = false;
    }
  }

  Future<void> _openSettings() async {
    _isSubRouteOpen = true;
    try {
      await SettingsSheet.show(
        context,
        soundEnabled: _soundEnabled,
        hapticsEnabled: _hapticsEnabled,
        isZenPassActive: _isZenPassActive,
        playerName: _playerName,
        onPlayerNameChanged: (String newName) {
          unawaited(_updatePlayerName(newName));
        },
        purchaseService: _deps.purchaseService,
        onSoundChanged: (bool value) {
          _sound.setEnabled(value);
          setState(() => _soundEnabled = value);
          unawaited(_profileStore.saveSoundEnabled(value));
        },
        onHapticsChanged: (bool value) {
          setState(() => _hapticsEnabled = value);
          unawaited(_profileStore.saveHapticsEnabled(value));
        },
        onPurchaseZenPass: () async {
          final bool purchased = await _deps.purchaseService.purchaseZenPass();
          if (mounted) {
            setState(() {
              _isZenPassActive =
                  _deps.purchaseService.isZenPassActive || purchased;
            });
          }
          return purchased;
        },
        onRestorePurchases: () async {
          final bool restored = await _deps.purchaseService.restorePurchases();
          if (mounted) {
            setState(() {
              _isZenPassActive =
                  _deps.purchaseService.isZenPassActive || restored;
            });
          }
          return restored;
        },
      );
    } finally {
      _isSubRouteOpen = false;
    }
  }

  void _showZenToast(String message) {
    if (!mounted) return;
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(color: ZenUiColors.textPrimary, fontSize: 13),
        ),
        backgroundColor: ZenUiColors.surfaceElevated,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: ZenUiColors.borderSubtle),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String title = _activeDailyIsoDate != null
        ? 'Daily • ${_currentLevel.mask.title}'
        : _currentLevel.mask.title;

    return Scaffold(
      backgroundColor: ZenUiColors.background,
      body: Stack(
        children: [
          Positioned.fill(child: GameWidget<StarPathGame>(game: _game)),
          Positioned.fill(
            child: ZenHudOverlay(
              levelNumber: _currentLevel.levelNumber,
              maskTitle: title,
              hearts: _controller.hearts,
              maxHearts: _currentLevel.maxHearts,
              undoCharges: _controller.undoCharges,
              remainingSeconds: _remainingSeconds,
              totalSeconds: _totalLevelSeconds,
              isStarBreakMode: _game.isStarBreakMode,
              showTutorialHint:
                  !_hasSeenTutorialHint &&
                  _currentLevel.levelNumber == 1 &&
                  _activeDailyIsoDate == null &&
                  !_isReplayMode,
              onUndo: _handleUndo,
              onSmartHint: () => unawaited(_handleSmartHint()),
              onToggleStarBreak: () => unawaited(_handleToggleStarBreak()),
              onOpenSettings: () => unawaited(_openSettings()),
              onOpenStarAtlas: () => unawaited(_openStarAtlas()),
              onOpenDaily: () => unawaited(_openDailyConstellation()),
            ),
          ),
        ],
      ),
    );
  }
}
