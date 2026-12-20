import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'plan_access.dart';

/// Google Play Billing through the in_app_purchase plugin.
class PlayBilling implements StoreBilling {
  PlayBilling() {
    _sub = _iap.purchaseStream.listen(_onUpdate, onError: (_) {
      _errors.add('Google Play reported a problem. Try again.');
    });
  }

  final _iap = InAppPurchase.instance;
  final _out = StreamController<List<StorePurchase>>.broadcast();
  final _errors = StreamController<String>.broadcast();

  /// By product id for the monthly price, `<product>:<offer>` for an offer.
  final Map<String, ProductDetails> _details = {};

  /// Subscriptions this Google account holds, by product id.
  final Map<String, GooglePlayPurchaseDetails> _held = {};
  late final StreamSubscription<List<PurchaseDetails>> _sub;

  @override
  Stream<List<StorePurchase>> get purchases => _out.stream;

  @override
  Stream<String> get errors => _errors.stream;

  @override
  Future<bool> available() => _iap.isAvailable();

  @override
  Future<Map<String, String>> prices(Set<String> productIds) async {
    final res = await _iap.queryProductDetails(productIds);
    final found = <String, ProductDetails>{};
    for (final d in res.productDetails) {
      // A subscription comes back once for each offer and once without any.
      final offer = d is GooglePlayProductDetails && d.subscriptionIndex != null
          ? d.productDetails.subscriptionOfferDetails![d.subscriptionIndex!].offerId
          : null;
      found[offer == null ? d.id : '${d.id}:$offer'] = d;
    }
    _details.addAll(found);
    return {for (final e in found.entries) e.key: e.value.price};
  }

  @override
  Future<void> buy(String productId, {required String accountId, String? replaces}) async {
    if (!_details.containsKey(productId)) await prices({productId.split(':').first});
    final d = _details[productId];
    if (d == null) throw StateError('product $productId not found');
    final old = replaces == null ? null : _held[replaces];
    if (replaces != null && old == null) throw StateError('subscription $replaces not found');
    final started = await _iap.buyNonConsumable(
      purchaseParam: GooglePlayPurchaseParam(
        productDetails: d,
        applicationUserName: accountId,
        changeSubscriptionParam: old == null
            ? null
            // The new plan opens now for the price difference of the days
            // left; the monthly payment date stays the same.
            : ChangeSubscriptionParam(oldPurchaseDetails: old, replacementMode: ReplacementMode.chargeProratedPrice),
      ),
    );
    if (!started) throw StateError('Google Play did not start the purchase');
  }

  @override
  Future<void> restore() => _iap.restorePurchases();

  void _onUpdate(List<PurchaseDetails> list) {
    final ready = <StorePurchase>[];
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (p is GooglePlayPurchaseDetails) _held[p.productID] = p;
          ready.add(StorePurchase(
            productId: p.productID,
            token: p.verificationData.serverVerificationData,
            complete: () async {
              if (p.pendingCompletePurchase) await _iap.completePurchase(p);
            },
          ));
        case PurchaseStatus.pending:
          _errors.add('Payment is pending. Your plan opens when Google Play confirms it.');
        case PurchaseStatus.canceled:
          _errors.add('Purchase cancelled.');
        case PurchaseStatus.error:
          _errors.add(p.error?.message ?? 'Google Play could not finish the purchase.');
      }
    }
    if (ready.isNotEmpty) _out.add(ready);
  }

  void dispose() {
    _sub.cancel();
    _out.close();
    _errors.close();
  }
}
