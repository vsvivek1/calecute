import 'dart:async';
import 'dart:convert';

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

  /// Localized monthly prices by product id, and first-month offer prices by
  /// `<product>:<offer>`.
  Future<Map<String, String>> prices(Set<String> productIds);

  /// Starts a subscription; the result arrives on [purchases]. [replaces] is
  /// the product of a subscription this one takes over (an upgrade).
  Future<void> buy(String productId, {required String accountId, String? replaces});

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
/// A plan is open while its monthly subscription is paid. A learner can move
/// up at any time; Google Play charges the difference for the days left.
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

  /// How long a subscription stays open on a device that cannot reach the
  /// server to see its renewal.
  static const offlineGrace = Duration(days: 3);

  PlanTier _tier = PlanTier.free;

  /// The part of the plan that does not end (opening codes).
  PlanTier _lasting = PlanTier.free;
  DateTime? _until;
  bool _renews = false;
  String? _product;

  /// Subscriptions bought on this device and checked for this account.
  final Set<String> _owned = {};
  final Map<String, String> _prices = {};
  bool _storeReady = false;
  PlanTier? _buying;
  String? _message;
  int _pct = 0;
  String? _coupon;
  Completer<bool>? _waiting;
  StreamSubscription<List<StorePurchase>>? _sub;
  StreamSubscription<String>? _errSub;

  PlanTier get tier {
    final u = _until;
    return u != null && DateTime.now().isAfter(u.add(offlineGrace)) ? _lasting : _tier;
  }

  bool has(PlanFeature f) => f.openIn(tier);
  bool get paid => tier != PlanTier.free;

  /// Paid up to this day; null without a monthly subscription.
  DateTime? get until => tier == _lasting ? null : _until;

  /// False once the learner cancels in Google Play.
  bool get renews => _renews;

  /// Google Play's page to change or cancel the subscription, if there is one.
  Uri? get manageUri => until == null || _product == null ? null : pricing.manageUri(_product!);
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

  /// The plan's price a month. The store's own text when known.
  String listPrice(PlanTier t) => _prices[pricing.productFor(t)] ?? _label(pricing.priceOf(t));

  /// What this learner pays for the first month of [t]: the coupon price for
  /// a new plan, else the monthly price.
  String firstPrice(PlanTier t) {
    final pct = paid ? 0 : _pct;
    if (pct == 0) return listPrice(t);
    return _prices[pricing.productFor(t, pct: pct)] ?? _label(pricing.discounted(pricing.priceOf(t), pct));
  }

  /// Plans this learner can still buy, cheapest first.
  List<PlanTier> get offers => [for (final t in CoursePricing.paid) if (t.index > tier.index) t];

  void removeCoupon() {
    _pct = 0;
    _coupon = null;
    notifyListeners();
  }

  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('$_key.info');
    if (saved != null) {
      try {
        _read(jsonDecode(saved) as Map);
      } catch (_) {}
    }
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
      _prices.addAll(await b.prices(pricing.products));
    } catch (_) {}
  }

  /// Reads the plan from the server; on Android also re-checks purchases the
  /// store has that the server has not seen (e.g. after reinstalling).
  Future<void> refresh() async {
    final c = client;
    if (c == null || c.auth.currentUser == null) return;
    try {
      final res = await c.rpc(pricing.myPlanRpc);
      if (res is Map) {
        await _save(res);
        // A renewal or a cancellation may be waiting at Google.
        if (res['check'] == true) {
          final r = await c.functions.invoke(pricing.verifyFunction, body: {'refresh': true});
          if (r.data is Map && (r.data as Map)['tier'] is num) await _save(r.data as Map);
        }
      }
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
        final t = (m['tier'] as num?)?.toInt() ?? PlanTier.premium.level;
        await _save({'tier': t, 'lasting': t});
        return const CouponResult(unlocked: true);
      }
      final pct = (m['pct'] as num?)?.toInt() ?? 0;
      if (!CoursePricing.discounts.contains(pct)) return const CouponResult(error: 'That code is not valid.');
      if (paid) return const CouponResult(error: 'Coupons work on a new plan only.');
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

  /// Subscribes to [to] through Google Play, taking over the current
  /// subscription if there is one. The plan opens only after the server
  /// verifies the payment. Returns null when done, or a message.
  Future<String?> buy(PlanTier to) async {
    final c = client;
    final user = c?.auth.currentUser;
    if (user == null) return 'Sign in first, so the plan stays with your account.';
    final b = billing;
    if (b == null || !_storeReady) return 'Buying works in the Android app from Google Play.';
    if (to.index <= tier.index) return 'You already have this plan.';
    final current = until == null ? null : _product;
    if (current != null && !_owned.contains(current)) {
      // Buying here would start a second subscription next to the first.
      return 'Your plan was bought with another Google Play account. Use that account on this phone to upgrade.';
    }
    final id = pricing.productFor(to, pct: paid ? 0 : _pct);
    _buying = to;
    _waiting = Completer<bool>();
    notifyListeners();
    try {
      try {
        await b.buy(id, accountId: user.id, replaces: current);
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
        if (CoursePricing.tierOf(p.productId) != null) _owned.add(p.productId);
        await _save(data);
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

  void _read(Map m) {
    _tier = PlanTier.fromLevel((m['tier'] as num?)?.toInt());
    _lasting = PlanTier.fromLevel((m['lasting'] as num?)?.toInt());
    _until = DateTime.tryParse('${m['until']}')?.toLocal();
    _renews = m['renews'] == true;
    _product = m['product'] as String?;
  }

  /// Stores the server's answer, which is the authority.
  Future<void> _save(Map m) async {
    _read(m);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        '$_key.info',
        jsonEncode({
          'tier': _tier.level,
          'lasting': _lasting.level,
          'until': _until?.toUtc().toIso8601String(),
          'renews': _renews,
          'product': _product,
        }));
    notifyListeners();
  }

  @visibleForTesting
  Future<void> setPlanForTest(Map m) => _save(m);

  @visibleForTesting
  Future<void> setTierForTest(PlanTier t) => _save({'tier': t.level, 'lasting': t.level});

  @visibleForTesting
  void setCouponForTest(int pct, String code) {
    _pct = pct;
    _coupon = code;
  }

  /// Forget the device copy (signing out of a different account).
  Future<void> clearLocal() async {
    _read(const {});
    _owned.clear();
    _pct = 0;
    _coupon = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_key.info');
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _errSub?.cancel();
    super.dispose();
  }
}
