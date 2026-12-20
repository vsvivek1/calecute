import 'package:flutter/material.dart';

import '../access/course_access.dart';
import '../access/pricing.dart';
import '../data/auth.dart';
import '../study/study_controller.dart';
import 'strings.dart';

/// Home-feed card when the free cards of a paper are nearly used up. Shown
/// only between sittings, never inside one.
class UnlockCard extends StatelessWidget {
  const UnlockCard({super.key, required this.controller, required this.section, this.auth});
  final StudyController controller;
  final int section;
  final AuthGateway? auth;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final c = controller;
    final s = Theme.of(context).colorScheme;
    final pr = c.config.pricing!;
    return Card(
      elevation: 0,
      color: s.secondaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.unlockTitle(c.config.section(section).short),
              style: Theme.of(context).textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(t.freeLeftLine(c.freeLeft(section)), style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(t.unlockBody(pr.freeCardsPerSection), style: const TextStyle(height: 1.4)),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => showCourseSheet(context, c, auth),
            icon: const Icon(Icons.lock_open),
            label: Text(t.getCourse(c.access?.payPrice ?? CoursePricing.format(pr.currency, pr.price))),
          ),
        ]),
      ),
    );
  }
}

/// A small card for a feature that opens with the full course.
class LockedFeatureCard extends StatelessWidget {
  const LockedFeatureCard({super.key, required this.controller, required this.text, this.auth});
  final StudyController controller;
  final String text;
  final AuthGateway? auth;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(color: s.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(Icons.lock_outline, color: s.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: s.onSurfaceVariant, height: 1.35))),
        TextButton(onPressed: () => showCourseSheet(context, controller, auth), child: Text(t.seeCourse)),
      ]),
    );
  }
}

/// What the full course opens, its price, a coupon field and Google Play
/// checkout.
Future<void> showCourseSheet(BuildContext context, StudyController controller, AuthGateway? auth) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        maxChildSize: 0.95,
        builder: (context, scroll) => CourseView(controller: controller, auth: auth, scroll: scroll),
      ),
    ),
  );
}

class CourseView extends StatefulWidget {
  const CourseView({super.key, required this.controller, this.auth, this.scroll});
  final StudyController controller;
  final AuthGateway? auth;
  final ScrollController? scroll;

  @override
  State<CourseView> createState() => _CourseViewState();
}

class _CourseViewState extends State<CourseView> {
  final _code = TextEditingController();
  String? _codeError;
  bool _applying = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _apply(CourseAccess a) async {
    final t = T.of(context);
    setState(() {
      _applying = true;
      _codeError = null;
    });
    final r = await a.applyCoupon(_code.text);
    if (!mounted) return;
    setState(() {
      _applying = false;
      _codeError = r.error;
    });
    if (r.unlocked) {
      _snack(t.couponDone);
      Navigator.of(context).maybePop();
    } else if (r.error == null) {
      _code.clear();
    }
  }

  Future<void> _buy(CourseAccess a) async {
    final msg = await a.buy();
    if (!mounted) return;
    if (msg == null) {
      _snack(a.takeMessage() ?? 'Done');
      Navigator.of(context).maybePop();
    } else {
      _snack(msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final a = widget.controller.access!;
    final auth = widget.auth;
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) {
        final busy = a.buying || _applying;
        final theme = Theme.of(context);
        final s = theme.colorScheme;
        return SafeArea(
          child: ListView(
            controller: widget.scroll,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Text(t.fullCourse, style: theme.textTheme.headlineSmall!.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(t.fullCourseNote, style: TextStyle(color: s.onSurfaceVariant)),
              const SizedBox(height: 16),
              for (final f in t.courseFeatures)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.check_circle, size: 20, color: s.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(f, style: const TextStyle(height: 1.3))),
                  ]),
                ),
              const SizedBox(height: 12),
              if (a.unlocked)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(avatar: const Icon(Icons.verified, size: 18), label: Text(t.courseOpen)),
                )
              else ...[
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                  Text(a.payPrice, style: theme.textTheme.headlineMedium!.copyWith(fontWeight: FontWeight.w800)),
                  if (a.discountPct > 0)
                    Text(a.listPrice, style: const TextStyle(decoration: TextDecoration.lineThrough)),
                ]),
                Text(t.payOnce, style: TextStyle(color: s.onSurfaceVariant)),
                const SizedBox(height: 12),
                if (a.signedIn && a.canBuy) ...[
                  FilledButton(
                    onPressed: busy ? null : () => _buy(a),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    child: Text(a.buying ? t.working : t.getCourse(a.payPrice)),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
              if (!a.signedIn) ...[
                Text(t.signInToUnlock),
                const SizedBox(height: 8),
                if (auth != null)
                  FilledButton.icon(onPressed: auth.signIn, icon: const Icon(Icons.login), label: Text(t.signIn)),
                const SizedBox(height: 12),
              ] else if (!a.canBuy) ...[
                Text(t.buyOnAndroid),
                const SizedBox(height: 12),
              ],
              if (a.signedIn && !a.unlocked) ...[
                if (a.coupon != null)
                  Row(children: [
                    const Icon(Icons.local_offer_outlined, size: 20),
                    const SizedBox(width: 8),
                    Expanded(child: Text(t.couponOff(a.discountPct, a.coupon!))),
                    TextButton(onPressed: busy ? null : a.removeCoupon, child: Text(t.removeCoupon)),
                  ])
                else
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: TextField(
                        controller: _code,
                        enabled: !busy,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          labelText: t.couponCode,
                          errorText: _codeError,
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: busy ? null : () => _apply(a),
                      child: Text(_applying ? t.working : t.apply),
                    ),
                  ]),
              ],
              if (a.canBuy && !a.unlocked) ...[
                const SizedBox(height: 12),
                Text(t.checkoutNote, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Profile-sheet section: whether the course is open, and a way to buy it.
class FullCourseSection extends StatelessWidget {
  const FullCourseSection({super.key, required this.controller, this.auth});
  final StudyController controller;
  final AuthGateway? auth;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final c = controller;
    final a = c.access!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Text(a.unlocked ? t.courseOpen : t.freeCards(c.config.pricing!.freeCardsPerSection),
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
        if (a.unlocked) const Icon(Icons.verified),
      ]),
      if (!a.unlocked) ...[
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: () => showCourseSheet(context, c, auth),
          icon: const Icon(Icons.lock_open),
          label: Text(t.getCourse(a.payPrice)),
        ),
      ],
    ]);
  }
}
