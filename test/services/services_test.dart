import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/services/ad_config.dart';
import 'package:star_arrow_escape/services/admob_service.dart';
import 'package:star_arrow_escape/services/firebase_analytics_service.dart';
import 'package:star_arrow_escape/services/local_progress_repository.dart';
import 'package:star_arrow_escape/services/revenuecat_service.dart';

class _FakePurchaseService implements IPurchaseService {
  bool _isZenPassActive;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  _FakePurchaseService({bool initialZenPass = false})
    : _isZenPassActive = initialZenPass;

  @override
  bool get isZenPassActive => _isZenPassActive;

  @override
  Stream<bool> get zenPassStream => _controller.stream;

  void setZenPass(bool active) {
    _isZenPassActive = active;
    _controller.add(active);
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> purchaseZenPass() async {
    setZenPass(true);
    return true;
  }

  @override
  Future<bool> restorePurchases() async => _isZenPassActive;

  Future<void> dispose() => _controller.close();
}

class _FakeRewardedAdHandle implements RewardedAdHandle {
  final bool earnReward;
  int showCalls = 0;
  int disposeCalls = 0;

  _FakeRewardedAdHandle({this.earnReward = true});

  @override
  Future<bool> show() async {
    showCalls++;
    return earnReward;
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }
}

class _FakeInterstitialAdHandle implements InterstitialAdHandle {
  int showCalls = 0;
  int disposeCalls = 0;

  @override
  Future<bool> show() async {
    showCalls++;
    return true;
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }
}

class _FakeAdSdkAdapter implements AdSdkAdapter {
  int initializeCalls = 0;
  int rewardedLoadAttempts = 0;
  int interstitialLoadAttempts = 0;
  int rewardedFailuresBeforeSuccess = 0;
  int interstitialFailuresBeforeSuccess = 0;
  bool rewardedEarnResult = true;
  final List<_FakeRewardedAdHandle> createdRewardedHandles = [];
  final List<_FakeInterstitialAdHandle> createdInterstitialHandles = [];

  @override
  Future<void> initializeSdk() async {
    initializeCalls++;
  }

  @override
  Future<RewardedAdHandle?> loadRewardedAd(String adUnitId) async {
    rewardedLoadAttempts++;
    if (rewardedLoadAttempts <= rewardedFailuresBeforeSuccess) {
      return null;
    }
    final handle = _FakeRewardedAdHandle(earnReward: rewardedEarnResult);
    createdRewardedHandles.add(handle);
    return handle;
  }

  @override
  Future<InterstitialAdHandle?> loadInterstitialAd(String adUnitId) async {
    interstitialLoadAttempts++;
    if (interstitialLoadAttempts <= interstitialFailuresBeforeSuccess) {
      return null;
    }
    final handle = _FakeInterstitialAdHandle();
    createdInterstitialHandles.add(handle);
    return handle;
  }

  int get totalInterstitialShows => createdInterstitialHandles.fold<int>(
    0,
    (sum, handle) => sum + handle.showCalls,
  );
}

class _RecordingAnalyticsService implements IAnalyticsService {
  final List<(String, Map<String, Object>)> events = [];

  @override
  void logLevelStart(int levelNumber, String maskId) {
    events.add((
      'level_start',
      {'level_number': levelNumber, 'mask_id': maskId},
    ));
  }

  @override
  void logLevelComplete(int levelNumber, int heartsLeft, int durationSec) {
    events.add((
      'level_complete',
      {
        'level_number': levelNumber,
        'hearts_left': heartsLeft,
        'duration_sec': durationSec,
      },
    ));
  }

  @override
  void logLevelFail(int levelNumber) {
    events.add(('level_fail', {'level_number': levelNumber}));
  }

  @override
  void logRewardedAd(RewardPlacement placement, bool completed) {
    events.add((
      'rewarded_ad_result',
      {'placement': placement.name, 'completed': completed ? 1 : 0},
    ));
  }
}

class _FakeRevenueCatClient implements RevenueCatClient {
  int configureCalls = 0;
  PurchasesConfiguration? lastConfiguration;
  CustomerInfoUpdateListener? listener;
  CustomerInfo customerInfo;
  CustomerInfo restoreResult;
  Offerings offerings;
  bool throwOnGetCustomerInfo = false;
  bool throwOnRestore = false;
  Object? purchaseException;
  CustomerInfo? purchaseResultCustomerInfo;

