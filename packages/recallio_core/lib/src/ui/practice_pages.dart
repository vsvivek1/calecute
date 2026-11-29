import 'dart:async';

import 'package:flutter/material.dart';

import '../access/plans.dart';
import '../data/auth.dart';
import '../engine/quiz.dart';
import '../model/card.dart';
import '../study/study_controller.dart';
import 'strings.dart';
import 'unlock.dart';

/// Cards for the home view once today's quota is complete: day quiz, model
/// test, past paper, mistakes, and one note on what the next plan adds.
List<Widget> practiceCards(BuildContext context, StudyController c, AuthGateway? auth) {
  final t = T.of(context);
  if (c.config.pricing == null && c.access == null) return const [];
  final out = <Widget>[];

  final quiz = c.dayQuiz;
  if (quiz != null) {
    out.add(_PracticeCard(
      icon: Icons.quiz_outlined,
      title: t.dayQuizTitle,
      body: t.dayQuizBody(quiz.questions.length),
      action: t.startQuiz,
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuizPage(controller: c, quiz: quiz))),
    ));
  }

  final paper = c.modelTestPaper;
  if (paper != null) {
    final test = c.modelTest(paper);
    if (test != null) {
      final last = [for (final r in c.practice.tests) if (r.section == paper) r];
      out.add(_PracticeCard(
        icon: Icons.assignment_outlined,
        title: t.modelTestTitle(c.config.section(paper).short),
        body: [
          t.modelTestBody(test.questions.length, test.minutes ?? QuizBuilder.modelTestMinutes),
          if (last.isNotEmpty) t.lastTest(last.last.score, last.last.total),
        ].join('\n'),
        action: t.startTest,
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuizPage(controller: c, quiz: test))),
      ));
    }
  }

  final part = c.pastPaperPart;
  if (part != null && part.cards.isNotEmpty) {
    out.add(_PracticeCard(
      icon: Icons.history_edu_outlined,
      title: t.pastPaperTitle(part.set.year, c.config.section(part.set.section).short),
      body: t.pastPaperBody(part.from + 1, part.from + part.cards.length, part.set.cardIds.length),
      action: t.startPastPaper,
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => PastPaperPage(controller: c, set: part.set, from: part.from, cards: part.cards),
          )),
    ));
  }

  final mistakes = c.mistakes;
  if (c.has(PlanFeature.mistakes) && mistakes.isNotEmpty) {
    out.add(_PracticeCard(
      icon: Icons.build_circle_outlined,
      title: t.mistakesTitle(mistakes.length),
      body: t.mistakesBody,
      action: t.fixMistakes,
      onTap: c.startMistakes,
    ));
  }

  // Paid plans below Premium see, once, what the next plan adds.
  if (c.access != null && c.tier != PlanTier.free && c.tier != PlanTier.premium) {
    final next = PlanTier.values[c.tier.index + 1];
    out.add(LockedFeatureCard(
      controller: c,
      auth: auth,
      text: '${t.upsellTitle(next)}: ${[for (final f in PlanFeature.addedBy(next)) t.featureName(f)].join(' · ')}',
    ));
  }
  return out;
}

class _PracticeCard extends StatelessWidget {
  const _PracticeCard({required this.icon, required this.title, required this.body, required this.action, required this.onTap});
  final IconData icon;
  final String title;
  final String body;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: s.secondaryContainer.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: s.onSecondaryContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 6),
          Text(body, style: const TextStyle(height: 1.4)),
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: onTap, child: Text(action)),
        ]),
      ),
    );
  }
}

/// A day quiz (answer shown after each question) or a timed model test
/// (answers shown at the end). One question at a time; there is no going
/// back to change an answer.
class QuizPage extends StatefulWidget {
  const QuizPage({super.key, required this.controller, required this.quiz});
  final StudyController controller;
  final Quiz quiz;

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  late final List<int> _answers = List.filled(widget.quiz.questions.length, -1);
  int _i = 0;
  int? _picked;
  bool _revealed = false;
  bool _finished = false;
  Timer? _timer;
  late int _secondsLeft = (widget.quiz.minutes ?? 0) * 60;

  bool get _timed => widget.quiz.kind == QuizKind.model;

