import 'package:flutter/material.dart';

import '../core/competitions.dart';
import 'app_state.dart';
import 'update_ui.dart';
import 'widgets.dart';

// ======================================================================== track record
class TrackRecordPage extends StatelessWidget {
  const TrackRecordPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tr = AppScope.of(context).trackRecord;
    final tt = Theme.of(context).textTheme;
    final settled = tr['settled'] ?? 0;
    final verdicts = Map<String, dynamic>.from(tr['verdicts'] ?? {});
    final cal = List<Map>.from(tr['calibration'] ?? []);
    final comps = Map<String, dynamic>.from(tr['competitions'] ?? {});
    return Scaffold(
      appBar: AppBar(title: const Text('Track record')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SectionCard(
          title: 'Your predictions on this device',
          icon: Icons.history,
          child: KvTable([
            ('Settled matches', '$settled'),
            ('Waiting for results', '${tr['pending'] ?? 0}'),
            if (tr['brierModel'] != null) ('1X2 Brier score – app (lower is better)', (tr['brierModel'] as double).toStringAsFixed(3)),
            if (tr['brierMarket'] != null) ('1X2 Brier score – bookmakers', (tr['brierMarket'] as double).toStringAsFixed(3)),
          ]),
        ),
        if (settled == 0)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Predictions are saved every time you load a day. When the matches finish, the app downloads the final scores '
                'and checks every best pick automatically. Come back after a few matchdays.'),
          ),
        if (verdicts.isNotEmpty)
          SectionCard(
            title: 'Best pick hit rate by verdict',
            icon: Icons.verified_outlined,
            child: KvTable([
              for (final e in verdicts.entries)
                (e.key, '${pct(e.value['hit'])} hit · predicted ${pct(e.value['avgProb'])} · n=${e.value['n']}'),
            ]),
          ),
        if (cal.isNotEmpty)
          SectionCard(
            title: 'Calibration (predicted vs actual)',
            icon: Icons.tune,
            child: KvTable([for (final c in cal) ('${c['bin']} (n=${c['n']})', '${pct(c['predicted'])} → ${pct(c['actual'])}')]),
          ),
        if (comps.isNotEmpty)
          SectionCard(
            title: 'By competition',
            icon: Icons.emoji_events_outlined,
            child: KvTable([for (final e in comps.entries) (e.key, '${pct(e.value['hit'])} (n=${e.value['n']})')]),
          ),
        SectionCard(
          title: 'Historical backtests (before release)',
          icon: Icons.science_outlined,
          child: Text(
            'Domestic leagues, Sep–Dec 2026 (721 matches, not used for tuning): SELECT picks predicted 85%, actual 87.7%. '
            '1X2 Brier 0.560 vs bookmakers 0.559 – about as accurate as the market, not better.\n\n'
            'UEFA competitions, Jul–Dec 2026 (680 matches, not used for tuning): 1X2 Brier 0.570 vs naive baseline 0.636; '
            'SELECT picks predicted 83%, actual 86%.\n\n'
            'Betting every price the model rated "+EV" lost about 45% in backtests – high probability is not the same as value.',
            style: tt.bodyMedium,
          ),
        ),
      ]),
    );
  }
}

// ======================================================================== settings
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    Widget compTile(Competition c) => SwitchListTile(
          dense: true,
          title: Text(c.name),
          subtitle: Text('${c.country} · ID ${c.id}${c.isUefa ? '' : ' · top division only'}'),
          value: st.enabled.contains(c.id),
          onChanged: (v) => st.toggleCompetition(c.id, v),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(children: [
        const ListTile(title: Text('UEFA club competitions', style: TextStyle(fontWeight: FontWeight.w700))),
        for (final c in uefaCompetitions) compTile(c),
        const ListTile(
          title: Text('Domestic first divisions', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('Only the highest men\'s professional league of each country. Second divisions, reserves, youth, '
              'women\'s and amateur competitions are always rejected.'),
        ),
        for (final c in domesticCompetitions) compTile(c),
        const Divider(),
        const UpdateTile(),
        ListTile(
          title: const Text('Theme'),
          trailing: SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('Auto')),
              ButtonSegment(value: ThemeMode.light, label: Text('Light')),
              ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
            ],
            selected: {st.themeMode},
            onSelectionChanged: (s) => st.setTheme(s.first),
          ),
        ),
        ListTile(
          title: const Text('Reload all data now'),
          subtitle: const Text('Downloads fresh fixtures, odds and results'),
          trailing: const Icon(Icons.refresh),
          onTap: () {
            st.refresh(force: true);
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Refreshing…')));
          },
        ),
        if (st.log.isNotEmpty)
          ExpansionTile(
            title: const Text('Data log (last load)'),
            children: [for (final l in st.log) ListTile(dense: true, title: Text(l, style: const TextStyle(fontSize: 12)))],
          ),
      ]),
    );
  }
}

// ======================================================================== about
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    Widget p(String s) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(s, style: tt.bodyMedium));
    return Scaffold(
      appBar: AppBar(title: const Text('How it works')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SectionCard(
          title: 'Competitions (strict filtering)',
          icon: Icons.rule,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            p('Domestic: only the top men\'s division of England, Spain, Italy, Germany, France, Portugal, the Netherlands, Belgium, '
                'Scotland and Greece, selected by explicit competition code (e.g. E0 = Premier League). Fixtures from any other '
                'division in the source file are rejected. Club membership is checked against the current season\'s results of '
                'that division, so promoted and relegated clubs update automatically – no club-name lists are used.'),
            p('UEFA: Champions League (ID 1), Europa League (ID 14) and Conference League (ID 2019). Every match must carry '
                'adult / male / club metadata and both teams must be senior men\'s first teams, otherwise it is rejected. '
                'UEFA and domestic fixtures are kept separate, every fixture stores its competition ID and name, and duplicates are removed.'),
          ]),
        ),
        SectionCard(
          title: 'Model',
          icon: Icons.functions,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            p('Domestic leagues: time-weighted Poisson team ratings fitted on this and last season (60% xG + 40% goals), '
                'Dixon-Coles low-score correction, then blended 20% model / 80% bookmaker odds because backtests showed the '
                'market is the stronger signal. Corners and cards have their own rating models, with a referee factor for cards.'),
            p('UEFA: one rating model for all three competitions over two seasons (qualifiers included), with each club shrunk '
                'toward its country\'s European strength and scores capped at 4 goals. There are no odds, corners or cards in the '
                'UEFA feed, so those markets are not shown and the estimates are model-only.'),
            p('Picks: for each market family the most probable line ≤ 88% is chosen. SELECT needs ≥ 80% (after penalties for '
                'thin data or model/market disagreement) and no red flags; LEAN 72–80% or flagged; otherwise NO BET.'),
          ]),
        ),
        SectionCard(
          title: 'Please read',
          icon: Icons.warning_amber,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            p('Probabilities are estimates, not guarantees. The app does not know about injuries, line-ups, weather or motivation.'),
            p('High-probability picks usually have short odds. "Min odds" is the break-even price (1 ÷ probability) – '
                'below it, a pick loses money over time even if the estimate is right.'),
            p('Never combine many picks expecting them all to win: 10 picks at 85% each all win only about 20% of the time.'),
            p('Data: football-data.co.uk (domestic results, xG, corners, cards, odds) and UEFA.com match data.'),
          ]),
        ),
      ]),
    );
  }
}
