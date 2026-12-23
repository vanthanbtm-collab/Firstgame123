import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';

const String kRevenueCatAndroidApiKey = String.fromEnvironment(
  'REVENUECAT_ANDROID_KEY',
);
const String kRevenueCatIosApiKey = String.fromEnvironment(
  'REVENUECAT_IOS_KEY',
);

/// Thin client interface over `purchases_flutter`'s static [Purchases] API
/// so [RevenueCatService] can be cleanly unit-tested and offline-verified.
abstract interface class RevenueCatClient {
  Future<void> configure(PurchasesConfiguration configuration);
  void addCustomerInfoUpdateListener(CustomerInfoUpdateListener listener);
  void removeCustomerInfoUpdateListener(CustomerInfoUpdateListener listener);
  Future<CustomerInfo> getCustomerInfo();
  Future<Offerings> getOfferings();
  Future<PurchaseResult> purchasePackage(Package package);
  Future<CustomerInfo> restorePurchases();
}

/// Default production [RevenueCatClient] delegating to `purchases_flutter`.
class PurchasesSdkClient implements RevenueCatClient {
  const PurchasesSdkClient();

  @override
  Future<void> configure(PurchasesConfiguration configuration) =>
      Purchases.configure(configuration);

  @override
  void addCustomerInfoUpdateListener(CustomerInfoUpdateListener listener) =>
      Purchases.addCustomerInfoUpdateListener(listener);

  @override
  void removeCustomerInfoUpdateListener(CustomerInfoUpdateListener listener) =>
      Purchases.removeCustomerInfoUpdateListener(listener);

  @override
  Future<CustomerInfo> getCustomerInfo() => Purchases.getCustomerInfo();

  @override
  Future<Offerings> getOfferings() => Purchases.getOfferings();

  @override
  Future<PurchaseResult> purchasePackage(Package package) =>
      Purchases.purchase(PurchaseParams.package(package));

  @override
  Future<CustomerInfo> restorePurchases() => Purchases.restorePurchases();
}

/// RevenueCat implementation of [IPurchaseService] for the
/// `zen_pass_remove_ads` entitlement, with offline local cache fallback.
class RevenueCatService implements IPurchaseService {
  static const String zenPassEntitlementId = 'zen_pass_remove_ads';
  static const String cachedZenPassPrefsKey = 'starpath_zen_pass_active';

  final RevenueCatClient _client;
  final Future<SharedPreferences> Function() _prefsProvider;
  final String _androidApiKey;
  final String _iosApiKey;
  final TargetPlatform? _targetPlatformOverride;

  final StreamController<bool> _zenPassController =
      StreamController<bool>.broadcast();

  bool _isZenPassActive = false;
  bool _isConfigured = false;
  bool _isDisposed = false;
  SharedPreferences? _prefs;

  RevenueCatService({
    RevenueCatClient? client,
    Future<SharedPreferences> Function()? prefsProvider,
    this._androidApiKey = kRevenueCatAndroidApiKey,
    this._iosApiKey = kRevenueCatIosApiKey,
    TargetPlatform? targetPlatform,
  }) : _client = client ?? const PurchasesSdkClient(),
       _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
       _targetPlatformOverride = targetPlatform;

  @override
  bool get isZenPassActive => _isZenPassActive;

  @override
  Stream<bool> get zenPassStream => _zenPassController.stream;

  /// Whether the underlying RevenueCat SDK has been configured.
  bool get isConfigured => _isConfigured;

  TargetPlatform get _platform =>
      _targetPlatformOverride ?? defaultTargetPlatform;

  String get _resolvedApiKey {
    return _platform == TargetPlatform.iOS
        ? _iosApiKey.trim()
        : _androidApiKey.trim();
  }

  @override
  Future<void> initialize() async {
    if (_isDisposed) {
      return;
    }

    // 1. Hydrate cached entitlement immediately so offline sessions retain
    //    Zen Pass status even when store/network calls cannot complete.
    await _loadCachedStatus();

    // 2. Configure RevenueCat SDK if an API key is provided.
    final apiKey = _resolvedApiKey;
    if (apiKey.isEmpty) {
      debugPrint(
        'RevenueCatService: API key not configured; running in offline fallback mode.',
      );
      return;
    }

    if (!_isConfigured) {
      try {
        await _client.configure(PurchasesConfiguration(apiKey));
        _client.addCustomerInfoUpdateListener(_handleCustomerInfoUpdate);
        _isConfigured = true;
      } catch (error) {
        debugPrint(
          'RevenueCatService: SDK configure failed (offline fallback active): $error',
        );
        return;
      }
    }

    // 3. Refresh entitlement state from RevenueCat, falling back gracefully
    //    to the cached state if offline.
    try {
      final customerInfo = await _client.getCustomerInfo();
      await _applyCustomerInfo(customerInfo);
    } catch (error) {
      debugPrint(
        'RevenueCatService: getCustomerInfo failed; keeping cached state ($_isZenPassActive): $error',
      );
    }
  }

