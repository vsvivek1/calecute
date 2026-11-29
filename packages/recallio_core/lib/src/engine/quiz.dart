import 'dart:math' as math;

import '../model/card.dart';

/// One objective question built from a fact card: its own answer plus three
/// answers from other cards on the same topic (or paper) as distractors.
class QuizQuestion {
  const QuizQuestion({required this.cardId, required this.prompt, required this.options, required this.correct, this.why});
  final String cardId;
  final String prompt;
  final List<String> options;

  /// Index of the right option.
  final int correct;
  final String? why;
}

enum QuizKind {
  /// A few questions on the cards studied today.
  day,

  /// A full objective paper, timed.
  model,
}

class Quiz {
  const Quiz({required this.kind, required this.questions, this.section, this.minutes});
  final QuizKind kind;
  final List<QuizQuestion> questions;

  /// The paper of a model test.
  final int? section;

  /// Time limit of a model test.
  final int? minutes;
}

/// A finished model test, kept on the device for the next one's spacing.
class TestResult {
  const TestResult({required this.section, required this.at, required this.score, required this.total});
  final int section;
  final DateTime at;
  final int score;
  final int total;

  Map<String, dynamic> toJson() => {'s': section, 'at': at.toUtc().toIso8601String(), 'sc': score, 'n': total};
  factory TestResult.fromJson(Map<String, dynamic> j) => TestResult(
        section: j['s'] as int,
        at: DateTime.parse(j['at'] as String),
        score: j['sc'] as int,
        total: j['n'] as int,
      );
}

/// Questions from one past BEE paper (one exam year and paper), each with
/// the card that answers it.
class PastPaperSet {
  const PastPaperSet({required this.year, required this.section, required this.cardIds});
  final int year;
  final int section;
  final List<String> cardIds;

  String get key => '$year-$section';
}

class QuizBuilder {
  const QuizBuilder();

  static const dayQuizSize = 5;
  static const modelTestSize = 50;
  static const modelTestMinutes = 60;
  static const pastPaperPart = 10;

  /// Builds a question for [card], or null when no distractors can be found.
  QuizQuestion? question(CourseCard card, List<CourseCard> pool, math.Random rnd) {
    if (card.kind != CardKind.fact || card.answer.trim().isEmpty) return null;
    String norm(String s) => s.trim().toLowerCase();
    final right = norm(card.answer);
    final used = {right};
    List<String> from(Iterable<CourseCard> cs) {
      final list = [
        for (final c in cs)
          if (c.id != card.id && c.kind == CardKind.fact && c.answer.trim().isNotEmpty) c.answer,
      ]..shuffle(rnd);
      return [
        for (final a in list)
          if (used.add(norm(a))) a,
      ];
    }

    final wrong = [
      ...from(pool.where((c) => c.topic == card.topic)),
      ...from(pool.where((c) => c.section == card.section && c.topic != card.topic)),
    ].take(3).toList();
    if (wrong.length < 3) return null;
    final options = [card.answer, ...wrong]..shuffle(rnd);
    return QuizQuestion(
      cardId: card.id,
      prompt: card.prompt,
      options: options,
      correct: options.indexOf(card.answer),
      why: card.why,
    );
  }

  /// Day quiz: up to five fact cards studied today, mixed.
  Quiz? dayQuiz({required List<CourseCard> studiedToday, required List<CourseCard> pool, required int seed}) {
    final rnd = math.Random(seed);
    final picks = [for (final c in studiedToday) if (c.kind == CardKind.fact) c]..shuffle(rnd);
    final qs = <QuizQuestion>[];
    for (final c in picks) {
      final q = question(c, pool, rnd);
      if (q != null) qs.add(q);
      if (qs.length == dayQuizSize) break;
    }
    if (qs.length < 3) return null;
    return Quiz(kind: QuizKind.day, questions: qs);
  }

  /// Model test: [modelTestSize] objective questions across one paper's
  /// topics, cards already studied first, then the rest of the paper.
  Quiz? modelTest({
    required int section,
    required List<CourseCard> pool,
    required Set<String> seen,
    required int seed,
  }) {
    final rnd = math.Random(seed);
    final paper = [for (final c in pool) if (c.section == section && c.kind == CardKind.fact) c];
    if (paper.length < 10) return null;
    // Round-robin over topics so the test covers the whole paper.
    final byTopic = <String, List<CourseCard>>{};
    for (final c in paper) {
      (byTopic[c.topic] ??= []).add(c);
    }
    for (final l in byTopic.values) {
      l.shuffle(rnd);
      l.sort((a, b) => (seen.contains(a.id) ? 0 : 1).compareTo(seen.contains(b.id) ? 0 : 1));
    }
    final topics = byTopic.keys.toList()..shuffle(rnd);
    final order = <CourseCard>[];
    var i = 0;
    while (order.length < paper.length) {
      final l = byTopic[topics[i % topics.length]]!;
      if (l.isNotEmpty) order.add(l.removeAt(0));
      i++;
    }
    final qs = <QuizQuestion>[];
    for (final c in order) {
      final q = question(c, pool, rnd);
      if (q != null) qs.add(q);
      if (qs.length == modelTestSize) break;
    }
    if (qs.length < 10) return null;
    return Quiz(kind: QuizKind.model, questions: qs, section: section, minutes: modelTestMinutes);
  }

  static final _source = RegExp(r'BEE\s+(\d{4})\s+P([1-4])\s*([A-Z]*)\s*(\d+)?');

  /// Past BEE papers named in the cards' sources, newest first. A card that
  /// answers a question in several papers appears in each.
  List<PastPaperSet> pastPapers(List<CourseCard> cards) {
    final sets = <String, List<(String, int, String)>>{};
    for (final c in cards) {
      final src = c.source;
      if (src == null) continue;
      for (final part in src.split(';')) {
        final m = _source.firstMatch(part);
        if (m == null) continue;
        final key = '${m.group(1)}-${m.group(2)}';
        final list = sets[key] ??= [];
        if (list.any((e) => e.$1 == c.id)) continue;
        list.add((c.id, int.tryParse(m.group(4) ?? '') ?? 0, m.group(3) ?? ''));
      }
    }
    final out = [
      for (final e in sets.entries)
        PastPaperSet(
          year: int.parse(e.key.split('-')[0]),
          section: int.parse(e.key.split('-')[1]),
          cardIds: [
            for (final q in (e.value..sort((a, b) => a.$3 != b.$3 ? a.$3.compareTo(b.$3) : a.$2.compareTo(b.$2))))
              q.$1,
          ],
        ),
    ]..sort((a, b) => a.year != b.year ? b.year.compareTo(a.year) : a.section.compareTo(b.section));
    return out;
  }
}
