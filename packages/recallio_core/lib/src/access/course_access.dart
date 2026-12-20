import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'pricing.dart';

/// A Play Store purchase the app has received but not yet verified.
class StorePurchase {
  const StorePurchase({required this.productId, required this.token, required this.complete});
  final String productId;
  final String token;

  /// Tells the store the purchase was delivered.
  final Future<void> Function() complete;
}

/// The device's store (Google Play Billing on Android). Kept behind an
/// interface so tests and the web build run without the plugin.
abstract class StoreBilling {
  Future<bool> available();

  /// Localized prices by product id.
  Future<Map<String, String>> prices(Set<String> productIds);

  /// Starts a purchase; the result arrives on [purchases].
  Future<void> buy(String productId, {required String accountId});

  /// Asks the store to re-send past purchases on [purchases].
  Future<void> restore();

  Stream<List<StorePurchase>> get purchases;

  /// Store-side errors and cancellations, as readable text.
  Stream<String> get errors;
}

/// Result of applying a coupon.
class CouponResult {
  const CouponResult({this.error, this.pct, this.unlocked = false});
  final String? error;

  /// Percent off at checkout, for a discount code.
  final int? pct;

  /// True when the code opened the course outright (reviewer/admin codes).
  final bool unlocked;
}

/// Whether the learner has the course, the store price, coupons and checkout.
///
/// The course opens only after a verified payment (Google Play on Android) or
/// a special reviewer/admin code, and stays open. That is kept on the server,
/// tied to the signed-in account; the device keeps a copy so the app works
/// offline.
class CourseAccess extends ChangeNotifier {
  CourseAccess({
    required this.pricing,
    required this.client,
    required String storageKey,
    this.billing,
  }) : _key = 'recallio.$storageKey.course';

  final CoursePricing pricing;
  final SupabaseClient? client;
  final StoreBilling? billing;
  final String _key;

  bool _unlocked = false;
  final Map<String, String> _prices = {};
  bool _storeReady = false;
  bool _buying = false;
  String? _message;
  int _pct = 0;
  String? _coupon;
  Completer<bool>? _waiting;
  StreamSubscription<List<StorePurchase>>? _sub;
  StreamSubscription<String>? _errSub;

  /// True when everything is open.
  bool get unlocked => _unlocked;
  bool get signedIn => client?.auth.currentUser != null;

  /// True when this device can pay in the app (Android with Play).
  bool get canBuy => _storeReady;

  /// True while a payment is running.
  bool get buying => _buying;

  /// Discount from the applied coupon, 0 when none.
  int get discountPct => _pct;
  String? get coupon => _coupon;

  /// Last purchase or coupon result, for a snackbar; cleared when read.
  String? takeMessage() {
    final m = _message;
    _message = null;
    return m;
  }

  String _label(int amount) => CoursePricing.format(pricing.currency, amount);

  /// The full price.
  String get listPrice => _prices[CoursePricing.product] ?? _label(pricing.price);

  /// What this learner pays now, after any coupon. The store's own text when
  /// known.
  String get payPrice => _prices[CoursePricing.productFor(_pct)] ?? _label(pricing.discounted(_pct));