  @override
  Future<bool> purchaseZenPass() async {
    if (_isZenPassActive) {
      return true;
    }
    if (!_isConfigured || _isDisposed) {
      return false;
    }

    try {
      final offerings = await _client.getOfferings();
      final package = _selectZenPassPackage(offerings);
      if (package == null) {
        debugPrint(
          'RevenueCatService: no Zen Pass package found in offerings.',
        );
        return false;
      }

      final result = await _client.purchasePackage(package);
      await _applyCustomerInfo(result.customerInfo);
      return _isZenPassActive;
    } on PlatformException catch (error) {
      final errorCode = PurchasesErrorHelper.getErrorCode(error);
      if (errorCode == PurchasesErrorCode.purchaseCancelledError) {
        return false;
      }
      debugPrint('RevenueCatService: purchase failed ($errorCode): $error');
      return _isZenPassActive;
    } catch (error) {
      debugPrint('RevenueCatService: unexpected purchase error: $error');
      return _isZenPassActive;
    }
  }

  @override
  Future<bool> restorePurchases() async {
    if (_isDisposed) {
      return _isZenPassActive;
    }
    if (!_isConfigured) {
      await _loadCachedStatus();
      return _isZenPassActive;
    }

    try {
      final customerInfo = await _client.restorePurchases();
      await _applyCustomerInfo(customerInfo);
      return _isZenPassActive;
    } catch (error) {
      debugPrint(
        'RevenueCatService: restorePurchases failed (keeping cached $_isZenPassActive): $error',
      );
      return _isZenPassActive;
    }
  }

  Package? _selectZenPassPackage(Offerings offerings) {
    final current = offerings.current;
    if (current == null) {
      return null;
    }

    for (final pkg in current.availablePackages) {
      if (pkg.identifier == zenPassEntitlementId ||
          pkg.storeProduct.identifier == zenPassEntitlementId) {
        return pkg;
      }
    }

    if (current.lifetime != null) {
      return current.lifetime;
    }

    return current.availablePackages.isNotEmpty
        ? current.availablePackages.first
        : null;
  }

  void _handleCustomerInfoUpdate(CustomerInfo customerInfo) {
    if (_isDisposed) {
      return;
    }
    unawaited(_applyCustomerInfo(customerInfo));
  }

  Future<void> _applyCustomerInfo(CustomerInfo customerInfo) async {
    final active = customerInfo.entitlements.active.containsKey(
      zenPassEntitlementId,
    );
    await _setZenPassActive(active, persist: true);
  }

  Future<void> _loadCachedStatus() async {
    try {
      final prefs = _prefs ??= await _prefsProvider();
      final cached = prefs.getBool(cachedZenPassPrefsKey) ?? false;
      await _setZenPassActive(cached, persist: false);
    } catch (error) {
      debugPrint('RevenueCatService: failed to read cache: $error');
    }
  }

  Future<void> _setZenPassActive(bool value, {required bool persist}) async {
    final changed = _isZenPassActive != value;
    _isZenPassActive = value;

    if (persist) {
      try {
        final prefs = _prefs ??= await _prefsProvider();
        await prefs.setBool(cachedZenPassPrefsKey, value);
      } catch (error) {
        debugPrint('RevenueCatService: failed to persist cache: $error');
      }
    }

    if (changed && !_isDisposed && !_zenPassController.isClosed) {
      _zenPassController.add(value);
    }
  }

  /// Cleans up listeners and closes the entitlement stream.
  Future<void> dispose() async {
    _isDisposed = true;
    if (_isConfigured) {
      _client.removeCustomerInfoUpdateListener(_handleCustomerInfoUpdate);
    }
    if (!_zenPassController.isClosed) {
      await _zenPassController.close();
    }
  }
}
