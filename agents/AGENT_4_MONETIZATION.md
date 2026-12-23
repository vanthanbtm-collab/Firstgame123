# Mission Brief — Agent 4: AdMob, RevenueCat IAP, Analytics & Offline Save

Read `CLAUDE.md` and `lib/contracts/game_contracts.dart` first.

## Your Exclusive Workspace
- Write ONLY inside: `lib/services/` and `test/services/`
- Implement `IAdService`, `IPurchaseService`, `IAnalyticsService`, and `IProgressRepository` from `lib/contracts/game_contracts.dart`.
- NEVER edit `pubspec.yaml`, `lib/contracts/`, or `lib/main.dart`.

## Deliverables to Build Autonomously
1. `lib/services/ad_config.dart`:
   - Reads `const bool kUseProdAds = bool.fromEnvironment('PROD_ADS', defaultValue: false);`
   - Reads prod IDs via `String.fromEnvironment('ADMOB_ANDROID_RV')`, etc.
   - Defaults safely to official Google AdMob Test Unit IDs in debug/dev mode.
   - Throws `StateError` if `kUseProdAds == true` and any prod Ad Unit ID is empty or matches a Google Test ID.
2. `lib/services/admob_service.dart`: Implements `IAdService`:
   - Preloads RewardedAd and InterstitialAd cleanly with exponential backoff retry (max 3 attempts).
   - **Strict Interstitial Cap**: Never shows before `completedLevel >= 6`, never shows if `purchaseService.isZenPassActive == true`, requires at least `3` levels since last interstitial AND `>= 90 seconds` cooldown.
   - Never loads or renders Banner ads.
3. `lib/services/revenuecat_service.dart`: Implements `IPurchaseService` wrapping `purchases_flutter` for `zen_pass_remove_ads` entitlement, with clean `restorePurchases()` and graceful offline fallback.
4. `lib/services/firebase_analytics_service.dart`: Implements `IAnalyticsService` logging `level_start`, `level_complete`, `level_fail`, and `rewarded_ad_result`.
5. `lib/services/local_progress_repository.dart`: Implements `IProgressRepository` using `shared_preferences` (highest level, unlocked masks set, daily completion ISO dates, streak calculator).
6. `test/services/services_test.dart`: Unit tests verifying:
   - Interstitial frequency cap (levels 1–5 blocked, <90s cooldown blocked, Zen Pass active blocked).
   - `ad_config.dart` throws if `PROD_ADS=true` with missing/test IDs.
   - `LocalProgressRepository` streak calculation across consecutive and missed days.

## Exit Condition
Run `dart format lib/services test/services && dart analyze lib/services test/services && flutter test test/services`.
Commit when 100% green:
`git add lib/services test/services && git commit -m "feat(services): admob guard, revenuecat zen pass, analytics and local save"`