  _FakeRevenueCatClient({
    required this.customerInfo,
    required this.offerings,
    CustomerInfo? restoreResult,
  }) : restoreResult = restoreResult ?? customerInfo;

  @override
  Future<void> configure(PurchasesConfiguration configuration) async {
    configureCalls++;
    lastConfiguration = configuration;
  }

  @override
  void addCustomerInfoUpdateListener(CustomerInfoUpdateListener listener) {
    this.listener = listener;
  }

  @override
  void removeCustomerInfoUpdateListener(CustomerInfoUpdateListener listener) {
    if (this.listener == listener) {
      this.listener = null;
    }
  }

  @override
  Future<CustomerInfo> getCustomerInfo() async {
    if (throwOnGetCustomerInfo) {
      throw Exception('Offline: unable to reach RevenueCat');
    }
    return customerInfo;
  }

  @override
  Future<Offerings> getOfferings() async => offerings;

  @override
  Future<PurchaseResult> purchasePackage(Package package) async {
    if (purchaseException != null) {
      throw purchaseException!;
    }
    final info = purchaseResultCustomerInfo ?? customerInfo;
    return PurchaseResult(
      info,
      const StoreTransaction(
        'tx_001',
        RevenueCatService.zenPassEntitlementId,
        '2026-12-23T00:00:00Z',
      ),
    );
  }

  @override
  Future<CustomerInfo> restorePurchases() async {
    if (throwOnRestore) {
      throw Exception('Offline: unable to restore');
    }
    return restoreResult;
  }

