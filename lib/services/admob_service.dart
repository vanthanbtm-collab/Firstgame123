import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/services/ad_config.dart';

/// Handle representing a preloaded rewarded ad that can be shown once.
abstract interface class RewardedAdHandle {
  /// Shows the ad and resolves to `true` only if the user earned the reward.
  Future<bool> show();

  /// Releases native ad resources.
  Future<void> dispose();
}

/// Handle representing a preloaded interstitial ad that can be shown once.
abstract interface class InterstitialAdHandle {
  /// Shows the ad and resolves to `true` if full-screen content was shown.
  Future<bool> show();

  /// Releases native ad resources.
  Future<void> dispose();
}

/// Thin SDK adapter isolating `google_mobile_ads` static/platform calls
/// so [AdMobService] can be thoroughly unit-tested without native channels.
///
/// Intentionally exposes only Rewarded and Interstitial APIs (never Banners).
abstract interface class AdSdkAdapter {
  Future<void> initializeSdk();
  Future<RewardedAdHandle?> loadRewardedAd(String adUnitId);
  Future<InterstitialAdHandle?> loadInterstitialAd(String adUnitId);
}

/// Production [AdSdkAdapter] backed by `google_mobile_ads`.
class GoogleMobileAdsAdapter implements AdSdkAdapter {
  const GoogleMobileAdsAdapter();

  @override
  Future<void> initializeSdk() async {
    await MobileAds.instance.initialize();
  }

  @override
  Future<RewardedAdHandle?> loadRewardedAd(String adUnitId) {
    final completer = Completer<RewardedAdHandle?>();
    RewardedAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          if (!completer.isCompleted) {
            completer.complete(_GoogleRewardedAdHandle(ad));
          }
        },
        onAdFailedToLoad: (_) {
          if (!completer.isCompleted) {
            completer.complete(null);
          }
        },
      ),
    );
    return completer.future;
  }

  @override
  Future<InterstitialAdHandle?> loadInterstitialAd(String adUnitId) {
    final completer = Completer<InterstitialAdHandle?>();
    InterstitialAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          if (!completer.isCompleted) {
            completer.complete(_GoogleInterstitialAdHandle(ad));
          }
        },
        onAdFailedToLoad: (_) {
          if (!completer.isCompleted) {
            completer.complete(null);
          }
        },
      ),
    );
    return completer.future;
  }
}

class _GoogleRewardedAdHandle implements RewardedAdHandle {
  final RewardedAd _ad;

  _GoogleRewardedAdHandle(this._ad);

  @override
  Future<bool> show() {
    final completer = Completer<bool>();
    var earnedReward = false;

    _ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdDismissedFullScreenContent: (ad) {
        unawaited(ad.dispose());
        if (!completer.isCompleted) {
          completer.complete(earnedReward);
        }
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        unawaited(ad.dispose());
        if (!completer.isCompleted) {
          completer.complete(false);
        }
      },
    );

    unawaited(
      _ad
          .show(
            onUserEarnedReward: (_, _) {
              earnedReward = true;
            },
          )
          .catchError((Object _) {
            if (!completer.isCompleted) {
              completer.complete(false);
            }
          }),
    );

    return completer.future;
  }

  @override
  Future<void> dispose() => _ad.dispose();
}

class _GoogleInterstitialAdHandle implements InterstitialAdHandle {
  final InterstitialAd _ad;

  _GoogleInterstitialAdHandle(this._ad);

  @override
  Future<bool> show() {
    final completer = Completer<bool>();
    var didShow = false;

    _ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdShowedFullScreenContent: (_) {
        didShow = true;
      },
      onAdDismissedFullScreenContent: (ad) {
        unawaited(ad.dispose());
        if (!completer.isCompleted) {
          completer.complete(true);
        }
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        unawaited(ad.dispose());
        if (!completer.isCompleted) {
          completer.complete(didShow);
        }
      },
    );

    unawaited(
      _ad.show().catchError((Object _) {
        if (!completer.isCompleted) {
          completer.complete(false);
        }
      }),
    );

    return completer.future;
  }

  @override
  Future<void> dispose() => _ad.dispose();
}

