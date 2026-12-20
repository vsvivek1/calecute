import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../access/plan_access.dart';
import '../access/plans.dart';
import '../data/auth.dart';
import '../study/study_controller.dart';
import 'strings.dart';

/// Home-feed card when the free cards of a paper are nearly used up. Shown
/// only between sittings, never inside one.
class UnlockCard extends StatelessWidget {
  const UnlockCard({super.key, required this.controller, required this.section, this.auth});
  final StudyController controller;
  final int section;
  final AuthGateway? auth;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final c = controller;
    final s = Theme.of(context).colorScheme;
    final pr = c.config.pricing!;
    return Card(
      elevation: 0,
      color: s.secondaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.unlockTitle(c.config.section(section).short),
              style: Theme.of(context).textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(t.freeLeftLine(c.freeLeft(section)), style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(t.unlockBody(pr.freeCardsPerSection), style: const TextStyle(height: 1.4)),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => showPlansSheet(context, c, auth),
            icon: const Icon(Icons.lock_open),
            label: Text(t.seePlansFrom(t.perMonth(c.access?.listPrice(PlanTier.basic) ??
                CoursePricing.format(pr.currency, pr.priceOf(PlanTier.basic))))),
          ),
        ]),
      ),
    );
  }
}

/// A small card for a feature the learner's plan does not include yet.
class LockedFeatureCard extends StatelessWidget {
  const LockedFeatureCard({super.key, required this.controller, required this.text, this.auth});
  final StudyController controller;
  final String text;
  final AuthGateway? auth;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(color: s.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(Icons.lock_outline, color: s.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: s.onSurfaceVariant, height: 1.35))),
        TextButton(onPressed: () => showPlansSheet(context, controller, auth), child: Text(t.seePlans)),
      ]),
    );
  }
}

/// The three plans, with the learner's own price for each, a coupon field
/// for a new plan, and Google Play checkout.
Future<void> showPlansSheet(BuildContext context, StudyController controller, AuthGateway? auth) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        maxChildSize: 0.95,
        builder: (context, scroll) => PlansView(controller: controller, auth: auth, scroll: scroll),
      ),
    ),
  );
}

class PlansView extends StatefulWidget {
  const PlansView({super.key, required this.controller, this.auth, this.scroll});
  final StudyController controller;
  final AuthGateway? auth;
  final ScrollController? scroll;

  @override
  State<PlansView> createState() => _PlansViewState();
}

class _PlansViewState extends State<PlansView> {
  final _code = TextEditingController();
  String? _codeError;
  bool _applying = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _apply(PlanAccess a) async {
    final t = T.of(context);
    setState(() {
      _applying = true;
      _codeError = null;
    });
    final r = await a.applyCoupon(_code.text);
    if (!mounted) return;
    setState(() {
      _applying = false;
      _codeError = r.error;
    });
    if (r.unlocked) {
      _snack(t.couponDone);
      Navigator.of(context).maybePop();
    } else if (r.error == null) {
      _code.clear();
    }
  }

