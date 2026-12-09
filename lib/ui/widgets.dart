import 'package:flutter/material.dart';

import '../core/competitions.dart';
import '../core/models.dart';

String pct(double? x) => x == null ? '–' : '${(x * 100).round()}%';

String localTime(DateTime utc) {
  final l = utc.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String dayLabel(DateTime d) => '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

Color verdictColor(String v, ColorScheme cs) => switch (v) {
      'SELECT' => const Color(0xFF2E7D32),
      'LEAN' => const Color(0xFFEF8F00),
      _ => cs.outline,
    };

class VerdictChip extends StatelessWidget {
  final String verdict;
  const VerdictChip(this.verdict, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = verdictColor(verdict, Theme.of(context).colorScheme);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12), border: Border.all(color: c)),
      child: Text(verdict, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 11)),
    );
  }
}

/// Three-part probability bar for home / draw / away.
class ResultBar extends StatelessWidget {
  final double home, draw, away;
  const ResultBar(this.home, this.draw, this.away, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget seg(double v, Color c, String label) => Expanded(
          flex: (v * 1000).round().clamp(1, 1000),
          child: Container(
            height: 20,
            color: c,
            alignment: Alignment.center,
            child: v > 0.12
                ? Text('$label ${pct(v)}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600), overflow: TextOverflow.clip, maxLines: 1)
                : null,
          ),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Row(children: [
        seg(home, cs.primary, '1'),
        seg(draw, Colors.blueGrey, 'X'),
        seg(away, cs.tertiary, '2'),
      ]),
    );
  }
}

class CompetitionBadge extends StatelessWidget {
  final String competitionId;
  const CompetitionBadge(this.competitionId, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = competitionById(competitionId);
    final isUefa = c?.isUefa ?? false;
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isUefa ? cs.secondaryContainer : cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(c?.shortName ?? competitionId, style: TextStyle(fontSize: 11, color: isUefa ? cs.onSecondaryContainer : cs.onSurfaceVariant)),
    );
  }
}

/// Simple two-column key/value table used on the detail screen.
class KvTable extends StatelessWidget {
  final List<(String, String)> rows;
  const KvTable(this.rows, {super.key});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return Column(
      children: [
        for (final (k, v) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Expanded(flex: 5, child: Text(k, style: style)),
              const SizedBox(width: 8),
              Flexible(
                flex: 4,
                fit: FlexFit.loose,
                child: Text(v,
                    textAlign: TextAlign.right,
                    style: style?.copyWith(fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ]),
          ),
      ],
    );
  }
}

class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final IconData? icon;
  const SectionCard({super.key, required this.title, required this.child, this.icon});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (icon != null) ...[Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 6)],
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 8),
          child,
        ]),
      ),
    );
  }
}

extension PredictionX on Prediction {
  Competition? get competition => competitionById(competitionId);
}

/// Final score of a past match and how the main pick did.
class ResultLine extends StatelessWidget {
  final Prediction p;
  const ResultLine(this.p, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final won = p.pickWon;
    final (txt, col, icon) = p.best == null
        ? ('no pick', cs.outline, Icons.remove_circle_outline)
        : won == 1
            ? ('pick won', Colors.green.shade700, Icons.check_circle)
            : won == 0
                ? ('pick lost', cs.error, Icons.cancel)
                : ('pick not settled', cs.outline, Icons.help_outline);
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(6)),
        child: Text('FT ${p.finalHome}–${p.finalAway}', style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: col),
        const SizedBox(width: 4),
        Text(txt, style: TextStyle(color: col, fontWeight: FontWeight.w600, fontSize: 13)),
      ]),
      if (!p.savedBeforeKickoff)
        Text('rebuilt after the match from pre-match data', style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}