  void removeCoupon() {
    _pct = 0;
    _coupon = null;
    notifyListeners();
  }

  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    _unlocked = prefs.getBool(_key) ?? false;
    notifyListeners();
    final b = billing;
    if (b != null) {
      _sub = b.purchases.listen(_onPurchases);
      _errSub = b.errors.listen((e) {
        _message = e;
        _finishWaiting(false);
        notifyListeners();
      });
      try {
        _storeReady = await b.available();
        if (_storeReady) await _loadPrices();
      } catch (_) {
        _storeReady = false;
      }
      notifyListeners();
    }
    unawaited(refresh());
  }

  Future<void> _loadPrices() async {
    final b = billing;
    if (b == null || !_storeReady) return;
    try {
      _prices.addAll(await b.prices({CoursePricing.product, CoursePricing.productFor(_pct)}));
    } catch (_) {}
  }

  /// Asks the server whether the course is open; on Android also re-checks purchases the
  /// store has that the server has not seen (e.g. after reinstalling).
  Future<void> refresh() async {
    final c = client;
    if (c == null || c.auth.currentUser == null) return;
    try {
      await _save(await c.rpc(pricing.myCourseRpc) == true);
    } catch (_) {
      // Offline: keep the device copy.
    }
    if (_storeReady) {
      try {
        await billing!.restore();
      } catch (_) {}
    }
  }

  /// Applies a coupon.
  Future<CouponResult> applyCoupon(String code) async {
    final c = client;
    if (c == null || c.auth.currentUser == null) {
      return const CouponResult(error: 'Sign in first, so the course stays with your account.');
    }
    final k = code.trim();
    if (k.isEmpty) return const CouponResult(error: 'Type the code.');
    try {
      final res = await c.rpc(pricing.applyCouponRpc, params: {'p_code': k});
      final m = res is Map ? res : const {};
      if (m['kind'] == 'unlock') {
        await _save(true);
        return const CouponResult(unlocked: true);
      }
      final pct = (m['pct'] as num?)?.toInt() ?? 0;
      if (!CoursePricing.discounts.contains(pct)) return const CouponResult(error: 'That code is not valid.');
      _pct = pct;
      _coupon = (m['code'] as String?) ?? k.toUpperCase();
      await _loadPrices();
      notifyListeners();
      return CouponResult(pct: pct);
    } on PostgrestException catch (e) {
      return CouponResult(error: e.message);
    } catch (_) {
      return const CouponResult(error: 'Could not reach the server. Check your internet and try again.');
    }
  }

  /// Buys the course through Google Play. It opens only after the server
  /// verifies the payment. Returns null when done, or a message.
  Future<String?> buy() async {
    final c = client;
    final user = c?.auth.currentUser;
    if (user == null) return 'Sign in first, so the course stays with your account.';
    final b = billing;
    if (b == null || !_storeReady) return 'Buying works in the Android app from Google Play.';
    if (_unlocked) return 'You already have the full course.';
    _buying = true;
    _waiting = Completer<bool>();
    notifyListeners();
    try {
      try {
        await b.buy(CoursePricing.productFor(_pct), accountId: user.id);
      } catch (_) {
        return 'Google Play could not start the purchase. Try again.';
      }
      final ok = await _waiting!.future;
      if (!ok) return takeMessage() ?? 'Checkout stopped.';
      _pct = 0;
      _coupon = null;
      _message = 'Full course unlocked. Happy studying!';
      return null;
    } finally {
      _buying = false;
      _waiting = null;
      notifyListeners();
    }
  }

  void _finishWaiting(bool ok) {
    final w = _waiting;
    if (w != null && !w.isCompleted) w.complete(ok);
  }

  Future<void> _onPurchases(List<StorePurchase> list) async {
    for (final p in list) {
      final ok = await _verify(p);
      if (ok) await p.complete();
      if (_buying && p.productId.startsWith(CoursePricing.product)) _finishWaiting(ok);
    }
    notifyListeners();
  }

  Future<bool> _verify(StorePurchase p) async {
    final c = client;
    if (c == null || c.auth.currentUser == null) return false;
    try {
      final res = await c.functions.invoke(pricing.verifyFunction,
          body: {'productId': p.productId, 'purchaseToken': p.token});
      final data = res.data;
      if (data is Map && data['unlocked'] == true) {
        await _save(true);
        return true;
      }
    } on FunctionException catch (e) {
      final d = e.details;
      _message = d is Map && d['error'] is String
          ? d['error'] as String
          : 'Payment received; unlocking failed. It will retry when you reopen the app.';
    } catch (_) {
      _message = 'Payment received; unlocking will finish when you are back online.';
    }
    return false;
  }

  /// Stores the server's answer, which is the authority.
  Future<void> _save(bool unlocked) async {
    if (unlocked == _unlocked) return;
    _unlocked = unlocked;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, unlocked);
    notifyListeners();
  }

  @visibleForTesting
  Future<void> setUnlockedForTest(bool v) => _save(v);

  @visibleForTesting
  void setCouponForTest(int pct, String code) {
    _pct = pct;
    _coupon = code;
  }

  /// Forget the device copy (signing out of a different account).
  Future<void> clearLocal() async {
    _unlocked = false;
    _pct = 0;
    _coupon = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _errSub?.cancel();
    super.dispose();
  }
}