  Future<void> _buy(PlanAccess a, PlanTier p) async {
    final msg = await a.buy(p);
    if (!mounted) return;
    if (msg == null) {
      _snack(a.takeMessage() ?? 'Done');
      Navigator.of(context).maybePop();
    } else {
      _snack(msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final a = widget.controller.access!;
    final auth = widget.auth;
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) {
        final busy = a.buying != null || _applying;
        final theme = Theme.of(context);
        return SafeArea(
          child: ListView(
            controller: widget.scroll,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Text(t.plansTitle, style: theme.textTheme.headlineSmall!.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(t.plansNote, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              if (a.until != null) ...[
                const SizedBox(height: 4),
                Text(t.upgradeNote, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              ],
              const SizedBox(height: 16),
              for (final p in CoursePricing.paid)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _PlanCard(
                    plan: p,
                    access: a,
                    busy: busy,
                    onBuy: a.signedIn && a.canBuy ? () => _buy(a, p) : null,
                  ),
                ),
              if (!a.signedIn) ...[
                Text(t.signInToUnlock),
                const SizedBox(height: 8),
                if (auth != null)
                  FilledButton.icon(onPressed: auth.signIn, icon: const Icon(Icons.login), label: Text(t.signIn)),
                const SizedBox(height: 12),
              ] else if (!a.canBuy) ...[
                Text(t.buyOnAndroid),
                const SizedBox(height: 12),
              ],
              if (a.signedIn && !a.paid) ...[
                if (a.coupon != null)
                  Row(children: [
                    const Icon(Icons.local_offer_outlined, size: 20),
                    const SizedBox(width: 8),
                    Expanded(child: Text(t.couponOff(a.discountPct, a.coupon!))),
                    TextButton(onPressed: busy ? null : a.removeCoupon, child: Text(t.removeCoupon)),
                  ])
                else
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: TextField(
                        controller: _code,
                        enabled: !busy,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          labelText: t.couponCode,
                          errorText: _codeError,
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: busy ? null : () => _apply(a),
                      child: Text(_applying ? t.working : t.apply),
                    ),
                  ]),
              ],
              if (a.canBuy) ...[
                const SizedBox(height: 12),
                Text(t.checkoutNote, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.access, required this.busy, required this.onBuy});
  final PlanTier plan;
  final PlanAccess access;
  final bool busy;
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final s = Theme.of(context).colorScheme;
    final pr = access.pricing;
    final best = plan == pr.bestValue;
    final current = access.tier == plan;
    final below = access.tier.index > plan.index;
    final canBuy = plan.index > access.tier.index;
    final list = access.listPrice(plan);
    final first = access.firstPrice(plan);
    final offer = canBuy && first != list;
    final prev = PlanTier.values[plan.index - 1];
    final gap = pr.priceOf(plan) - pr.priceOf(prev);
    return Container(
      decoration: BoxDecoration(
        color: best ? s.primaryContainer.withValues(alpha: 0.55) : s.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: best ? s.primary : s.outlineVariant, width: best ? 2 : 1),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(t.planName(plan), style: Theme.of(context).textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(width: 8),
          if (best)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: s.primary, borderRadius: BorderRadius.circular(20)),
              child: Text(t.bestValue, style: TextStyle(color: s.onPrimary, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
          const Spacer(),
          Text(t.perMonth(list), style: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
        ]),
        if (best && prev != PlanTier.free && gap > 0) ...[
          const SizedBox(height: 2),
          Text(t.onlyMore(CoursePricing.format(pr.currency, gap), prev),
              style: TextStyle(color: s.primary, fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 10),
        if (prev != PlanTier.free)
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t.planIncludes(prev), style: TextStyle(color: s.onSurfaceVariant))),
        for (final f in PlanFeature.addedBy(plan))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.check_circle, size: 20, color: s.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(t.featureName(f), style: const TextStyle(height: 1.3))),
            ]),
          ),
        if (offer) ...[
          const SizedBox(height: 4),
          Text('${t.firstMonth(first)}. ${t.thenMonthly(list)}',
              style: TextStyle(color: s.primary, fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 8),
        if (current || below)
          Chip(avatar: const Icon(Icons.verified, size: 18), label: Text(current ? t.planCurrent : t.inPlan(access.tier)))
        else
          SizedBox(
            width: double.infinity,
            child: best
                ? FilledButton(
                    onPressed: busy ? null : onBuy,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    child: Text(access.buying == plan ? t.working : _label(t)),
                  )
                : FilledButton.tonal(
                    onPressed: busy ? null : onBuy,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    child: Text(access.buying == plan ? t.working : _label(t)),
                  ),
          ),
      ]),
    );
  }

  String _label(T t) {
    final list = access.listPrice(plan);
    final first = access.firstPrice(plan);
    final price = first == list ? t.perMonth(list) : t.firstMonth(first);
    return access.paid ? t.upgradeTo(plan, price) : t.getPlan(plan, price);
  }
}

/// Profile-sheet section: the learner's plan and a way to see or upgrade it.
class PlanSection extends StatelessWidget {
  const PlanSection({super.key, required this.controller, this.auth});
  final StudyController controller;
  final AuthGateway? auth;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final c = controller;
    final a = c.access!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Text(a.paid ? t.planName(a.tier) : t.freeCards(c.config.pricing!.freeCardsPerSection),
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
        if (a.paid) const Icon(Icons.verified),
      ]),
      if (a.until != null) ...[
        const SizedBox(height: 4),
        Text(a.renews ? t.planRenews(_day(a.until!)) : t.planEnds(_day(a.until!))),
        TextButton(
          onPressed: () => launchUrl(a.manageUri!, mode: LaunchMode.externalApplication),
          child: Text(t.managePlan),
        ),
      ],
      if (a.tier != PlanTier.premium) ...[
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: () => showPlansSheet(context, c, auth),
          icon: const Icon(Icons.workspace_premium_outlined),
          label: Text(t.seePlans),
        ),
      ],
    ]);
  }
}

String _day(DateTime d) => '${'${d.day}'.padLeft(2, '0')}/${'${d.month}'.padLeft(2, '0')}/${d.year}';
