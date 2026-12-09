import 'package:flutter/material.dart';

import '../core/competitions.dart';
import '../core/models.dart';
import '../core/predictor.dart';
import 'app_state.dart';
import 'match_detail_page.dart';
import 'widgets.dart';

class PredictionsPage extends StatefulWidget {
  const PredictionsPage({super.key});

  @override
  State<PredictionsPage> createState() => _PredictionsPageState();
}

class _PredictionsPageState extends State<PredictionsPage> {
  Prediction? _selected; // used in wide (desktop/tablet) layout
  String _compFilter = 'ALL';
  String? _league; // chosen league in the 'Leagues' view (null = show the league list)

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    var list = st.visible;
    if (_compFilter == 'UEFA') {
      list = list.where((p) => competitionById(p.competitionId)?.isUefa ?? false).toList();
    } else if (_compFilter == 'DOMESTIC') {
      list = list.where((p) => !(competitionById(p.competitionId)?.isUefa ?? true)).toList();
    }
    final dayList = list; // all domestic matches of the day (for the league counts)
    if (_compFilter == 'DOMESTIC' && _league != null) list = list.where((p) => p.competitionId == _league).toList();
    if (_selected != null && !list.any((p) => p.key == _selected!.key)) _selected = null;

    final listView = Column(
      children: [
        _DayBar(selected: st.selectedDay, onSelect: st.selectDay),
        _FilterBar(
          compFilter: _compFilter,
          onComp: (v) => setState(() {
            _compFilter = v;
            _league = null;
          }),
          picksOnly: st.picksOnly,
          onPicksOnly: st.setPicksOnly,
        ),
        if (st.loading) const LinearProgressIndicator(),
        Expanded(
          child: _compFilter == 'DOMESTIC' && _league == null && !(st.error != null && st.predictions.isEmpty)
              ? _leagueList(context, st, dayList)
              : Column(
                  children: [
                    if (_compFilter == 'DOMESTIC' && _league != null) _leagueHeader(context, competitionById(_league!)!),
                    Expanded(child: _body(context, st, list, wide)),
                  ],
                ),
        ),
      ],
    );

