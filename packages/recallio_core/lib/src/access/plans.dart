/// The three paid plans of a course and what each one opens.
///
/// A plan covers the whole course (every paper) and is paid every month; it is
/// open while the subscription is paid. A learner who has not bought a plan studies the first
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
    required this.androidPackage,
    this.aiFunction,
    this.currency = '₹',
    this.bestValue = PlanTier.premium,
  });

  /// Cards of each paper a learner may study before buying a plan.
  final int freeCardsPerSection;

  /// Monthly price of each paid plan, in rupees.
  final Map<PlanTier, int> prices;

  /// RPC returning the learner's plan and its dates (`em_my_plan_info`).
  final String myPlanRpc;

  /// RPC that applies a coupon: a discount at checkout, or opens a plan.
  final String applyCouponRpc;

  /// Edge Function that verifies a Play purchase token.
  final String verifyFunction;

  /// The Play app the subscriptions belong to, for the manage/cancel link.
  final String androidPackage;

  /// Edge Function that answers a doubt with AI (Premium).
  final String? aiFunction;
  final String currency;

  /// The plan shown with the "Best value" badge.
  final PlanTier bestValue;

  /// Coupon discounts that have their own Play offer (`off<pct>`), taken off
  /// the first month.
  static const discounts = [10, 25, 50, 75, 90, 99];

  static const paid = [PlanTier.basic, PlanTier.standard, PlanTier.premium];

  int priceOf(PlanTier t) => prices[t] ?? 0;

  int discounted(int amount, int pct) => (amount * (100 - pct) / 100).round();

  /// Play subscription for [to]: `sub_<tier>`, or `sub_<tier>:off<pct>` for
  /// the offer a coupon opens.
  String productFor(PlanTier to, {int pct = 0}) => pct > 0 ? 'sub_${to.key}:off$pct' : 'sub_${to.key}';

  /// The plan a product opens, or null for a product of another kind.
  static PlanTier? tierOf(String productId) {
    final m = RegExp(r'^sub_(basic|standard|premium)(?::off\d+)?$').firstMatch(productId);
    return m == null ? null : PlanTier.values.byName(m.group(1)!);
  }

  /// Every subscription the paywall shows, for loading store prices.
  Set<String> get products => {for (final t in paid) productFor(t)};

  /// Google Play's page to change or cancel a subscription.
  Uri manageUri(String product) =>
      Uri.https('play.google.com', '/store/account/subscriptions', {'sku': product, 'package': androidPackage});

  static String format(String currency, int amount) {
    final s = '$amount';
    if (s.length <= 3) return '$currency$s';
    return '$currency${s.substring(0, s.length - 3)},${s.substring(s.length - 3)}';
  }
}
