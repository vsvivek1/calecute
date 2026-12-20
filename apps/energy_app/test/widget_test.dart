import 'package:energy_manager/config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recallio_core/recallio_core.dart';

void main() {
  test('course has four papers and an exam date', () {
    expect(energyCourse.sections.length, 4);
    expect(energyCourse.exam.date.year, greaterThanOrEqualTo(2027));
  });

  test('three plans at the agreed prices, Premium marked best value', () {
    final p = energyCourse.pricing!;
    expect(p.priceOf(PlanTier.basic), 199);
    expect(p.priceOf(PlanTier.standard), 449);
    expect(p.priceOf(PlanTier.premium), 499);
    expect(p.bestValue, PlanTier.premium);
    expect(p.upgradePrice(PlanTier.standard, PlanTier.premium), 50);
    expect(p.aiFunction, 'em-ai-help');
  });
}