    // phone back button inside a league returns to the league list first
    return PopScope(
      canPop: _league == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _league = null);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Football Predictor'),
          actions: [
            IconButton(
              tooltip: 'Pick a date',
              icon: const Icon(Icons.calendar_month),
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: st.selectedDay,
                  firstDate: DateTime.now().subtract(const Duration(days: 30)),
                  lastDate: DateTime.now().add(const Duration(days: 30)),
                );
                if (d != null) st.selectDay(d);
              },
            ),
            IconButton(tooltip: 'Refresh data', icon: const Icon(Icons.refresh), onPressed: st.loading ? null : () => st.refresh(force: true)),
          ],
        ),
        body: wide
            ? Row(
                children: [
                  SizedBox(width: 520, child: listView),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: _selected == null
                        ? const Center(child: Text('Select a match to see the full analysis'))
                        : MatchDetailView(key: ValueKey(_selected!.key), prediction: _selected!),
                  ),
                ],
              )
            : listView,
      ),
    );
  }

  String _dayWord(DateTime d) {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    if (d == today) return 'today';
    if (d == today.add(const Duration(days: 1))) return 'tomorrow';
    if (d == today.subtract(const Duration(days: 1))) return 'yesterday';
    return 'on ${dayLabel(d)}';
  }

  /// Step 1 of the Leagues view: every enabled league with its number of matches that day.
  Widget _leagueList(BuildContext context, AppState st, List<Prediction> dayList) {
    final leagues = domesticCompetitions.where((c) => st.enabled.contains(c.id)).toList();
    if (leagues.isEmpty) {
      return const _Message(icon: Icons.flag, title: 'No leagues enabled', text: 'Turn leagues on in Settings.');
    }
    final count = <String, int>{};
    for (final p in dayList) {
      count[p.competitionId] = (count[p.competitionId] ?? 0) + 1;
    }
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final total = count.values.fold(0, (a, b) => a + b);
    return RefreshIndicator(
      onRefresh: () => st.refresh(force: true),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Text(
              st.loading
                  ? 'Loading leagues…'
                  : (total == 0 ? 'No league matches ${_dayWord(st.selectedDay)}' : '$total league matches ${_dayWord(st.selectedDay)} – choose a league'),
              style: tt.titleSmall,
            ),
          ),
          for (final c in leagues)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: ListTile(
                leading: Icon(Icons.flag, color: (count[c.id] ?? 0) > 0 ? cs.primary : cs.outline),
                title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(c.country),
                trailing: st.loading
                    ? null
                    : (count[c.id] ?? 0) > 0
                    ? Chip(label: Text('${count[c.id]} ${count[c.id] == 1 ? 'match' : 'matches'}'), visualDensity: VisualDensity.compact)
                    : Text('No matches', style: tt.bodySmall?.copyWith(color: cs.outline)),
                onTap: () => setState(() => _league = c.id),
              ),
            ),
        ],
      ),
    );
  }

  Widget _leagueHeader(BuildContext context, Competition c) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: ListTile(
        dense: true,
        leading: const Icon(Icons.arrow_back),
        title: Text('${c.name} · ${c.country}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: const Text('Tap to see all leagues'),
        onTap: () => setState(() => _league = null),
      ),
    );
  }

  Widget _body(BuildContext context, AppState st, List<Prediction> list, bool wide) {
    if (st.error != null && st.predictions.isEmpty) {
      return _Message(icon: Icons.cloud_off, title: 'Could not load data', text: '${st.error}\n\nCheck your internet connection and tap refresh.');
    }
    if (!st.loading && list.isEmpty && _compFilter == 'DOMESTIC' && _league != null) {
      final c = competitionById(_league!)!;
      return _Message(
        icon: Icons.event_busy,
        title: 'No matches ${_dayWord(st.selectedDay)}',
        text: st.picksOnly
            ? '${c.name} has no matches that pass "Picks only" on ${dayLabel(st.selectedDay)}.'
            : '${c.name} (${c.country}) has no matches on ${dayLabel(st.selectedDay)}.\nPick another date above or go back to the league list.',
      );
    }
    if (!st.loading && list.isEmpty) {
      return _Message(
        icon: Icons.event_busy,
        title: 'No matches',
        text: st.predictions.isEmpty
            ? 'No matches from the selected competitions on ${dayLabel(st.selectedDay)}.\n'
                  'Pick another date above.'
            : 'No matches pass the current filters.',
      );
    }
    // group by competition, UEFA first
    final groups = <String, List<Prediction>>{};
    for (final p in list) {
      groups.putIfAbsent(p.competitionId, () => []).add(p);
    }
    final order = allCompetitions.map((c) => c.id).where(groups.containsKey).toList();
    return RefreshIndicator(
      onRefresh: () => st.refresh(force: true),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          for (final id in order) ...[
            _GroupHeader(competitionById(id)!, groups[id]!.length),
            for (final p in groups[id]!)
              _MatchCard(
                p: p,
                selected: wide && _selected?.key == p.key,
                onTap: () {
                  if (wide) {
                    setState(() => _selected = p);
                  } else {
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MatchDetailPage(prediction: p)));
                  }
                },
              ),
          ],
          if (st.lastUpdated != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Updated ${localTime(st.lastUpdated!.toUtc())} · ${st.rejected} fixtures from lower divisions rejected by the top-flight filter',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}

class _DayBar extends StatelessWidget {
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;
  const _DayBar({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = [for (var i = -1; i < 7; i++) DateTime(today.year, today.month, today.day + i)];
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        children: [
          for (final d in days)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(
                  d == today
                      ? 'Today'
                      : d == today.add(const Duration(days: 1))
                      ? 'Tomorrow'
                      : d == today.subtract(const Duration(days: 1))
                      ? 'Yesterday'
                      : dayLabel(d),
                ),
                selected: d == selected,
                onSelected: (_) => onSelect(d),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  final String compFilter;
  final ValueChanged<String> onComp;
  final bool picksOnly;
  final ValueChanged<bool> onPicksOnly;
  const _FilterBar({required this.compFilter, required this.onComp, required this.picksOnly, required this.onPicksOnly});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Row(
        children: [
          Expanded(
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'ALL', label: Text('All')),
                ButtonSegment(value: 'UEFA', label: Text('UEFA')),
                ButtonSegment(value: 'DOMESTIC', label: Text('Leagues')),
              ],
              selected: {compFilter},
              onSelectionChanged: (s) => onComp(s.first),
            ),
          ),
          const SizedBox(width: 8),
          FilterChip(label: const Text('Picks only'), selected: picksOnly, onSelected: onPicksOnly),
        ],
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  final Competition c;
  final int count;
  const _GroupHeader(this.c, this.count);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
      child: Row(
        children: [
          Icon(c.isUefa ? Icons.star : Icons.flag, size: 16, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text('${c.name} · ${c.country}', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          ),
          Text('$count', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  final Prediction p;
  final bool selected;
  final VoidCallback onTap;
  const _MatchCard({required this.p, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final b = p.best;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      color: selected ? cs.primaryContainer : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(localTime(p.kickoffUtc), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(width: 8),
                  if (p.stage.isNotEmpty)
                    Expanded(
                      child: Text(p.stage, style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                    )
                  else
                    const Spacer(),
                  VerdictChip(p.verdict),
                ],
              ),
              const SizedBox(height: 6),
              Text('${p.home}  v  ${p.away}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            if (p.finished) ...[const SizedBox(height: 6), ResultLine(p)],
              const SizedBox(height: 8),
              ResultBar(p.p['1']!, p.p['X']!, p.p['2']!),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _mini(context, 'Over 2.5', pct(p.p['O2.5'])),
                  _mini(context, 'BTTS', pct(p.p['BTTS Yes'])),
                  _mini(context, 'xG', '${p.lh.toStringAsFixed(1)}–${p.la.toStringAsFixed(1)}'),
                ],
              ),
              if (b != null) ...[
                const Divider(height: 16),
                Row(
                  children: [
                    Icon(Icons.insights, size: 16, color: verdictColor(p.verdict, cs)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(marketLabel(b.key, p.home, p.away), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Text('${pct(b.adj)} · min odds ${(1 / b.adj).toStringAsFixed(2)}', style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ],
              if (p.flags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('⚠ ${p.flags.first}', style: TextStyle(color: Colors.orange.shade800, fontSize: 12)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mini(BuildContext context, String k, String v) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '$k ', style: Theme.of(context).textTheme.bodySmall),
        TextSpan(
          text: v,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ],
    ),
  );
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title, text;
  const _Message({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const SizedBox(height: 80),
        Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text(text, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
