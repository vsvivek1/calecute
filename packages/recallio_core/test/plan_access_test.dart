import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:recallio_core/recallio_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

const pricing = CoursePricing(
  freeCardsPerSection: 20,
  prices: {PlanTier.basic: 199, PlanTier.standard: 449, PlanTier.premium: 499},
  myPlanRpc: 'em_my_plan',
  applyCouponRpc: 'em_apply_coupon',
  verifyFunction: 'em-play-verify',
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

  test('products, upgrade prices and coupon prices', () {
    expect(pricing.productFor(PlanTier.premium), 'plan_premium');
    expect(pricing.productFor(PlanTier.basic, pct: 50), 'plan_basic_off50');
    expect(pricing.productFor(PlanTier.premium, from: PlanTier.standard), 'up_standard_premium');
    expect(pricing.productFor(PlanTier.premium, from: PlanTier.basic, pct: 50), 'up_basic_premium');
    expect(CoursePricing.tierOf('plan_standard_off25'), PlanTier.standard);
    expect(CoursePricing.tierOf('up_basic_premium'), PlanTier.premium);
    expect(CoursePricing.tierOf('paper_1'), isNull);
    expect(pricing.upgradePrice(PlanTier.basic, PlanTier.standard), 250);
    expect(pricing.upgradePrice(PlanTier.basic, PlanTier.premium), 300);
    expect(pricing.upgradePrice(PlanTier.standard, PlanTier.premium), 50);
    expect(pricing.discounted(499, 10), 449);
    expect(CoursePricing.format('₹', 1499), '₹1,499');
  });

  test('the learner sees their own price for each plan', () async {
    final a = PlanAccess(pricing: pricing, client: null, storageKey: 't');
    await a.start();
    expect(a.tier, PlanTier.free);
    expect(a.offers, CoursePricing.paid);
    expect(a.payPrice(PlanTier.premium), '₹499');
    a.setCouponForTest(50, 'HALF');
    expect(a.payPrice(PlanTier.basic), '₹100');
    a.removeCoupon();

    await a.setTierForTest(PlanTier.basic);
    expect(a.offers, [PlanTier.standard, PlanTier.premium]);
    expect(a.payPrice(PlanTier.standard), '₹250');
    expect(a.payPrice(PlanTier.premium), '₹300');
    expect(a.listPrice(PlanTier.premium), '₹499');
    expect(await a.buy(PlanTier.premium), contains('Sign in'));

    // The plan survives a restart on the device.
    final b = PlanAccess(pricing: pricing, client: null, storageKey: 't');
    await b.start();
    expect(b.tier, PlanTier.basic);
  });

  test('the one-time price is also shown per month until the exam', () async {
    final now = DateTime(2026, 12, 20);
    final exam = DateTime(2027, 9, 24);
    final a = PlanAccess(pricing: pricing, client: null, storageKey: 't');
    await a.start();
    String? per(PlanTier t) => a.payPerMonth(t, now: now, exam: exam);
    expect([for (final t in CoursePricing.paid) per(t)], ['₹22', '₹49', '₹55']);
    a.setCouponForTest(50, 'HALF');
    expect(per(PlanTier.basic), '₹11');
    await a.setTierForTest(PlanTier.basic);
    expect(per(PlanTier.premium), '₹33', reason: 'an upgrade costs the difference');
    expect(a.payPerMonth(PlanTier.premium, now: DateTime(2027, 8, 20), exam: exam), isNull);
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
