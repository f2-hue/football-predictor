import 'package:flutter/material.dart';

import '../core/competitions.dart';
import '../core/markets.dart' show lineKey;
import '../core/models.dart';
import '../core/predictor.dart';
import 'widgets.dart';

class MatchDetailPage extends StatelessWidget {
  final Prediction prediction;
  const MatchDetailPage({super.key, required this.prediction});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${prediction.home} v ${prediction.away}', overflow: TextOverflow.ellipsis)),
      body: MatchDetailView(prediction: prediction),
    );
  }
}

class MatchDetailView extends StatelessWidget {
  final Prediction prediction;
  const MatchDetailView({super.key, required this.prediction});

  @override
  Widget build(BuildContext context) {
    final p = prediction, P = p.p, h = p.home, a = p.away;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final countsEstimated = competitionById(p.competitionId)?.isUefa ?? false;
    final l = p.kickoffUtc.toLocal();

    String ahText(double line) {
      final r = p.asian[lineKey(line)];
      if (r == null) return '–';
      final parts = ['win ${pct(r.win)}'];
      if (r.halfWin > 0.005) parts.add('½ win ${pct(r.halfWin)}');
      if (r.push > 0.005) parts.add('push ${pct(r.push)}');
      if (r.halfLoss > 0.005) parts.add('½ loss ${pct(r.halfLoss)}');
      return parts.join(' · ');
    }

    String awayAh(double line) {
      final r = p.asian[lineKey(-line)];
      if (r == null) return '–';
      final m = r.mirrored;
      final parts = ['win ${pct(m.win)}'];
      if (m.halfWin > 0.005) parts.add('½ win ${pct(m.halfWin)}');
      if (m.push > 0.005) parts.add('push ${pct(m.push)}');
      if (m.halfLoss > 0.005) parts.add('½ loss ${pct(m.halfLoss)}');
      return parts.join(' · ');
    }

    final ev = <(String, double, double)>[]; // label, odds, EV
    for (final k in ['1', 'X', '2', 'O2.5', 'U2.5']) {
      final o = p.odds[k];
      if (o != null && P[k] != null) ev.add((marketLabel(k, h, a), o, P[k]! * o - 1));
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          color: cs.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CompetitionBadge(p.competitionId),
                const SizedBox(width: 8),
                Expanded(child: Text(p.stage, style: tt.bodySmall?.copyWith(color: cs.onPrimaryContainer))),
                VerdictChip(p.verdict),
              ]),
              const SizedBox(height: 10),
              Text('$h  v  $a', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: cs.onPrimaryContainer)),
              const SizedBox(height: 4),
              Text('${dayLabel(l)} · ${localTime(p.kickoffUtc)} (your time)${p.referee.isNotEmpty ? ' · Referee ${p.referee}' : ''}',
                  style: tt.bodyMedium?.copyWith(color: cs.onPrimaryContainer)),
              if (p.finished) ...[const SizedBox(height: 8), ResultLine(p)],
              const SizedBox(height: 12),
              ResultBar(P['1']!, P['X']!, P['2']!),
              const SizedBox(height: 10),
              Text('Expected goals ${p.lh.toStringAsFixed(2)} – ${p.la.toStringAsFixed(2)} · most likely scores '
                  '${p.topScores.take(3).map((e) => '${e.key} (${pct(e.value)})').join(', ')}',
                  style: tt.bodySmall?.copyWith(color: cs.onPrimaryContainer)),
            ]),
          ),
        ),
        SectionCard(
          title: 'Top statistically supported markets',
          icon: Icons.emoji_events_outlined,
          child: Column(children: [
            for (final (i, pk) in p.picks.take(3).indexed)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 13, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
                title: Text(marketLabel(pk.key, h, a), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${pk.family} · ${confidenceLabel(pk.adj)} · worth it only at odds ≥ ${(1 / pk.adj).toStringAsFixed(2)}'),
                trailing: Text(pct(pk.adj), style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
            if (p.flags.isNotEmpty || p.notes.isNotEmpty) const Divider(),
            for (final f in p.flags)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.warning_amber, size: 16, color: Colors.orange.shade800),
                const SizedBox(width: 6),
                Expanded(child: Text(f, style: TextStyle(color: Colors.orange.shade800))),
              ]),
            for (final n in p.notes)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.info_outline, size: 16),
                  const SizedBox(width: 6),
                  Expanded(child: Text(n, style: tt.bodySmall)),
                ]),
              ),
          ]),
        ),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth > 760 ? 2 : 1;
          final cards = <Widget>[
            SectionCard(
              title: 'Result & double chance',
              icon: Icons.sports_soccer,
              child: KvTable([
                ('$h win', pct(P['1'])),
                ('Draw', pct(P['X'])),
                ('$a win', pct(P['2'])),
                ('1X (home or draw)', pct(P['1X'])),
                ('X2 (draw or away)', pct(P['X2'])),
                ('12 (no draw)', pct(P['12'])),
                ('Draw no bet – $h', pct(P['DNB 1'])),
              ]),
            ),
            SectionCard(
              title: 'Total goals',
              icon: Icons.stacked_bar_chart,
              child: KvTable([
                for (final l in [0.5, 1.5, 2.5, 3.5]) ('Over $l', pct(P['O$l'])),
                ('Under 2.5', pct(P['U2.5'])),
                ('Under 3.5', pct(P['U3.5'])),
                ('Exactly 2 goals', pct(P['Exactly 2'])),
                ('Exactly 3 goals', pct(P['Exactly 3'])),
                ('Both teams score', pct(P['BTTS Yes'])),
              ]),
            ),
            SectionCard(
              title: 'Team goals',
              icon: Icons.groups,
              child: KvTable([
                ('$h to score', pct(P['H O0.5'])),
                ('$h exactly 1 / 2', '${pct(P['H =1'])} / ${pct(P['H =2'])}'),
                ('$h over 1.5', pct(P['H O1.5'])),
                ('$h clean sheet', pct(P['H clean sheet'])),
                ('$a to score', pct(P['A O0.5'])),
                ('$a exactly 1 / 2', '${pct(P['A =1'])} / ${pct(P['A =2'])}'),
                ('$a over 1.5', pct(P['A O1.5'])),
                ('$a clean sheet', pct(P['A clean sheet'])),
              ]),
            ),
            SectionCard(
              title: 'Asian handicap',
              icon: Icons.balance,
              child: KvTable([
                for (final l in [-1.5, -1.0, -0.5, 0.0]) ('$h ${l > 0 ? '+' : ''}${l == 0 ? '0' : l}', ahText(l)),
                for (final l in [-1.5, -1.0, -0.5, 0.0]) ('$a ${l > 0 ? '+' : ''}${l == 0 ? '0' : l}', awayAh(l)),
                ('$h +1.5', ahText(1.5)),
                ('$a +1.5', awayAh(1.5)),
              ]),
            ),
            SectionCard(
              title: 'Corners',
              icon: Icons.flag_outlined,
              child: p.corners == null
                  ? const Text('Not available – no corner data for this competition (never estimated from goals).')
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      KvTable([
                        ('Expected', '${p.corners!['exp_total']!.toStringAsFixed(1)} (${p.corners!['exp_home']!.toStringAsFixed(1)} – ${p.corners!['exp_away']!.toStringAsFixed(1)})'),
                        for (final l in [7.5, 8.5, 9.5, 10.5, 11.5]) ('Over $l', pct(p.corners!['Corners O$l'])),
                        ('${p.home} over 4.5', pct(p.corners!['H Corners O4.5'])),
                        ('${p.away} over 4.5', pct(p.corners!['A Corners O4.5'])),
                      ]),
                      if (countsEstimated)
                        Text('Estimated from both clubs\' domestic league form – rough guide, never used as a pick.', style: tt.bodySmall),
                    ]),
            ),
            SectionCard(
              title: 'Yellow cards',
              icon: Icons.style,
              child: p.cards == null
                  ? const Text('Not available – no card data for this competition.')
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      KvTable([
                        ('Expected', p.cards!['exp_total']!.toStringAsFixed(1)),
                        for (final l in [2.5, 3.5, 4.5, 5.5]) ('Over $l', pct(p.cards!['Cards O$l'])),
                      ]),
                      if (countsEstimated)
                        Text('Estimated from both clubs\' domestic league form – rough guide, never used as a pick.', style: tt.bodySmall)
                      else if (!p.cardsRefereeKnown)
                        Text('No referee history – card picks capped at Moderate.', style: tt.bodySmall),
                      Text('Counts yellow cards; check how your bookmaker settles reds.', style: tt.bodySmall),
                    ]),
            ),
            SectionCard(
              title: 'Bookmaker comparison',
              icon: Icons.compare_arrows,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (p.market.isEmpty)
                  const Text('No bookmaker odds for this match – the estimate is model-only.')
                else
                  KvTable([
                    ('Market 1 / X / 2', '${pct(p.market['1'])} / ${pct(p.market['X'])} / ${pct(p.market['2'])}'),
                    ('Model alone 1 / X / 2', '${pct(p.modelOnly['1'])} / ${pct(p.modelOnly['X'])} / ${pct(p.modelOnly['2'])}'),
                    if (p.market['O2.5'] != null) ('Over 2.5 market / model', '${pct(p.market['O2.5'])} / ${pct(p.modelOnly['O2.5'])}'),
                    for (final (lbl, o, e) in ev) ('$lbl @${o.toStringAsFixed(2)}', 'EV ${e >= 0 ? '+' : ''}${(e * 100).round()}%'),
                  ]),
                if (ev.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('EV is informational only: in backtests, betting every price the model rated +EV lost money.', style: tt.bodySmall),
                  ),
              ]),
            ),
            SectionCard(
              title: 'Data',
              icon: Icons.dataset_outlined,
              child: KvTable([
                ('Competition', p.competitionName),
                ('Competition ID', p.competitionId),
                ('Membership validated', p.validated ? 'yes' : 'NO'),
                ('Data quality', p.dataQuality),
                ('Matches this season', '${p.nHome} / ${p.nAway}'),
                ('Source match ID', p.sourceMatchId.length > 24 ? '${p.sourceMatchId.substring(0, 24)}…' : p.sourceMatchId),
              ]),
            ),
          ];
          if (cols == 1) return Column(children: cards);
          final left = <Widget>[], right = <Widget>[];
          for (var i = 0; i < cards.length; i++) {
            (i.isEven ? left : right).add(cards[i]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(children: left)),
            const SizedBox(width: 8),
            Expanded(child: Column(children: right)),
          ]);
        }),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text('Probabilities are model estimates, not guarantees. Bet responsibly.', style: tt.bodySmall, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
