import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'plans.dart';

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

  /// True when the code opened a plan outright (reviewer/admin codes).
  final bool unlocked;
}

/// The learner's plan, store prices, coupons and checkout.
///
/// A plan opens only after a verified payment (Google Play on Android) or a
/// special reviewer/admin code. The plan lives on the server, tied to the
/// signed-in account; the device keeps a copy so the app works offline.
/// A learner can move up later by paying the difference.
class PlanAccess extends ChangeNotifier {
  PlanAccess({
    required this.pricing,
    required this.client,
    required String storageKey,
    this.billing,
  }) : _key = 'recallio.$storageKey.plan';

  final CoursePricing pricing;
  final SupabaseClient? client;
  final StoreBilling? billing;
  final String _key;

  PlanTier _tier = PlanTier.free;
  final Map<String, String> _prices = {};
  bool _storeReady = false;
  PlanTier? _buying;
  String? _message;
  int _pct = 0;
  String? _coupon;
  Completer<bool>? _waiting;
  StreamSubscription<List<StorePurchase>>? _sub;
  StreamSubscription<String>? _errSub;

  PlanTier get tier => _tier;
  bool has(PlanFeature f) => f.openIn(_tier);
  bool get paid => _tier != PlanTier.free;
  bool get signedIn => client?.auth.currentUser != null;

  /// True when this device can pay in the app (Android with Play).
  bool get canBuy => _storeReady;

  /// The plan being paid for right now.
  PlanTier? get buying => _buying;

  /// Discount from the applied coupon (new plans only), 0 when none.
  int get discountPct => _pct;
  String? get coupon => _coupon;

  /// Last purchase or coupon result, for a snackbar; cleared when read.
  String? takeMessage() {
    final m = _message;
    _message = null;
    return m;
  }

  String _label(int amount) => CoursePricing.format(pricing.currency, amount);

  /// The plan's full price (always the list price, for comparing plans).
  String listPrice(PlanTier t) => _label(pricing.priceOf(t));

  /// What this learner pays for [t] now: the difference when upgrading,
  /// the coupon price for a new plan. The store's own text when known.
  String payPrice(PlanTier t) => _prices[_productFor(t)] ?? _label(_payAmount(t));

  String _productFor(PlanTier t) => pricing.productFor(t, from: _tier, pct: paid ? 0 : _pct);

  int _payAmount(PlanTier t) =>
      paid ? pricing.upgradePrice(_tier, t) : pricing.discounted(pricing.priceOf(t), _pct);

  /// What [payPrice] comes to for each month until [exam], as text. Null close
  /// to the exam, or when the store charges in another currency.
  String? payPerMonth(PlanTier t, {required DateTime now, required DateTime exam}) {
    final store = _prices[_productFor(t)];
    if (store != null && !store.startsWith(pricing.currency)) return null;
    final m = CoursePricing.perMonth(_payAmount(t), now: now, exam: exam);
    return m == null ? null : _label(m);
  }

  /// Plans this learner can still buy, cheapest first.
  List<PlanTier> get offers => [for (final t in CoursePricing.paid) if (t.index > _tier.index) t];

  void removeCoupon() {
    _pct = 0;
    _coupon = null;
    notifyListeners();
  }

  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    _tier = PlanTier.fromLevel(prefs.getInt(_key));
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
      _prices.addAll(await b.prices(pricing.productsFor(_tier, paid ? 0 : _pct)));
    } catch (_) {}
  }

  /// Reads the plan from the server; on Android also re-checks purchases the
  /// store has that the server has not seen (e.g. after reinstalling).
  Future<void> refresh() async {
    final c = client;
    if (c == null || c.auth.currentUser == null) return;
    try {
      final res = await c.rpc(pricing.myPlanRpc);
      await _save(PlanTier.fromLevel((res as num?)?.toInt()));
    } catch (_) {
      // Offline: keep the device copy.
    }
    if (_storeReady) {
      try {
        await billing!.restore();
      } catch (_) {}
    }
  }

  /// Applies a coupon to a new plan.
  Future<CouponResult> applyCoupon(String code) async {
    final c = client;
    if (c == null || c.auth.currentUser == null) {
      return const CouponResult(error: 'Sign in first, so the plan stays with your account.');
    }
    final k = code.trim();
    if (k.isEmpty) return const CouponResult(error: 'Type the code.');
    try {
      final res = await c.rpc(pricing.applyCouponRpc, params: {'p_code': k});
      final m = res is Map ? res : const {};
      if (m['kind'] == 'unlock') {
        await _save(PlanTier.fromLevel((m['tier'] as num?)?.toInt() ?? PlanTier.premium.level));
        return const CouponResult(unlocked: true);
      }
      final pct = (m['pct'] as num?)?.toInt() ?? 0;
      if (!CoursePricing.discounts.contains(pct)) return const CouponResult(error: 'That code is not valid.');
      if (paid) return const CouponResult(error: 'Coupons work on a new plan. Upgrades are already just the difference.');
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

  /// Buys [to] through Google Play (a new plan, or the upgrade from the
  /// current one). The plan opens only after the server verifies the
  /// payment. Returns null when done, or a message.
  Future<String?> buy(PlanTier to) async {
    final c = client;
    final user = c?.auth.currentUser;
    if (user == null) return 'Sign in first, so the plan stays with your account.';
    final b = billing;
    if (b == null || !_storeReady) return 'Buying works in the Android app from Google Play.';
    if (!to.atLeast(_tier) || to == _tier) return 'You already have this plan.';
    final id = pricing.productFor(to, from: _tier, pct: paid ? 0 : _pct);
    _buying = to;
    _waiting = Completer<bool>();
    notifyListeners();
    try {
      try {
        await b.buy(id, accountId: user.id);
      } catch (_) {
        return 'Google Play could not start the purchase. Try again.';
      }
      final ok = await _waiting!.future;
      if (!ok) return takeMessage() ?? 'Checkout stopped.';
      _pct = 0;
      _coupon = null;
      _message = '${_name(to)} plan unlocked. Happy studying!';
      return null;
    } finally {
      _buying = null;
      _waiting = null;
      notifyListeners();
    }
  }

  static String _name(PlanTier t) => '${t.key[0].toUpperCase()}${t.key.substring(1)}';

  void _finishWaiting(bool ok) {
    final w = _waiting;
    if (w != null && !w.isCompleted) w.complete(ok);
  }

  Future<void> _onPurchases(List<StorePurchase> list) async {
    for (final p in list) {
      final ok = await _verify(p);
      if (ok) await p.complete();
      final t = CoursePricing.tierOf(p.productId);
      if (_buying != null && t == _buying) _finishWaiting(ok);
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
      if (data is Map && data['tier'] is num) {
        await _save(PlanTier.fromLevel((data['tier'] as num).toInt()));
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
  Future<void> _save(PlanTier t) async {
    if (t == _tier) return;
    _tier = t;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, t.level);
    await _loadPrices();
    notifyListeners();
  }

  @visibleForTesting
  Future<void> setTierForTest(PlanTier t) => _save(t);

  @visibleForTesting
  void setCouponForTest(int pct, String code) {
    _pct = pct;
    _coupon = code;
  }

  /// Forget the device copy (signing out of a different account).
  Future<void> clearLocal() async {
    _tier = PlanTier.free;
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