/// AdMob implementation of [IAdService] with:
/// - Preloading + exponential backoff retry (max 3 attempts) for Rewarded and
///   Interstitial ads.
/// - Strict player-friendly interstitial frequency caps:
///   - Never shown before level 6 (`completedLevel >= 6`).
///   - Never shown when Zen Pass (`IPurchaseService.isZenPassActive`) is active.
///   - Requires at least 3 levels since the previous interstitial AND a
///     minimum 90-second cooldown.
/// - Zero Banner ads.
class AdMobService implements IAdService {
  static const int minInterstitialLevel = 6;
  static const int minLevelsBetweenInterstitials = 3;
  static const Duration interstitialCooldown = Duration(seconds: 90);
  static const int maxLoadAttempts = 3;
  static const Duration defaultRetryBaseDelay = Duration(seconds: 2);

  final AdConfig _adConfig;
  final IPurchaseService _purchaseService;
  final IAnalyticsService? _analyticsService;
  final AdSdkAdapter _adapter;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _delay;
  final Duration _retryBaseDelay;

  bool _isInitialized = false;
  bool _isDisposed = false;
  RewardedAdHandle? _rewardedAd;
  InterstitialAdHandle? _interstitialAd;
  Future<void>? _rewardedLoadInFlight;
  Future<void>? _interstitialLoadInFlight;
  int? _lastInterstitialLevel;
  DateTime? _lastInterstitialShownAt;
  StreamSubscription<bool>? _zenPassSubscription;

  AdMobService({
    required this._purchaseService,
    AdConfig? adConfig,
    this._analyticsService,
    AdSdkAdapter? adapter,
    DateTime Function()? now,
    Future<void> Function(Duration)? delay,
    this._retryBaseDelay = defaultRetryBaseDelay,
  }) : _adConfig = adConfig ?? AdConfig.fromEnvironment(),
       _adapter = adapter ?? const GoogleMobileAdsAdapter(),
       _now = now ?? DateTime.now,
       _delay = delay ?? Future<void>.delayed;

  @override
  bool get isInitialized => _isInitialized;

  /// Exposed for diagnostics/testing.
  bool get hasLoadedRewardedAd => _rewardedAd != null;

  /// Exposed for diagnostics/testing.
  bool get hasLoadedInterstitialAd => _interstitialAd != null;

  @override
  Future<void> initialize() async {
    if (_isInitialized || _isDisposed) {
      return;
    }

    try {
      await _adapter.initializeSdk();
      _isInitialized = true;
    } catch (error) {
      debugPrint('AdMobService: SDK initialization failed: $error');
      return;
    }

    _zenPassSubscription = _purchaseService.zenPassStream.listen((isActive) {
      if (isActive) {
        final ad = _interstitialAd;
        _interstitialAd = null;
        if (ad != null) {
          unawaited(ad.dispose());
        }
      }
    });

    unawaited(_preloadRewardedAd());
    if (!_purchaseService.isZenPassActive) {
      unawaited(_preloadInterstitialAd());
    }
  }

  /// Evaluates all interstitial cap rules without mutating state.
  bool canShowInterstitial({required int completedLevel}) {
    if (!_isInitialized || _isDisposed) {
      return false;
    }
    if (_purchaseService.isZenPassActive) {
      return false;
    }
    if (completedLevel < minInterstitialLevel) {
      return false;
    }
    final lastLevel = _lastInterstitialLevel;
    if (lastLevel != null &&
        (completedLevel - lastLevel) < minLevelsBetweenInterstitials) {
      return false;
    }
    final lastShownAt = _lastInterstitialShownAt;
    if (lastShownAt != null &&
        _now().difference(lastShownAt) < interstitialCooldown) {
      return false;
    }
    return true;
  }

  @override
  Future<bool> showRewardedAd(RewardPlacement placement) async {
    if (!_isInitialized || _isDisposed) {
      _analyticsService?.logRewardedAd(placement, false);
      return false;
    }

    if (_rewardedAd == null) {
      await _preloadRewardedAd();
    }

    final ad = _rewardedAd;
    _rewardedAd = null;
    if (ad == null) {
      _analyticsService?.logRewardedAd(placement, false);
      return false;
    }

    bool earned = false;
    try {
      earned = await ad.show();
    } catch (error) {
      debugPrint('AdMobService: failed to show rewarded ad: $error');
      earned = false;
    }

    _analyticsService?.logRewardedAd(placement, earned);

    if (!_isDisposed) {
      unawaited(_preloadRewardedAd());
    }
    return earned;
  }

