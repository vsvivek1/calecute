import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:recallio_core/recallio_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

const pricing = CoursePricing(
  freeCardsPerSection: 20,
  prices: {PlanTier.basic: 199, PlanTier.standard: 449, PlanTier.premium: 499},
  myPlanRpc: 'em_my_plan_info',
  applyCouponRpc: 'em_apply_coupon',
  verifyFunction: 'em-play-verify',
  androidPackage: 'com.example.app',
);

List<CourseCard> _cards() => [
      for (var s = 1; s <= 2; s++)
        for (var i = 0; i < 60; i++)
          CourseCard(
            id: 'p$s-$i',
            section: s,
            topic: 'T${i ~/ 10}',
            kind: i % 15 == 0 ? CardKind.math : CardKind.fact,
            prompt: 'Question $i',
            answer: 'Answer $i',
            why: 'Because $i',
            source: i < 12 ? 'BEE 2025 P$s Q${i + 1}; BEE 2024 P$s S$i' : null,
            order: i,
          ),
    ];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('each feature opens in exactly one plan and every plan above it', () {
    expect(PlanFeature.addedBy(PlanTier.basic), [PlanFeature.allCards, PlanFeature.dayQuiz]);
    expect(PlanFeature.addedBy(PlanTier.standard), [PlanFeature.modelTests, PlanFeature.revision, PlanFeature.mistakes]);
    expect(PlanFeature.addedBy(PlanTier.premium), [
      PlanFeature.aiHelp,
      PlanFeature.cram,
      PlanFeature.stepByStep,
      PlanFeature.pastPapers,
      PlanFeature.reports,
    ]);
    for (final f in PlanFeature.values) {
      expect(f.openIn(PlanTier.free), isFalse);
      expect(f.openIn(PlanTier.premium), isTrue);
    }
    expect(PlanFeature.modelTests.openIn(PlanTier.basic), isFalse);
    expect(PlanFeature.modelTests.openIn(PlanTier.standard), isTrue);
  });

  test('monthly products and coupon prices', () {
    expect(pricing.productFor(PlanTier.premium), 'sub_premium');
    expect(pricing.productFor(PlanTier.basic, pct: 50), 'sub_basic:off50');
    expect(pricing.products, {'sub_basic', 'sub_standard', 'sub_premium'});
    expect(CoursePricing.tierOf('sub_standard'), PlanTier.standard);
    expect(CoursePricing.tierOf('sub_standard:off25'), PlanTier.standard);
    expect(CoursePricing.tierOf('plan_basic'), isNull);
    expect(CoursePricing.tierOf('paper_1'), isNull);
    expect(pricing.discounted(499, 10), 449);
    expect(pricing.manageUri('sub_basic').toString(),
        'https://play.google.com/store/account/subscriptions?sku=sub_basic&package=com.example.app');
    expect(CoursePricing.format('₹', 1499), '₹1,499');
  });

  test('every plan shows its monthly price; a coupon changes the first month only', () async {
    final a = PlanAccess(pricing: pricing, client: null, storageKey: 't');
    await a.start();
    expect(a.tier, PlanTier.free);
    expect(a.offers, CoursePricing.paid);
    expect(a.firstPrice(PlanTier.premium), '₹499');
    a.setCouponForTest(50, 'HALF');
    expect(a.firstPrice(PlanTier.basic), '₹100');
    expect(a.listPrice(PlanTier.basic), '₹199');

    await a.setTierForTest(PlanTier.basic);
    expect(a.offers, [PlanTier.standard, PlanTier.premium]);
    expect(a.firstPrice(PlanTier.standard), '₹449', reason: 'coupons are for new plans');
    expect(await a.buy(PlanTier.premium), contains('Sign in'));
  });

  test('a subscription survives a restart and closes when payment stops', () async {
    Map plan(Duration left) => {
          'tier': 3,
          'lasting': 0,
          'until': DateTime.now().add(left).toUtc().toIso8601String(),
          'renews': true,
          'product': 'sub_premium',
        };
    final a = PlanAccess(pricing: pricing, client: null, storageKey: 't');
    await a.setPlanForTest(plan(const Duration(days: 20)));

    final b = PlanAccess(pricing: pricing, client: null, storageKey: 't');
    await b.start();
    expect(b.tier, PlanTier.premium);
    expect(b.renews, isTrue);
    expect(b.until, isNotNull);
    expect(b.manageUri!.queryParameters['sku'], 'sub_premium');

    // Offline just after the date: still open for the grace days.
    await b.setPlanForTest(plan(const Duration(days: -2)));
    expect(b.tier, PlanTier.premium);
    await b.setPlanForTest(plan(const Duration(days: -4)));
    expect(b.tier, PlanTier.free);
    expect(b.until, isNull);
    expect(b.offers, CoursePricing.paid);

    // An opening code has no end date.
    await b.setPlanForTest({...plan(const Duration(days: -4)), 'lasting': 2});
    expect(b.tier, PlanTier.standard);
  });

  group('practice', () {
    const q = QuizBuilder();

    test('questions use three distractors from the same paper', () {
      final cards = _cards();
      final question = q.question(cards[1], cards, math.Random(1))!;
      expect(question.options.length, 4);
      expect(question.options.toSet().length, 4);
      expect(question.options[question.correct], 'Answer 1');
    });

    test('a model test covers one paper with up to 50 questions', () {
      final cards = _cards();
      final test = q.modelTest(section: 2, pool: cards, seen: const {}, seed: 3)!;
      expect(test.kind, QuizKind.model);
      expect(test.minutes, 60);
      expect(test.questions.length, 50);
      expect(test.questions.every((x) => x.cardId.startsWith('p2-')), isTrue);
      expect(test.questions.map((x) => x.cardId).toSet().length, 50);
    });

    test('past papers are grouped by year and paper, newest first', () {
      final sets = q.pastPapers(_cards());
      expect([for (final s in sets) s.key], ['2025-1', '2025-2', '2024-1', '2024-2']);
      expect(sets.first.cardIds.first, 'p1-0');
      expect(sets.first.cardIds.length, 12);
    });
  });
}
