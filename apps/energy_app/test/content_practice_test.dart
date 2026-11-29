import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:recallio_core/recallio_core.dart';

void main() {
  final raw = jsonDecode(File('assets/content.json').readAsStringSync()) as Map<String, dynamic>;
  final cards = [for (final c in raw['cards'] as List) CourseCard.fromJson((c as Map).cast<String, dynamic>())];
  const q = QuizBuilder();

  test('every paper has a full 50-question model test', () {
    for (var s = 1; s <= 4; s++) {
      final test = q.modelTest(section: s, pool: cards, seen: const {}, seed: s)!;
      expect(test.questions.length, 50, reason: 'paper $s');
      for (final x in test.questions) {
        expect(x.options.toSet().length, 4);
      }
    }
  });

  test('past BEE papers with answers for all four papers', () {
    final sets = q.pastPapers(cards);
    expect({for (final s in sets) s.section}, {1, 2, 3, 4});
    expect(sets.first.year, greaterThanOrEqualTo(2025));
    for (final s in sets) {
      expect(s.cardIds, isNotEmpty);
    }
  });

  test('most fact cards can become a quiz question', () {
    final facts = [for (final c in cards) if (c.kind == CardKind.fact) c];
    final rnd = math.Random(7);
    final ok = facts.where((c) => q.question(c, cards, rnd) != null).length;
    expect(ok / facts.length, greaterThan(0.95));
  });
}
