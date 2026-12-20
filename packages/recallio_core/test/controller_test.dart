import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recallio_core/recallio_core.dart';
import 'package:recallio_core/src/ui/unlock.dart';
import 'package:shared_preferences/shared_preferences.dart';

CourseConfig _config(DateTime exam) => CourseConfig(
      id: 'test',
      appName: 'Test',
      tagline: '',
      sections: const [CourseSection(id: 1, name: 'Paper 1', short: 'P1'), CourseSection(id: 2, name: 'Paper 2', short: 'P2')],
      exam: ExamInfo(name: 'Exam', date: exam, official: false, source: 'test', checkedOn: DateTime(2026)),
      syncRpc: 'x',
      deleteRpc: 'y',
      androidRedirect: 'x://y',
      privacyUrl: 'https://a',
      termsUrl: 'https://a',
      deleteAccountUrl: 'https://a',
      inviteUrl: 'https://a',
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
            highYield: i % 4 == 0,
            order: i,
          ),
    ];

void main() {
  late DateTime now;
  Future<StudyController> make() async {
    final store = await LocalStore.open('test');
    final c = StudyController(
      config: _config(DateTime(2026, 11, 20)),
      library: CourseLibrary(_cards()),
      store: store,
      clock: () => now,
    );
    await c.start();
    return c;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 11, 1, 9);
  });

  test('onboarding, a full sitting, and resume after restart', () async {
    var c = await make();
    expect(c.home, HomeKind.empty);
    await c.finishOnboarding(LearnerSettings(sections: [1, 2]));
    expect(c.home, HomeKind.ready);
    expect(c.plan.quota, greaterThan(0));

    await c.startSitting();
    final s = c.sitting!;
    expect(s.items, isNotEmpty);
    final slots = s.items.fold<int>(0, (n, i) => n + (c.library.byId[i.cardId]!.kind.isLong ? 2 : 1));
    expect(slots, lessThanOrEqualTo(10));

    // Rate two cards, then "kill" the app: the same sitting resumes.
    await c.rate(StudyRating.understood, 12);
    await c.saveScreen(1, 5);
    final third = c.sitting!.current!.cardId;
    c = await make();
    expect(c.sitting!.index, 1);
    expect(c.sitting!.current!.cardId, third);
    expect(c.sitting!.screen, 1);
    expect(c.today.done, 1);

    while (c.sitting != null) {
      await c.rate(StudyRating.understood, 10);
    }
    expect(c.today.sittingsDone, 1);
    expect(c.home, anyOf(HomeKind.sittingDone, HomeKind.quotaComplete));
    expect(c.store.log.length, greaterThanOrEqualTo(s.items.length));
  });

  test("Didn't get it returns once at the end of the sitting", () async {
    final c = await make();
    await c.finishOnboarding(LearnerSettings(sections: [1]));
    await c.startSitting();
    final first = c.sitting!.current!.cardId;
    final before = c.sitting!.items.length;
    await c.rate(StudyRating.didntGet, 10);
    final after = c.sitting!.items.length;
    if (after > before) {
      expect(c.sitting!.items.last.cardId, first);
    } else {
      expect(c.today.againToday, contains(first));
    }
  });

  test('a new day resets counters and drops an old sitting', () async {
    final c = await make();
    await c.finishOnboarding(LearnerSettings(sections: [1]));
    await c.startSitting();
    await c.rate(StudyRating.simple, 10);
    now = now.add(const Duration(days: 1));
    c.resume();
    expect(c.today.done, 0);
    expect(c.sitting, isNull);
  });

  test('bonus opens 90 minutes after the last sitting', () async {
    final c = await make();
    await c.finishOnboarding(LearnerSettings(sections: [1], minutesPerDay: 15));
    while (!c.plan.complete) {
      await c.startSitting();
      while (c.sitting != null) {
        await c.rate(StudyRating.understood, 10);
      }
    }
    expect(c.home, HomeKind.quotaComplete);
    final opens = c.bonusOpensAt!;
    expect(opens.difference(now).inMinutes, 90);
    expect(c.bonusOpenNow, isFalse);
    now = now.add(const Duration(minutes: 91));
    expect(c.bonusOpenNow, isTrue);
  });

  test('before buying only the free cards are offered; buying opens every card', () async {
    final store = await LocalStore.open('test');
    final access = CourseAccess(
      pricing: const CoursePricing(
        freeCardsPerSection: 5,
        price: 999,
        myCourseRpc: 'a',
        applyCouponRpc: 'b',
        verifyFunction: 'c',
      ),
      client: null,
      storageKey: 'test',
    );
    await access.start();
    final base = _config(DateTime(2026, 11, 20));
    final config = CourseConfig(
      id: base.id,
      appName: base.appName,
      tagline: base.tagline,
      sections: base.sections,
      exam: base.exam,
      syncRpc: base.syncRpc,
      deleteRpc: base.deleteRpc,
      androidRedirect: base.androidRedirect,
      privacyUrl: base.privacyUrl,
      termsUrl: base.termsUrl,
      deleteAccountUrl: base.deleteAccountUrl,
      inviteUrl: base.inviteUrl,
      pricing: access.pricing,
    );
    final c = StudyController(
      config: config,
      library: CourseLibrary(_cards()),
      store: store,
      access: access,
      clock: () => now,
    );
    await c.start();
    await c.finishOnboarding(LearnerSettings(sections: [1]));
    expect(c.onFreeCards, isTrue);
    expect(c.freeLeft(1), 5);

    // Study everything on offer: never more than the 5 free cards.
    final seen = <String>{};
    for (var day = 0; day < 5; day++) {
      now = DateTime(2026, 11, 1 + day, 9);
      c.resume();
      for (var k = 0; k < 4 && c.home != HomeKind.quotaComplete; k++) {
        await c.startSitting();
        if (c.sitting == null) break;
        while (c.sitting != null) {
          seen.add(c.sitting!.current!.cardId);
          await c.rate(StudyRating.understood, 10);
        }
      }
    }
    expect(seen.length, lessThanOrEqualTo(5));
    expect(seen.every((id) => ['p1-0', 'p1-1', 'p1-2', 'p1-3', 'p1-4'].contains(id)), isTrue);
    expect(c.freeLeft(1), 0);

    expect(c.unlocked, isFalse);
    await access.setUnlockedForTest(true);
    expect(c.onFreeCards, isFalse);
    expect(c.freeLeft(1), greaterThan(40));
  });

  test('every learner starts on a 100-day plan and can stretch it', () async {
    final store = await LocalStore.open('test');
    final c = StudyController(
      config: _config(DateTime(2027, 9, 24)),
      library: CourseLibrary(_cards()),
      store: store,
      clock: () => now,
    );
    await c.start();
    await c.finishOnboarding(LearnerSettings(sections: [1, 2]));
    expect(c.settings.planDays, 100);
    expect(c.finishBy, DateTime(2027, 2, 9));
    expect(c.plan.finishBy, DateTime(2027, 2, 9));
    // Two papers: the daily time grows to fit.
    expect(c.settings.minutesPerDay, greaterThanOrEqualTo(30));
    final hundred = c.plan.newPerDay;

    now = DateTime(2026, 12, 1, 9);
    await c.reschedule(200);
    expect(c.finishBy, DateTime(2027, 6, 19));
    expect(c.plan.newPerDay, lessThan(hundred));

    await c.reschedule(0);
    expect(c.finishBy, isNull);
  });

  test('the full course opens cram, the day quiz and mistakes, and outlasts the exam date', () async {
    final store = await LocalStore.open('test');
    final access = CourseAccess(
      pricing: const CoursePricing(
        freeCardsPerSection: 5,
        price: 999,
        myCourseRpc: 'a',
        applyCouponRpc: 'b',
        verifyFunction: 'c',
      ),
      client: null,
      storageKey: 'test',
    );
    await access.start();
    final base = _config(DateTime(2026, 11, 3));
    final config = CourseConfig(
      id: base.id,
      appName: base.appName,
      tagline: base.tagline,
      sections: base.sections,
      exam: base.exam,
      syncRpc: base.syncRpc,
      deleteRpc: base.deleteRpc,
      androidRedirect: base.androidRedirect,
      privacyUrl: base.privacyUrl,
      termsUrl: base.termsUrl,
      deleteAccountUrl: base.deleteAccountUrl,
      inviteUrl: base.inviteUrl,
      pricing: access.pricing,
    );
    final c = StudyController(config: config, library: CourseLibrary(_cards()), store: store, access: access, clock: () => now);
    await c.start();
    await c.finishOnboarding(LearnerSettings(sections: [1]));

    // Two days before the exam: cram only with the full course.
    expect(c.plan.mode, DayMode.normal);
    await access.setUnlockedForTest(true);
    expect(c.plan.mode, DayMode.cram);

    // The exam passes: the course stays open, and a new date restarts study.
    now = DateTime(2026, 11, 10, 9);
    c.resume();
    expect(c.unlocked, isTrue);
    await c.updateSettings((x) => x.examDate = DateTime(2027, 3, 1));
    await c.reschedule(5);
    expect(c.plan.mode, DayMode.normal);
    var first = true;
    for (var k = 0; k < 6 && c.home != HomeKind.quotaComplete; k++) {
      await c.startSitting();
      while (c.sitting != null) {
        await c.rate(first ? StudyRating.didntGet : StudyRating.understood, 10);
        first = false;
      }
    }
    final quiz = c.dayQuiz;
    expect(quiz, isNotNull);
    expect(c.mistakes, isNotEmpty);

    // Every answer wrong: all join the mistakes list; the quiz is done today.
    await c.finishQuiz(quiz!, List.filled(quiz.questions.length, -1));
    expect(c.dayQuiz, isNull);
    expect(c.mistakes.length, greaterThanOrEqualTo(quiz.questions.length));

    // Understood takes a card off the list.
    final before = c.mistakes.length;
    await c.startMistakes();
    expect(c.sitting!.fixMistakes, isTrue);
    await c.rate(StudyRating.understood, 10);
    expect(c.mistakes.length, before - 1);
  });

  testWidgets('the course sheet shows one price and fits a small phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await LocalStore.open('test');
    final access = CourseAccess(
      pricing: const CoursePricing(
        freeCardsPerSection: 5,
        price: 999,
        myCourseRpc: 'a',
        applyCouponRpc: 'b',
        verifyFunction: 'c',
      ),
      client: null,
      storageKey: 'test',
    );
    final c = StudyController(
        config: _config(DateTime(2027, 9, 24)), library: CourseLibrary(_cards()), store: store, access: access, clock: () => now);
    for (final lang in ['en', 'ml']) {
      await tester.pumpWidget(MaterialApp(
        home: TScope(t: T(lang), child: Scaffold(body: CourseView(controller: c))),
      ));
      await tester.scrollUntilVisible(find.text('₹999'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('₹999'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
