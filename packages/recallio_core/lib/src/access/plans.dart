/// The three paid plans of a course and what each one opens.
///
/// A plan covers the whole course (every paper) and is paid once; it lasts
/// until the exam. A learner who has not bought a plan studies the first
/// free cards of each paper.
library;

enum PlanTier {
  free,
  basic,
  standard,
  premium;

  /// Server value: 0 free, 1 Basic, 2 Standard, 3 Premium.
  int get level => index;

  static PlanTier fromLevel(int? n) => PlanTier.values[(n ?? 0).clamp(0, 3)];

  bool atLeast(PlanTier other) => index >= other.index;

  /// Play product key ("basic", "standard", "premium").
  String get key => name;
}

/// Each paid feature and the lowest plan that opens it. One table, so the
/// paywall, the feed and the server say the same thing.
enum PlanFeature {
  /// Every daily study card of every paper.
  allCards(PlanTier.basic),

  /// A short quiz on the cards studied today.
  dayQuiz(PlanTier.basic),

  /// Full model tests for each paper.
  modelTests(PlanTier.standard),

  /// Revision weeks before the exam, with topic summary cards.
  revision(PlanTier.standard),

  /// Wrong answers and still-tough cards, brought back to fix.
  mistakes(PlanTier.standard),

  /// Ask AI to explain a card or a numerical.
  aiHelp(PlanTier.premium),

  /// The last two days before the exam: tough cards, summaries, key facts.
  cram(PlanTier.premium),

  /// Every numerical solved one step at a time, with the reason for each step.
  stepByStep(PlanTier.premium),

  /// Questions from past BEE papers with their answers.
  pastPapers(PlanTier.premium),

  /// The weekly progress report.
  reports(PlanTier.premium);

  const PlanFeature(this.tier);
  final PlanTier tier;

  bool openIn(PlanTier t) => t.atLeast(tier);

  /// Features a plan adds on top of the plan below it, in display order.
  static List<PlanFeature> addedBy(PlanTier t) => [for (final f in values) if (f.tier == t) f];
}

/// Prices and store products for a course's plans.
class CoursePricing {
  const CoursePricing({
    required this.freeCardsPerSection,
    required this.prices,
    required this.myPlanRpc,
    required this.applyCouponRpc,
    required this.verifyFunction,
    this.aiFunction,
    this.currency = '₹',
    this.bestValue = PlanTier.premium,
  });

  /// Cards of each paper a learner may study before buying a plan.
  final int freeCardsPerSection;

  /// One-time price of each paid plan, in rupees.
  final Map<PlanTier, int> prices;

  /// RPC returning the learner's plan level (0-3).
  final String myPlanRpc;

  /// RPC that applies a coupon: a discount at checkout, or opens a plan.
  final String applyCouponRpc;

  /// Edge Function that verifies a Play purchase token.
  final String verifyFunction;

  /// Edge Function that answers a doubt with AI (Premium).
  final String? aiFunction;
  final String currency;

  /// The plan shown with the "Best value" badge.
  final PlanTier bestValue;

  /// Coupon discounts that have their own Play product (`plan_<tier>_off<pct>`).
  static const discounts = [10, 25, 50, 75, 90, 99];

  static const paid = [PlanTier.basic, PlanTier.standard, PlanTier.premium];

  int priceOf(PlanTier t) => prices[t] ?? 0;

  /// What a learner on [from] pays to move up to [to]: the difference.
  int upgradePrice(PlanTier from, PlanTier to) =>
      from == PlanTier.free ? priceOf(to) : priceOf(to) - priceOf(from);

  /// A one-time [amount] spread over the months from [now] to [exam], to the
  /// nearest rupee. Null when less than two months are left.
  static int? perMonth(int amount, {required DateTime now, required DateTime exam}) {
    final months = exam.difference(now).inDays / 30.4;
    return months < 2 ? null : (amount / months).round();
  }

  int discounted(int amount, int pct) => (amount * (100 - pct) / 100).round();

  /// Play product for buying [to] while on [from], at [pct]% off.
  /// A new plan: `plan_<tier>` (`plan_<tier>_off<pct>` with a coupon).
  /// An upgrade: `up_<from>_<to>`; coupons apply to new plans only.
  String productFor(PlanTier to, {PlanTier from = PlanTier.free, int pct = 0}) {
    if (from != PlanTier.free) return 'up_${from.key}_${to.key}';
    return pct > 0 ? 'plan_${to.key}_off$pct' : 'plan_${to.key}';
  }

  /// The plan a product opens, or null for a product of another kind.
  static PlanTier? tierOf(String productId) {
    final m = RegExp(r'^(?:plan_(basic|standard|premium)(?:_off\d+)?|up_(?:basic|standard)_(standard|premium))$')
        .firstMatch(productId);
    if (m == null) return null;
    return PlanTier.values.byName(m.group(1) ?? m.group(2)!);
  }

  /// Every product the paywall may show, for loading store prices.
  Set<String> productsFor(PlanTier current, int pct) => {
        for (final t in paid)
          if (t.index > current.index) productFor(t, from: current, pct: pct),
      };

  static String format(String currency, int amount) {
    final s = '$amount';
    if (s.length <= 3) return '$currency$s';
    return '$currency${s.substring(0, s.length - 3)},${s.substring(s.length - 3)}';
  }
}
