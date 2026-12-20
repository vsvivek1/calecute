import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../model/card.dart';
import '../study/study_controller.dart';
import 'strings.dart';

/// Full course: ask AI about the card on screen. The question goes to the
/// course's Edge Function (the AI key never lives in the app), which checks
/// the plan and a daily limit. Every answer has a Report button.
Future<void> showDoubtSheet(BuildContext context, StudyController c, CourseCard card) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: _DoubtView(controller: c, card: card),
    ),
  );
}

class _DoubtView extends StatefulWidget {
  const _DoubtView({required this.controller, required this.card});
  final StudyController controller;
  final CourseCard card;

  @override
  State<_DoubtView> createState() => _DoubtViewState();
}

class _DoubtViewState extends State<_DoubtView> {
  final _q = TextEditingController();
  bool _busy = false;
  String? _answer;
  String? _id;
  String? _error;
  bool _reported = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  SupabaseClient? get _client => widget.controller.access?.client;
  String? get _fn => widget.controller.config.pricing?.aiFunction;

  Future<void> _ask() async {
    final t = T.of(context);
    final text = _q.text.trim();
    final client = _client;
    final fn = _fn;
    if (text.isEmpty || client == null || fn == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final card = widget.card;
      final res = await client.functions.invoke(fn, body: {
        'cardId': card.id,
        'topic': card.topic,
        'prompt': card.prompt,
        'answer': card.answer,
        'explain': card.why,
        'steps': [for (final s in card.steps) '${s.text}: ${s.answer ?? ''}'],
        'question': text,
        'lang': widget.controller.settings.language,
      });
      final d = res.data;
      setState(() {
        _answer = d is Map ? d['answer'] as String? : null;
        _id = d is Map ? d['id']?.toString() : null;
        _reported = false;
      });
    } on FunctionException catch (e) {
      final d = e.details;
      setState(() => _error = d is Map && d['error'] is String ? d['error'] as String : t.aiOffline);
    } catch (_) {
      setState(() => _error = t.aiOffline);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _report() async {
    final client = _client;
    final fn = _fn;
    final id = _id;
    if (client == null || fn == null || id == null) return;
    try {
      await client.functions.invoke(fn, body: {'report': id});
    } catch (_) {}
    if (mounted) setState(() => _reported = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final s = Theme.of(context).colorScheme;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        children: [
          Text(t.askDoubt, style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(widget.card.prompt, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: s.onSurfaceVariant)),
          const SizedBox(height: 12),
          TextField(
            controller: _q,
            enabled: !_busy,
            minLines: 2,
            maxLines: 4,
            maxLength: 500,
            decoration: InputDecoration(hintText: t.doubtHint, border: const OutlineInputBorder()),
          ),
          FilledButton(onPressed: _busy ? null : _ask, child: Text(_busy ? t.working : t.ask)),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: s.error)),
          ],
          if (_answer != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: s.secondaryContainer.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(14)),
              child: Text(_answer!, style: const TextStyle(fontSize: 16, height: 1.45)),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: Text(t.aiNote, style: Theme.of(context).textTheme.bodySmall)),
              TextButton.icon(
                onPressed: _reported || _id == null ? null : _report,
                icon: const Icon(Icons.flag_outlined, size: 18),
                label: Text(_reported ? t.reported : t.report),
              ),
            ]),
          ],
        ],
      ),
    );
  }
}