  @override
  void initState() {
    super.initState();
    if (_timed) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _finished) return;
        setState(() => _secondsLeft--);
        if (_secondsLeft <= 0) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T.of(context).timeUp)));
          _finish();
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_finished) return;
    _timer?.cancel();
    if (_picked != null) _answers[_i] = _picked!;
    setState(() => _finished = true);
    await widget.controller.finishQuiz(widget.quiz, _answers);
  }

  void _next() {
    _answers[_i] = _picked ?? -1;
    if (_i + 1 >= widget.quiz.questions.length) {
      _finish();
      return;
    }
    setState(() {
      _i++;
      _picked = null;
      _revealed = false;
    });
  }

  Future<bool> _confirmLeave() async {
    if (_finished) return true;
    final t = T.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        content: Text(t.leaveTest),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t.stay)),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t.leave)),
        ],
      ),
    );
    if (ok == true) await _finish();
    return ok == true;
  }

  String _clock(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final q = widget.quiz;
    final title = q.kind == QuizKind.day
        ? t.dayQuizTitle
        : t.modelTestTitle(widget.controller.config.section(q.section ?? 1).short);
    return PopScope(
      canPop: _finished,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmLeave() && mounted) nav.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [
            if (_timed && !_finished)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(child: Text(t.timeLeft(_clock(_secondsLeft.clamp(0, 1 << 30))))),
              ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _finished ? _results(t) : _question(t),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _question(T t) {
    final q = widget.quiz.questions[_i];
    final s = Theme.of(context).colorScheme;
    final instant = widget.quiz.kind == QuizKind.day;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(t.questionOf(_i + 1, widget.quiz.questions.length), style: TextStyle(color: s.onSurfaceVariant)),
      const SizedBox(height: 4),
      LinearProgressIndicator(value: _i / widget.quiz.questions.length, minHeight: 4),
      const SizedBox(height: 16),
      Expanded(
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(q.prompt, style: Theme.of(context).textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w700, height: 1.3)),
            const SizedBox(height: 16),
            for (final (i, o) in q.options.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _Option(
                  text: o,
                  selected: _picked == i,
                  state: !_revealed
                      ? null
                      : i == q.correct
                          ? true
                          : (_picked == i ? false : null),
                  onTap: _revealed ? null : () => setState(() => _picked = i),
                ),
              ),
            if (_revealed && q.why != null && q.why!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(q.why!, style: const TextStyle(height: 1.45)),
            ],
          ]),
        ),
      ),
      const SizedBox(height: 12),
      if (instant && !_revealed)
        FilledButton(
          onPressed: _picked == null ? null : () => setState(() => _revealed = true),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(t.showAnswer),
        )
      else
        FilledButton(
          onPressed: _picked == null && instant ? null : _next,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(!instant && _i + 1 == widget.quiz.questions.length ? t.submit : t.nextQuestion),
        ),
    ]);
  }

  Widget _results(T t) {
    final q = widget.quiz;
    final score = [for (final (i, qq) in q.questions.indexed) if (_answers[i] == qq.correct) 1].length;
    final wrong = [for (final (i, qq) in q.questions.indexed) if (_answers[i] != qq.correct) (qq, _answers[i])];
    return ListView(children: [
      Text(t.scoreLine(score, q.questions.length),
          style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      if (wrong.isNotEmpty) Text(t.wrongGoToMistakes),
      const SizedBox(height: 16),
      for (final (qq, a) in wrong)
        Card(
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(qq.prompt, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              if (a >= 0) Text('✗ ${qq.options[a]}', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              Text('✓ ${qq.options[qq.correct]}'),
            ]),
          ),
        ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: Text(t.done),
      ),
    ]);
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.text, required this.selected, required this.state, required this.onTap});
  final String text;
  final bool selected;

  /// true = the right answer, false = picked and wrong, null = plain.
  final bool? state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final color = switch (state) {
      true => Colors.green.shade600,
      false => s.error,
      null => selected ? s.primary : s.outlineVariant,
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          border: Border.all(color: color, width: selected || state != null ? 2 : 1),
          borderRadius: BorderRadius.circular(14),
          color: selected ? s.primaryContainer.withValues(alpha: 0.35) : null,
        ),
        child: Text(text, style: const TextStyle(fontSize: 16, height: 1.35)),
      ),
    );
  }
}

/// One part of a past paper: each question, then its answer (with the
/// working for a numerical), marked by the learner.
class PastPaperPage extends StatefulWidget {
  const PastPaperPage({super.key, required this.controller, required this.set, required this.from, required this.cards});
  final StudyController controller;
  final PastPaperSet set;
  final int from;
  final List<CourseCard> cards;

  @override
  State<PastPaperPage> createState() => _PastPaperPageState();
}

class _PastPaperPageState extends State<PastPaperPage> {
  int _i = 0;
  bool _shown = false;
  final _missed = <String>[];

  Future<void> _mark(bool right) async {
    final c = widget.cards[_i];
    if (!right) _missed.add(c.id);
    if (_i + 1 >= widget.cards.length) {
      await widget.controller.finishPastPart(widget.set, widget.from + widget.cards.length, _missed);
      if (mounted) Navigator.of(context).pop();
      return;
    }
    setState(() {
      _i++;
      _shown = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final c = widget.cards[_i];
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyLarge!.copyWith(fontSize: 17, height: 1.45);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.pastPaperTitle(widget.set.year, widget.controller.config.section(widget.set.section).short)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t.questionOf(widget.from + _i + 1, widget.set.cardIds.length),
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.prompt, style: theme.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w700, height: 1.3)),
                      if (c.source != null) ...[
                        const SizedBox(height: 8),
                        Text(t.askedIn(c.source!), style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                      ],
                      if (_shown) ...[
                        const SizedBox(height: 16),
                        for (final (i, s) in c.steps.indexed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text('${i + 1}. ${s.text}${s.answer == null ? '' : '\n   ${s.answer}'}', style: body),
                          ),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            border: Border.all(color: theme.colorScheme.primary, width: 1.5),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(c.answer, style: body.copyWith(fontWeight: FontWeight.w700)),
                        ),
                        if (c.why != null && c.why!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(c.why!, style: body),
                        ],
                      ],
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                if (!_shown)
                  FilledButton(
                    onPressed: () => setState(() => _shown = true),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    child: Text(c.kind == CardKind.fact ? t.showAnswer : t.showWorking),
                  )
                else
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _mark(false),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                        child: Text(t.missedIt),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _mark(true),
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                        child: Text(t.gotItRight),
                      ),
                    ),
                  ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
