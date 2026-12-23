import 'package:flutter/foundation.dart';

/// Build-time flag enabling production AdMob unit IDs.
/// Pass `--dart-define=PROD_ADS=true` together with all 4 `ADMOB_*` defines
/// for store release builds.
const bool kUseProdAds = bool.fromEnvironment('PROD_ADS', defaultValue: false);

const String kProdAndroidRewardedAdUnitId = String.fromEnvironment(
  'ADMOB_ANDROID_RV',
);
const String kProdAndroidInterstitialAdUnitId = String.fromEnvironment(
  'ADMOB_ANDROID_INT',
);
const String kProdIosRewardedAdUnitId = String.fromEnvironment('ADMOB_IOS_RV');
const String kProdIosInterstitialAdUnitId = String.fromEnvironment(
  'ADMOB_IOS_INT',
);

/// AdMob unit ID configuration with compile-time environment loading and
/// strict production safety guards.
///
/// Banner ads are intentionally omitted from this app (Zen dark-mode UX).
class AdConfig {
  /// Google's official sample publisher prefix used for all AdMob test IDs.
  static const String googleTestPublisherPrefix = 'ca-app-pub-3940256099942544';

  /// Official Google AdMob test unit IDs (safe fallback for debug/dev builds).
  static const String testAndroidRewardedId =
      'ca-app-pub-3940256099942544/5224354917';
  static const String testAndroidInterstitialId =
      'ca-app-pub-3940256099942544/1033173712';
  static const String testIosRewardedId =
      'ca-app-pub-3940256099942544/1712485313';
  static const String testIosInterstitialId =
      'ca-app-pub-3940256099942544/4411468910';

  final bool useProdAds;
  final String androidRewardedId;
  final String androidInterstitialId;
  final String iosRewardedId;
  final String iosInterstitialId;
  final TargetPlatform? _targetPlatformOverride;

  AdConfig._({
    required this.useProdAds,
    required this.androidRewardedId,
    required this.androidInterstitialId,
    required this.iosRewardedId,
    required this.iosInterstitialId,
    TargetPlatform? targetPlatform,
  }) : _targetPlatformOverride = targetPlatform;

  /// Creates an [AdConfig] from explicit values (useful for dependency
  /// injection and unit testing).
  ///
  /// Throws a [StateError] when [useProdAds] is `true` and any production
  /// Ad Unit ID is empty or matches Google's official test publisher ID.
  factory AdConfig({
    required bool useProdAds,
    String androidRewardedId = '',
    String androidInterstitialId = '',
    String iosRewardedId = '',
    String iosInterstitialId = '',
    TargetPlatform? targetPlatform,
  }) {
    if (useProdAds) {
      final resolvedAndroidRv = _validateProdId(
        'ADMOB_ANDROID_RV',
        androidRewardedId,
      );
      final resolvedAndroidInt = _validateProdId(
        'ADMOB_ANDROID_INT',
        androidInterstitialId,
      );
      final resolvedIosRv = _validateProdId('ADMOB_IOS_RV', iosRewardedId);
      final resolvedIosInt = _validateProdId(
        'ADMOB_IOS_INT',
        iosInterstitialId,
      );

      return AdConfig._(
        useProdAds: true,
        androidRewardedId: resolvedAndroidRv,
        androidInterstitialId: resolvedAndroidInt,
        iosRewardedId: resolvedIosRv,
        iosInterstitialId: resolvedIosInt,
        targetPlatform: targetPlatform,
      );
    }

    return AdConfig._(
      useProdAds: false,
      androidRewardedId: testAndroidRewardedId,
      androidInterstitialId: testAndroidInterstitialId,
      iosRewardedId: testIosRewardedId,
      iosInterstitialId: testIosInterstitialId,
      targetPlatform: targetPlatform,
    );
  }

  /// Creates an [AdConfig] directly from compile-time `--dart-define` values.
  factory AdConfig.fromEnvironment({TargetPlatform? targetPlatform}) {
    return AdConfig(
      useProdAds: kUseProdAds,
      androidRewardedId: kProdAndroidRewardedAdUnitId,
      androidInterstitialId: kProdAndroidInterstitialAdUnitId,
      iosRewardedId: kProdIosRewardedAdUnitId,
      iosInterstitialId: kProdIosInterstitialAdUnitId,
      targetPlatform: targetPlatform,
    );
  }

  /// Returns `true` if [adUnitId] belongs to Google's official test publisher.
  static bool isGoogleTestAdUnitId(String adUnitId) {
    return adUnitId.trim().contains(googleTestPublisherPrefix);
  }

  static String _validateProdId(String name, String rawId) {
    final trimmed = rawId.trim();
    if (trimmed.isEmpty) {
      throw StateError(
        'PROD_ADS=true requires a non-empty Ad Unit ID for $name.',
      );
    }
    if (isGoogleTestAdUnitId(trimmed)) {
      throw StateError(
        'PROD_ADS=true cannot ship Google Test Ad Unit ID for $name ($trimmed).',
      );
    }
    return trimmed;
  }

  TargetPlatform get _platform =>
      _targetPlatformOverride ?? defaultTargetPlatform;

  /// Platform-appropriate Rewarded Ad Unit ID.
  String get rewardedAdUnitId {
    return _platform == TargetPlatform.iOS ? iosRewardedId : androidRewardedId;
  }

  /// Platform-appropriate Interstitial Ad Unit ID.
  String get interstitialAdUnitId {
    return _platform == TargetPlatform.iOS
        ? iosInterstitialId
        : androidInterstitialId;
  }
}
