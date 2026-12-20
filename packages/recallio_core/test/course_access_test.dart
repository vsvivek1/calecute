import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:recallio_core/recallio_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

const pricing = CoursePricing(
  freeCardsPerSection: 20,
  price: 999,
  myCourseRpc: 'em_my_course',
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

  test('one product, with a product for each coupon', () {
    expect(CoursePricing.productFor(0), 'full_course');
    expect(CoursePricing.productFor(50), 'full_course_off50');
    expect([for (final p in CoursePricing.discounts) pricing.discounted(p)], [899, 749, 500, 250, 100, 10]);
    expect(CoursePricing.format('₹', 1499), '₹1,499');
  });

  test('the learner sees one price, less any coupon', () async {
    final a = CourseAccess(pricing: pricing, client: null, storageKey: 't');
    await a.start();
    expect(a.unlocked, isFalse);
    expect(a.payPrice, '₹999');
    a.setCouponForTest(50, 'HALF');
    expect(a.payPrice, '₹500');
    expect(a.listPrice, '₹999');
    expect(await a.buy(), contains('Sign in'));

    // What was bought survives a restart on the device.
    await a.setUnlockedForTest(true);
    final b = CourseAccess(pricing: pricing, client: null, storageKey: 't');
    await b.start();
    expect(b.unlocked, isTrue);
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