  @override
  Future<void> maybeShowInterstitial({required int completedLevel}) async {
    if (_purchaseService.isZenPassActive) {
      final cached = _interstitialAd;
      _interstitialAd = null;
      if (cached != null) {
        await cached.dispose();
      }
      return;
    }

    if (!canShowInterstitial(completedLevel: completedLevel)) {
      return;
    }

    final ad = _interstitialAd;
    if (ad == null) {
      unawaited(_preloadInterstitialAd());
      return;
    }

    _interstitialAd = null;
    var shown = false;
    try {
      shown = await ad.show();
    } catch (error) {
      debugPrint('AdMobService: failed to show interstitial ad: $error');
      shown = false;
    }

    if (shown) {
      _lastInterstitialLevel = completedLevel;
      _lastInterstitialShownAt = _now();
    }

    if (!_isDisposed && !_purchaseService.isZenPassActive) {
      unawaited(_preloadInterstitialAd());
    }
  }

  Future<void> _preloadRewardedAd() {
    if (!_isInitialized || _isDisposed || _rewardedAd != null) {
      return Future<void>.value();
    }
    final existing = _rewardedLoadInFlight;
    if (existing != null) {
      return existing;
    }

    final future =
        _loadWithExponentialBackoff<RewardedAdHandle>(
          loadFn: () => _adapter.loadRewardedAd(_adConfig.rewardedAdUnitId),
          onLoaded: (ad) {
            if (_isDisposed) {
              unawaited(ad.dispose());
              return;
            }
            _rewardedAd = ad;
          },
          shouldContinue: () => !_isDisposed && _rewardedAd == null,
        ).whenComplete(() {
          _rewardedLoadInFlight = null;
        });

    _rewardedLoadInFlight = future;
    return future;
  }

  Future<void> _preloadInterstitialAd() {
    if (!_isInitialized ||
        _isDisposed ||
        _interstitialAd != null ||
        _purchaseService.isZenPassActive) {
      return Future<void>.value();
    }
    final existing = _interstitialLoadInFlight;
    if (existing != null) {
      return existing;
    }

    final future =
        _loadWithExponentialBackoff<InterstitialAdHandle>(
          loadFn: () =>
              _adapter.loadInterstitialAd(_adConfig.interstitialAdUnitId),
          onLoaded: (ad) {
            if (_isDisposed || _purchaseService.isZenPassActive) {
              unawaited(ad.dispose());
              return;
            }
            _interstitialAd = ad;
          },
          shouldContinue: () =>
              !_isDisposed &&
              _interstitialAd == null &&
              !_purchaseService.isZenPassActive,
        ).whenComplete(() {
          _interstitialLoadInFlight = null;
        });

    _interstitialLoadInFlight = future;
    return future;
  }

  /// Attempts to load an ad up to [maxLoadAttempts] times using exponential
  /// backoff between failed attempts: `baseDelay * 2^(attempt - 1)`.
  Future<void> _loadWithExponentialBackoff<T>({
    required Future<T?> Function() loadFn,
    required void Function(T ad) onLoaded,
    required bool Function() shouldContinue,
  }) async {
    for (var attempt = 1; attempt <= maxLoadAttempts; attempt++) {
      if (!shouldContinue()) {
        return;
      }

      T? loaded;
      try {
        loaded = await loadFn();
      } catch (error) {
        debugPrint(
          'AdMobService: ad load attempt $attempt/$maxLoadAttempts threw: $error',
        );
        loaded = null;
      }

      if (loaded != null) {
        onLoaded(loaded);
        return;
      }

      if (attempt < maxLoadAttempts && shouldContinue()) {
        final backoffMultiplier = 1 << (attempt - 1);
        final waitDuration = Duration(
          microseconds: _retryBaseDelay.inMicroseconds * backoffMultiplier,
        );
        await _delay(waitDuration);
      }
    }
  }

  /// Releases subscriptions and any preloaded ads.
  Future<void> dispose() async {
    _isDisposed = true;
    await _zenPassSubscription?.cancel();
    _zenPassSubscription = null;

    final rewarded = _rewardedAd;
    _rewardedAd = null;
    if (rewarded != null) {
      await rewarded.dispose();
    }

    final interstitial = _interstitialAd;
    _interstitialAd = null;
    if (interstitial != null) {
      await interstitial.dispose();
    }
  }
}
