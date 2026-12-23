import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';

/// Function signature for logging an analytics event (used for DI & testing).
typedef AnalyticsEventLogger = Future<void> Function(
  String name,
  Map<String, Object> parameters,
);

/// Firebase Analytics implementation of [IAnalyticsService].
///
/// Logs `level_start`, `level_complete`, `level_fail`, and `rewarded_ad_result`
/// using Firebase-safe parameter types (`String` and `num` only) and fails
/// silently if Firebase is not initialized (e.g. offline/dev tests).
class FirebaseAnalyticsService implements IAnalyticsService {
  static const String eventLevelStart = 'level_start';
  static const String eventLevelComplete = 'level_complete';
  static const String eventLevelFail = 'level_fail';
  static const String eventRewardedAdResult = 'rewarded_ad_result';

  final FirebaseAnalytics? _analytics;
  final AnalyticsEventLogger? _customLogger;

  const FirebaseAnalyticsService({this._analytics, this._customLogger});

  @override
  void logLevelStart(int levelNumber, String maskId) {
    _dispatch(eventLevelStart, <String, Object>{
      'level_number': levelNumber,
      'mask_id': maskId,
    });
  }

  @override
  void logLevelComplete(int levelNumber, int heartsLeft, int durationSec) {
    _dispatch(eventLevelComplete, <String, Object>{
      'level_number': levelNumber,
      'hearts_left': heartsLeft,
      'duration_sec': durationSec,
    });
  }

  @override
  void logLevelFail(int levelNumber) {
    _dispatch(eventLevelFail, <String, Object>{'level_number': levelNumber});
  }

  @override
  void logRewardedAd(RewardPlacement placement, bool completed) {
    _dispatch(eventRewardedAdResult, <String, Object>{
      'placement': placement.name,
      // Firebase Analytics restricts parameter values to String or num.
      'completed': completed ? 1 : 0,
    });
  }

  void _dispatch(String name, Map<String, Object> parameters) {
    unawaited(_logSafely(name, parameters));
  }

  Future<void> _logSafely(String name, Map<String, Object> parameters) async {
    try {
      final customLogger = _customLogger;
      if (customLogger != null) {
        await customLogger(name, parameters);
        return;
      }

      final analytics = _analytics ?? FirebaseAnalytics.instance;
      await analytics.logEvent(name: name, parameters: parameters);
    } catch (error) {
      debugPrint('FirebaseAnalyticsService: failed to log $name: $error');
    }
  }
}
