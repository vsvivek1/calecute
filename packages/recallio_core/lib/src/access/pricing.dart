/// The price of a course: one payment opens everything, with no end date, so
/// a learner can move the exam date and keep studying. A learner who has not
/// paid studies the first free cards of each paper.
library;

class CoursePricing {
  const CoursePricing({
    required this.freeCardsPerSection,
    required this.price,
    required this.myCourseRpc,
    required this.applyCouponRpc,
    required this.verifyFunction,
    this.aiFunction,
    this.currency = '₹',
  });

  /// Cards of each paper a learner may study before paying.
  final int freeCardsPerSection;

  /// One-time price of the whole course, in rupees.
  final int price;

  /// RPC telling whether the learner has the course.
  final String myCourseRpc;

  /// RPC that applies a coupon: a discount at checkout, or opens the course.
  final String applyCouponRpc;

  /// Edge Function that verifies a Play purchase token.
  final String verifyFunction;

  /// Edge Function that answers a doubt with AI.
  final String? aiFunction;
  final String currency;

  /// Play product for the whole course; a coupon has its own
  /// (`full_course_off<pct>`).
  static const product = 'full_course';

  /// Coupon discounts that have their own Play product.
  static const discounts = [10, 25, 50, 75, 90, 99];

  static String productFor(int pct) => pct > 0 ? '${product}_off$pct' : product;

  /// The price at [pct]% off.
  int discounted(int pct) => (price * (100 - pct) / 100).round();

  static String format(String currency, int amount) {
    final s = '$amount';
    if (s.length <= 3) return '$currency$s';
    return '$currency${s.substring(0, s.length - 3)},${s.substring(s.length - 3)}';
  }
}