  void emitCustomerInfoUpdate(CustomerInfo info) {
    customerInfo = info;
    listener?.call(info);
  }
}

CustomerInfo _buildCustomerInfo({required bool zenPassActive}) {
  final activeMap = <String, EntitlementInfo>{};
  final allMap = <String, EntitlementInfo>{};
  if (zenPassActive) {
    const info = EntitlementInfo(
      RevenueCatService.zenPassEntitlementId,
      true,
      false,
      '2026-12-23T00:00:00Z',
      '2026-12-23T00:00:00Z',
      RevenueCatService.zenPassEntitlementId,
      false,
    );
    activeMap[RevenueCatService.zenPassEntitlementId] = info;
    allMap[RevenueCatService.zenPassEntitlementId] = info;
  }

  return CustomerInfo(
    EntitlementInfos(allMap, activeMap),
    const {},
    const [],
    zenPassActive ? const [RevenueCatService.zenPassEntitlementId] : const [],
    const [],
    '2026-01-01T00:00:00Z',
    'user_1',
    const {},
    '2026-12-23T00:00:00Z',
  );
}

Offerings _buildZenPassOfferings() {
  const product = StoreProduct(
    RevenueCatService.zenPassEntitlementId,
    'Remove all interstitial ads forever.',
    'Zen Pass',
    4.99,
    '\$4.99',
    'USD',
  );
  const pkg = Package(
    RevenueCatService.zenPassEntitlementId,
    PackageType.lifetime,
    product,
    PresentedOfferingContext('default', null, null),
  );
  const offering = Offering('default', 'Default offering', {}, [
    pkg,
  ], lifetime: pkg);
  return const Offerings({'default': offering}, current: offering);
}

void main() {
  group('AdConfig', () {
    test('defaults safely to official Google Test Ad Unit IDs in dev mode', () {
      final androidConfig = AdConfig(
        useProdAds: false,
        targetPlatform: TargetPlatform.android,
      );
      expect(androidConfig.rewardedAdUnitId, AdConfig.testAndroidRewardedId);
      expect(
        androidConfig.interstitialAdUnitId,
        AdConfig.testAndroidInterstitialId,
      );
      expect(
        AdConfig.isGoogleTestAdUnitId(androidConfig.rewardedAdUnitId),
        isTrue,
      );

      final iosConfig = AdConfig(
        useProdAds: false,
        targetPlatform: TargetPlatform.iOS,
      );
      expect(iosConfig.rewardedAdUnitId, AdConfig.testIosRewardedId);
      expect(iosConfig.interstitialAdUnitId, AdConfig.testIosInterstitialId);
      expect(
        AdConfig.isGoogleTestAdUnitId(iosConfig.interstitialAdUnitId),
        isTrue,
      );
    });

    test(
      'fromEnvironment defaults to dev mode test IDs when PROD_ADS unset',
      () {
        expect(kUseProdAds, isFalse);
        final config = AdConfig.fromEnvironment(
          targetPlatform: TargetPlatform.android,
        );
        expect(config.useProdAds, isFalse);
        expect(config.rewardedAdUnitId, AdConfig.testAndroidRewardedId);
        expect(config.interstitialAdUnitId, AdConfig.testAndroidInterstitialId);
      },
    );

    test('throws StateError if PROD_ADS=true with any missing or empty ID', () {
      expect(
        () => AdConfig(
          useProdAds: true,
          androidRewardedId: '',
          androidInterstitialId: 'ca-app-pub-1111111111111111/2222222222',
          iosRewardedId: 'ca-app-pub-1111111111111111/3333333333',
          iosInterstitialId: 'ca-app-pub-1111111111111111/4444444444',
        ),
        throwsA(isA<StateError>()),
      );

      expect(
        () => AdConfig(
          useProdAds: true,
          androidRewardedId: 'ca-app-pub-1111111111111111/1111111111',
          androidInterstitialId: '   ',
          iosRewardedId: 'ca-app-pub-1111111111111111/3333333333',
          iosInterstitialId: 'ca-app-pub-1111111111111111/4444444444',
        ),
        throwsA(isA<StateError>()),
      );

      expect(
        () => AdConfig(
          useProdAds: true,
          androidRewardedId: 'ca-app-pub-1111111111111111/1111111111',
          androidInterstitialId: 'ca-app-pub-1111111111111111/2222222222',
          iosRewardedId: '',
          iosInterstitialId: 'ca-app-pub-1111111111111111/4444444444',
        ),
        throwsA(isA<StateError>()),
      );

      expect(
        () => AdConfig(
          useProdAds: true,
          androidRewardedId: 'ca-app-pub-1111111111111111/1111111111',
          androidInterstitialId: 'ca-app-pub-1111111111111111/2222222222',
          iosRewardedId: 'ca-app-pub-1111111111111111/3333333333',
          iosInterstitialId: '',
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('throws StateError if PROD_ADS=true with any Google Test Ad ID', () {
      expect(
        () => AdConfig(
          useProdAds: true,
          androidRewardedId: AdConfig.testAndroidRewardedId,
          androidInterstitialId: 'ca-app-pub-1111111111111111/2222222222',
          iosRewardedId: 'ca-app-pub-1111111111111111/3333333333',
          iosInterstitialId: 'ca-app-pub-1111111111111111/4444444444',
        ),
        throwsA(isA<StateError>()),
      );

      expect(
        () => AdConfig(
          useProdAds: true,
          androidRewardedId: 'ca-app-pub-1111111111111111/1111111111',
          androidInterstitialId: 'ca-app-pub-1111111111111111/2222222222',
          iosRewardedId: 'ca-app-pub-1111111111111111/3333333333',
          iosInterstitialId: AdConfig.testIosInterstitialId,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('accepts valid production IDs when PROD_ADS=true', () {
      final iosProd = AdConfig(
        useProdAds: true,
        androidRewardedId: 'ca-app-pub-1111111111111111/1111111111',
        androidInterstitialId: 'ca-app-pub-1111111111111111/2222222222',
        iosRewardedId: 'ca-app-pub-1111111111111111/3333333333',
        iosInterstitialId: 'ca-app-pub-1111111111111111/4444444444',
        targetPlatform: TargetPlatform.iOS,
      );

      expect(iosProd.useProdAds, isTrue);
      expect(
        iosProd.rewardedAdUnitId,
        'ca-app-pub-1111111111111111/3333333333',
      );
      expect(
        iosProd.interstitialAdUnitId,
        'ca-app-pub-1111111111111111/4444444444',
      );
    });
  });

  group('AdMobService', () {
    late DateTime currentTime;
    late _FakePurchaseService purchases;
    late _FakeAdSdkAdapter adapter;
    late _RecordingAnalyticsService analytics;
    late List<Duration> recordedBackoffDelays;
    late AdMobService adService;

    setUp(() {
      currentTime = DateTime.utc(2026, 12, 23, 10, 0, 0);
      purchases = _FakePurchaseService(initialZenPass: false);
      adapter = _FakeAdSdkAdapter();
      analytics = _RecordingAnalyticsService();
      recordedBackoffDelays = [];
      adService = AdMobService(
        purchaseService: purchases,
        adConfig: AdConfig(
          useProdAds: false,
          targetPlatform: TargetPlatform.android,
        ),
        analyticsService: analytics,
        adapter: adapter,
        now: () => currentTime,
        delay: (duration) async {
          recordedBackoffDelays.add(duration);
        },
      );
    });

    tearDown(() async {
      await adService.dispose();
      await purchases.dispose();
    });

    test('blocks interstitials on levels 1 through 5', () async {
      await adService.initialize();
      await Future<void>.delayed(Duration.zero);

      for (var level = 1; level <= 5; level++) {
        expect(adService.canShowInterstitial(completedLevel: level), isFalse);
        await adService.maybeShowInterstitial(completedLevel: level);
      }

      expect(adapter.totalInterstitialShows, 0);
      expect(adService.canShowInterstitial(completedLevel: 6), isTrue);
    });

    test(
      'enforces both 3-level gap and 90-second cooldown between interstitials',
      () async {
        await adService.initialize();
        await Future<void>.delayed(Duration.zero);

        // Level 6: first eligible interstitial shows immediately.
        await adService.maybeShowInterstitial(completedLevel: 6);
        await Future<void>.delayed(Duration.zero);
        expect(adapter.totalInterstitialShows, 1);

        // Advance time well past 90s, but levels 7 & 8 violate 3-level spacing.
        currentTime = currentTime.add(const Duration(seconds: 120));
        await adService.maybeShowInterstitial(completedLevel: 7);
        await adService.maybeShowInterstitial(completedLevel: 8);
        expect(adapter.totalInterstitialShows, 1);

        // Reset clock to 89s after level 6: level 9 meets 3-level spacing
        // but violates the 90-second cooldown.
        currentTime = DateTime.utc(2026, 12, 23, 10, 1, 29);
        expect(adService.canShowInterstitial(completedLevel: 9), isFalse);
        await adService.maybeShowInterstitial(completedLevel: 9);
        expect(adapter.totalInterstitialShows, 1);

        // At exactly 90s after level 6, level 9 is allowed!
        currentTime = DateTime.utc(2026, 12, 23, 10, 1, 30);
        expect(adService.canShowInterstitial(completedLevel: 9), isTrue);
        await adService.maybeShowInterstitial(completedLevel: 9);
        expect(adapter.totalInterstitialShows, 2);
      },
    );

    test('never shows interstitial when Zen Pass is active', () async {
      purchases.setZenPass(true);
      await adService.initialize();
      await Future<void>.delayed(Duration.zero);

      expect(adapter.interstitialLoadAttempts, 0);
      expect(adService.canShowInterstitial(completedLevel: 6), isFalse);
      await adService.maybeShowInterstitial(completedLevel: 10);
      expect(adapter.totalInterstitialShows, 0);
    });

    test('disposes cached interstitial and blocks future shows when Zen Pass activates mid-session', () async {
      await adService.initialize();
      await Future<void>.delayed(Duration.zero);
      expect(adService.hasLoadedInterstitialAd, isTrue);

      purchases.setZenPass(true);
      await Future<void>.delayed(Duration.zero);

      expect(adService.hasLoadedInterstitialAd, isFalse);
      expect(adapter.createdInterstitialHandles.first.disposeCalls, 1);

      await adService.maybeShowInterstitial(completedLevel: 6);
      expect(adapter.totalInterstitialShows, 0);
    });

    test('retries ad preload with exponential backoff up to max 3 attempts', () async {
      // Fail first 2 attempts, succeed on 3rd.
      adapter.rewardedFailuresBeforeSuccess = 2;
      // Fail all 3 attempts for interstitial.
      adapter.interstitialFailuresBeforeSuccess = 5;

      await adService.initialize();
      await Future<void>.delayed(Duration.zero);

      expect(adapter.rewardedLoadAttempts, 3);
      expect(adService.hasLoadedRewardedAd, isTrue);

      expect(adapter.interstitialLoadAttempts, 3);
      expect(adService.hasLoadedInterstitialAd, isFalse);

      // Each preload failed twice before its 3rd attempt -> delays 2s, 4s each.
      expect(
        recordedBackoffDelays.where((d) => d == const Duration(seconds: 2)),
        hasLength(2),
      );
      expect(
        recordedBackoffDelays.where((d) => d == const Duration(seconds: 4)),
        hasLength(2),
      );
    });

    test(
      'shows rewarded ad, logs analytics result, and preloads next ad',
      () async {
        await adService.initialize();
        await Future<void>.delayed(Duration.zero);

        adapter.rewardedEarnResult = true;
        final earned = await adService.showRewardedAd(
          RewardPlacement.smartHint,
        );
        await Future<void>.delayed(Duration.zero);

        expect(earned, isTrue);
        expect(analytics.events.last.$1, 'rewarded_ad_result');
        expect(analytics.events.last.$2, {
          'placement': 'smartHint',
          'completed': 1,
        });
        expect(adService.hasLoadedRewardedAd, isTrue);
        expect(adapter.rewardedLoadAttempts, 2);
      },
    );
  });

  group('RevenueCatService', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test(
      'gracefully falls back to cached Zen Pass status when offline',
      () async {
        SharedPreferences.setMockInitialValues({
          RevenueCatService.cachedZenPassPrefsKey: true,
        });

        final client = _FakeRevenueCatClient(
          customerInfo: _buildCustomerInfo(zenPassActive: false),
          offerings: _buildZenPassOfferings(),
        )..throwOnGetCustomerInfo = true;

        final service = RevenueCatService(
          client: client,
          androidApiKey: 'goog_test_key',
          targetPlatform: TargetPlatform.android,
        );
        addTearDown(service.dispose);

        await service.initialize();
        expect(service.isConfigured, isTrue);
        expect(service.isZenPassActive, isTrue);

        // Offline restore should also keep cached entitlement without throwing.
        client.throwOnRestore = true;
        final restored = await service.restorePurchases();
        expect(restored, isTrue);
        expect(service.isZenPassActive, isTrue);
      },
    );

    test('purchases Zen Pass, updates stream, persists cache, and restores cleanly', () async {
      final client = _FakeRevenueCatClient(
        customerInfo: _buildCustomerInfo(zenPassActive: false),
        restoreResult: _buildCustomerInfo(zenPassActive: true),
        offerings: _buildZenPassOfferings(),
      )..purchaseResultCustomerInfo = _buildCustomerInfo(zenPassActive: true);

      final service = RevenueCatService(
        client: client,
        androidApiKey: 'goog_test_key',
        targetPlatform: TargetPlatform.android,
      );
      addTearDown(service.dispose);

      final emitted = <bool>[];
      final sub = service.zenPassStream.listen(emitted.add);
      addTearDown(sub.cancel);

      await service.initialize();
      expect(service.isZenPassActive, isFalse);

      final purchased = await service.purchaseZenPass();
      await Future<void>.delayed(Duration.zero);

      expect(purchased, isTrue);
      expect(service.isZenPassActive, isTrue);
      expect(emitted, [true]);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(RevenueCatService.cachedZenPassPrefsKey), isTrue);

      // Simulate a fresh service instance restoring purchases on a new device.
      SharedPreferences.setMockInitialValues({});
      final restoredService = RevenueCatService(
        client: client,
        androidApiKey: 'goog_test_key',
        targetPlatform: TargetPlatform.android,
      );
      addTearDown(restoredService.dispose);

      await restoredService.initialize();
      expect(restoredService.isZenPassActive, isFalse);
      expect(await restoredService.restorePurchases(), isTrue);
      expect(restoredService.isZenPassActive, isTrue);
    });

    test('handles cancelled purchase PlatformException gracefully', () async {
      final client =
          _FakeRevenueCatClient(
              customerInfo: _buildCustomerInfo(zenPassActive: false),
              offerings: _buildZenPassOfferings(),
            )
            ..purchaseException = PlatformException(
              code: '${PurchasesErrorCode.purchaseCancelledError.index}',
              message: 'User cancelled purchase',
            );

      final service = RevenueCatService(
        client: client,
        androidApiKey: 'goog_test_key',
        targetPlatform: TargetPlatform.android,
      );
      addTearDown(service.dispose);

      await service.initialize();
      final purchased = await service.purchaseZenPass();
      expect(purchased, isFalse);
      expect(service.isZenPassActive, isFalse);
    });
  });

  group('FirebaseAnalyticsService', () {
    test('logs all required events with Firebase-safe parameters', () async {
      final recorded = <Map<String, Object>>[];
      final analytics = FirebaseAnalyticsService(
        customLogger: (name, params) async {
          recorded.add({'name': name, 'parameters': params});
        },
      );

      analytics.logLevelStart(4, 'orion');
      analytics.logLevelComplete(4, 2, 47);
      analytics.logLevelFail(5);
      analytics.logRewardedAd(RewardPlacement.restoreHearts, true);
      analytics.logRewardedAd(RewardPlacement.starBreak, false);
      await Future<void>.delayed(Duration.zero);

      expect(recorded, [
        {
          'name': 'level_start',
          'parameters': {'level_number': 4, 'mask_id': 'orion'},
        },
        {
          'name': 'level_complete',
          'parameters': {
            'level_number': 4,
            'hearts_left': 2,
            'duration_sec': 47,
          },
        },
        {
          'name': 'level_fail',
          'parameters': {'level_number': 5},
        },
        {
          'name': 'rewarded_ad_result',
          'parameters': {'placement': 'restoreHearts', 'completed': 1},
        },
        {
          'name': 'rewarded_ad_result',
          'parameters': {'placement': 'starBreak', 'completed': 0},
        },
      ]);
    });

    test('swallows errors safely when backend analytics throws', () async {
      final analytics = FirebaseAnalyticsService(
        customLogger: (_, _) async => throw StateError('Firebase not ready'),
      );

      expect(() => analytics.logLevelStart(1, 'cassiopeia'), returnsNormally);
      await Future<void>.delayed(Duration.zero);
    });
  });

  group('LocalProgressRepository', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test(
      'persists highest unlocked level monotonically and unlocked mask IDs',
      () async {
        final repo = LocalProgressRepository();

        expect(await repo.getHighestUnlockedLevel(), 1);
        await repo.saveHighestUnlockedLevel(7);
        expect(await repo.getHighestUnlockedLevel(), 7);

        // Replaying an earlier level must not regress highest unlocked level.
        await repo.saveHighestUnlockedLevel(3);
        expect(await repo.getHighestUnlockedLevel(), 7);

        expect(await repo.getUnlockedMaskIds(), isEmpty);
        await repo.unlockMaskId('orion');
        await repo.unlockMaskId('lyra');
        await repo.unlockMaskId('orion');
        await repo.unlockMaskId('   ');
        expect(await repo.getUnlockedMaskIds(), {'orion', 'lyra'});
      },
    );

    test('calculates daily streak across consecutive and missed days', () async {
      var today = DateTime(2026, 5, 10, 14, 30);
      final repo = LocalProgressRepository(now: () => today);

      // Empty history -> streak 0.
      expect(await repo.getDailyStreak(), 0);

      // 3 consecutive days ending today (May 8, 9, 10).
      await repo.markDailyCompleted('2026-05-08');
      await repo.markDailyCompleted('2026-05-09');
      await repo.markDailyCompleted('2026-05-10T09:15:00Z');
      // Duplicate mark on same day should not double count.
      await repo.markDailyCompleted('2026-05-10');
      expect(await repo.getDailyStreak(), 3);

      // Next day (May 11) before completing today's puzzle: streak still 3
      // because yesterday (May 10) was completed.
      today = DateTime(2026, 5, 11, 8, 0);
      expect(await repo.getDailyStreak(), 3);

      // Skip May 11 -> on May 12, both today and yesterday are missed -> 0!
      today = DateTime(2026, 5, 12, 8, 0);
      expect(await repo.getDailyStreak(), 0);

      // Complete May 12 -> fresh streak of 1 (gap on May 11 blocks older days).
      await repo.markDailyCompleted('2026-05-12');
      expect(await repo.getDailyStreak(), 1);

      // Complete May 13 -> streak grows to 2.
      today = DateTime(2026, 5, 13, 21, 0);
      await repo.markDailyCompleted('2026-05-13');
      expect(await repo.getDailyStreak(), 2);
    });

    test(
      'calculates streak accurately across year and leap-year boundaries',
      () async {
        // Year boundary: Dec 30, Dec 31 -> Jan 1
        var today = DateTime(2027, 1, 1, 12, 0);
        final repo = LocalProgressRepository(now: () => today);

        await repo.markDailyCompleted('2026-12-30');
        await repo.markDailyCompleted('2026-12-31');
        await repo.markDailyCompleted('2027-01-01');
        expect(await repo.getDailyStreak(), 3);

        // Leap year boundary: Feb 28, Feb 29, Mar 1, 2028
        today = DateTime(2028, 3, 1, 12, 0);
        await repo.markDailyCompleted('2028-02-28');
        await repo.markDailyCompleted('2028-02-29');
        await repo.markDailyCompleted('2028-03-01');
        expect(await repo.getDailyStreak(), 3);
      },
    );

    test('rejects invalid ISO dates in markDailyCompleted', () async {
      final repo = LocalProgressRepository();

      await expectLater(
        () => repo.markDailyCompleted('2026-02-30'),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        () => repo.markDailyCompleted('not-a-date'),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
