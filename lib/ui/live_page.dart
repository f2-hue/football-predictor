import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/competitions.dart';
import '../core/live.dart';
import '../core/models.dart';
import '../core/predictor.dart' show marketLabel;
import '../core/team_names.dart';
import 'app_state.dart';
import 'widgets.dart';

/// Index of the Live tab in the home shell (used to poll only while it is visible).
const liveTabIndex = 1;
final ValueNotifier<int> currentTab = ValueNotifier(0);

bool get _inTest => Platform.environment.containsKey('FLUTTER_TEST');

class LivePage extends StatefulWidget {
  const LivePage({super.key, this.service});
  final LiveService? service;

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  late final LiveService _svc = widget.service ?? LiveService();
  int _dayOffset = 0; // -1 yesterday, 0 today, 1 tomorrow
  bool _liveOnly = false;
  bool _loading = false;
  String? _error;
  DateTime? _updated;
  final Map<String, List<LiveMatch>> _byComp = {};
  Timer? _timer;
  bool _loadedOnce = false;
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    currentTab.addListener(_onTab);
    _onTab();
    if (!_inTest) _timer = Timer.periodic(const Duration(seconds: 30), (_) => _tick());
  }

  @override
  void dispose() {
    currentTab.removeListener(_onTab);
    _timer?.cancel();
    super.dispose();
  }

  bool get _visible => currentTab.value == liveTabIndex;

  void _onTab() {
    if (_visible && (!_loadedOnce || _stale)) _load();
  }

  bool get _stale => _updated == null || DateTime.now().difference(_updated!) > const Duration(seconds: 30);

  (DateTime, DateTime) _window() {
    final n = DateTime.now();
    final d = DateTime(n.year, n.month, n.day + _dayOffset);
    return (d.toUtc(), DateTime(d.year, d.month, d.day + 1).toUtc());
  }

  /// Every 30 s while visible: refresh the competitions that have a live match or one
  /// about to start; reload everything every 5 minutes.
  void _tick() {
    if (!_visible || _loading || !mounted) return;
    _ticks++;
    final now = DateTime.now().toUtc();
    final active = _byComp.entries
        .where((e) => e.value.any((m) => m.isLive || (m.state == LiveState.upcoming && m.kickoffUtc.difference(now).inMinutes < 10)))
        .map((e) => e.key)
        .toList();
    if (_ticks % 10 == 0) {
      _load();
    } else if (active.isNotEmpty) {
      _load(only: active);
    }
  }

  Future<void> _load({List<String>? only}) async {
    if (_loading) return;
    final st = AppScope.of(context);
    final comps = only ?? allCompetitions.where((c) => st.enabled.contains(c.id) && liveSlugByCompetition.containsKey(c.id)).map((c) => c.id).toList();
    final (from, to) = _window();
    final offset = _dayOffset;
    setState(() {
      _loading = true;
      _error = null;
    });
    var failures = 0;
    final results = await Future.wait(
      comps.map((id) async {
        try {
          return (id, await _svc.scoreboard(id, from, to));
        } catch (_) {
          failures++;
          return (id, null);
        }
      }),
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadedOnce = true;
      if (offset != _dayOffset) return; // user switched day meanwhile
      if (only == null) _byComp.clear();
      for (final (id, list) in results) {
        if (list != null) _byComp[id] = list;
      }
      _updated = DateTime.now();
      if (failures == comps.length && comps.isNotEmpty) _error = 'Could not reach the live score service. Check your internet connection.';
    });
  }

  void _setDay(int o) {
    setState(() {
      _dayOffset = o;
      _byComp.clear();
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final all = [for (final c in allCompetitions) ...?_byComp[c.id]];
    final liveCount = all.where((m) => m.isLive).length;
    final shown = _liveOnly ? all.where((m) => m.isLive).toList() : all;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('Live'),
            if (liveCount > 0) ...[const SizedBox(width: 10), _LiveBadge('$liveCount live')],
          ],
        ),
        actions: [IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _loading ? null : () => _load())],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final (o, l) in const [(-1, 'Yesterday'), (0, 'Today'), (1, 'Tomorrow')])
                  ChoiceChip(label: Text(l), selected: _dayOffset == o, onSelected: (_) => _setDay(o)),
                if (_dayOffset == 0) FilterChip(label: const Text('Live now'), selected: _liveOnly, onSelected: (v) => setState(() => _liveOnly = v)),
              ],
            ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
          Expanded(child: _list(context, shown)),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, List<LiveMatch> shown) {
    final tt = Theme.of(context).textTheme;
    if (_error != null && shown.isEmpty) {
      return _Empty(icon: Icons.cloud_off, title: 'No connection', text: _error!);
    }
    if (shown.isEmpty) {
      if (_loading || !_loadedOnce) return const SizedBox.shrink();
      return _Empty(
        icon: Icons.sports_soccer,
        title: _liveOnly ? 'No match is live right now' : 'No matches ${const ['yesterday', 'today', 'tomorrow'][_dayOffset + 1]}',
        text: _liveOnly ? 'Turn off "Live now" to see today\'s other matches.' : 'No matches in the selected leagues and UEFA competitions on this day.',
      );
    }
    final groups = <String, List<LiveMatch>>{};
    for (final m in shown) {
      groups.putIfAbsent(m.competitionId, () => []).add(m);
    }
    // competitions with a live match first, then by the usual order
    final order = allCompetitions.map((c) => c.id).where(groups.containsKey).toList()
      ..sort((a, b) {
        final la = groups[a]!.any((m) => m.isLive) ? 0 : 1, lb = groups[b]!.any((m) => m.isLive) ? 0 : 1;
        return la != lb ? la - lb : allCompetitions.indexWhere((c) => c.id == a) - allCompetitions.indexWhere((c) => c.id == b);
      });
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          for (final id in order) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              child: Row(
                children: [
                  Icon(competitionById(id)!.isUefa ? Icons.star : Icons.flag, size: 16, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('${competitionById(id)!.name} · ${competitionById(id)!.country}', style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < groups[id]!.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _LiveRow(
                      m: groups[id]![i],
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => LiveMatchPage(match: groups[id]![i], service: _svc),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (_updated != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Updated ${localTime(_updated!.toUtc())} · refreshes every 30 s while a match is live · data: ESPN',
                style: tt.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: Colors.red.shade600, borderRadius: BorderRadius.circular(10)),
    child: Text(
      text,
      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}

class _Logo extends StatelessWidget {
  const _Logo(this.url, {this.size = 22});
  final String url;
  final double size;
  @override
  Widget build(BuildContext context) {
    final fallback = Icon(Icons.shield_outlined, size: size, color: Theme.of(context).colorScheme.outline);
    if (url.isEmpty || _inTest) return fallback;
    return Image.network(url, width: size, height: size, errorBuilder: (_, _, _) => fallback);
  }
}

class _LiveRow extends StatelessWidget {
  const _LiveRow({required this.m, required this.onTap});
  final LiveMatch m;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final live = m.isLive;
    final started = m.state == LiveState.live || m.state == LiveState.finished;
    Widget team(LiveTeam t, int? other) {
      final winning = started && t.score != null && other != null && t.score! > other;
      return Row(
        children: [
          _Logo(t.logo),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t.name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: winning ? FontWeight.w700 : FontWeight.w500),
            ),
          ),
          if (started)
            Text(
              '${t.score ?? '-'}',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: live ? Colors.red.shade700 : null),
            ),
        ],
      );
    }

    final left = switch (m.state) {
      LiveState.live => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: Colors.red.shade600),
          const SizedBox(height: 2),
          Text(
            m.clock,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w800, fontSize: 13),
          ),
        ],
      ),
      LiveState.finished => Text(
        m.clock.isEmpty ? 'FT' : m.clock,
        style: TextStyle(color: cs.outline, fontWeight: FontWeight.w700),
      ),
      LiveState.postponed => Text('Postp.', style: TextStyle(color: cs.error, fontSize: 12)),
      LiveState.upcoming => Text(localTime(m.kickoffUtc), style: const TextStyle(fontWeight: FontWeight.w700)),
    };
    final hEvents = m.goalsAndCards.where((e) => e.teamId == m.home.id && e.kind == LiveEventKind.red).length;
    final aEvents = m.goalsAndCards.where((e) => e.teamId == m.away.id && e.kind == LiveEventKind.red).length;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            SizedBox(width: 54, child: Center(child: left)),
            const SizedBox(width: 8),
            Expanded(child: Column(children: [team(m.home, m.away.score), const SizedBox(height: 6), team(m.away, m.home.score)])),
            if (hEvents + aEvents > 0) ...[
              const SizedBox(width: 6),
              Tooltip(
                message: 'red card',
                child: Icon(Icons.rectangle, size: 14, color: Colors.red.shade700),
              ),
            ],
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, color: cs.outline),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title, text;
  @override
  Widget build(BuildContext context) => ListView(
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

// ===================================================================== match centre
class LiveMatchPage extends StatefulWidget {
  const LiveMatchPage({super.key, required this.match, required this.service});
  final LiveMatch match;
  final LiveService service;

  @override
  State<LiveMatchPage> createState() => _LiveMatchPageState();
}

class _LiveMatchPageState extends State<LiveMatchPage> {
  LiveDetail? _d;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    if (!_inTest) {
      _timer = Timer.periodic(const Duration(seconds: 30), (_) {
        if ((_d?.match ?? widget.match).isLive) _load();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await widget.service.detail(_d?.match ?? widget.match);
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load match details ($e)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _d?.match ?? widget.match;
    return DefaultTabController(
      length: 6,
      // before kick-off there are no stats yet: open on recent form
      initialIndex: widget.match.state == LiveState.upcoming ? 4 : 0,
      child: Scaffold(
        appBar: AppBar(
          title: Text(m.competition.name, overflow: TextOverflow.ellipsis),
          actions: [IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _load)],
        ),
        body: Column(
          children: [
            _Header(m: m, venue: _d?.venue ?? ''),
            _PredictionStrip(m: m),
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: 'Statistics'),
                Tab(text: 'Events'),
                Tab(text: 'Line-ups'),
                Tab(text: 'Table'),
                Tab(text: 'Form'),
                Tab(text: 'H2H'),
              ],
            ),
            Expanded(
              child: _d == null
                  ? (_error != null ? _Empty(icon: Icons.cloud_off, title: 'No details', text: _error!) : const Center(child: CircularProgressIndicator()))
                  : TabBarView(
                      children: [
                        _StatsView(d: _d!),
                        _EventsView(d: _d!),
                        _LineupsView(d: _d!),
                        _TableView(d: _d!),
                        _FormView(d: _d!),
                        _H2HView(d: _d!),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.m, required this.venue});
  final LiveMatch m;
  final String venue;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final started = m.state == LiveState.live || m.state == LiveState.finished;
    Widget side(LiveTeam t) => Expanded(
      child: Column(
        children: [
          _Logo(t.logo, size: 48),
          const SizedBox(height: 6),
          Text(
            t.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
    String scorers(LiveTeam t) => m.goalsAndCards
        .where((e) => e.teamId == t.id && (e.kind == LiveEventKind.goal || e.kind == LiveEventKind.penaltyGoal || e.kind == LiveEventKind.ownGoal))
        .map(
          (e) =>
              '${e.text.split(',').first} ${e.minute}${e.kind == LiveEventKind.penaltyGoal
                  ? ' (pen)'
                  : e.kind == LiveEventKind.ownGoal
                  ? ' (og)'
                  : ''}',
        )
        .join('\n');
    return Container(
      color: cs.primaryContainer,
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              side(m.home),
              SizedBox(
                width: 120,
                child: Column(
                  children: [
                    Text(
                      started ? '${m.home.score ?? 0} – ${m.away.score ?? 0}' : localTime(m.kickoffUtc),
                      style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: cs.onPrimaryContainer),
                    ),
                    const SizedBox(height: 4),
                    if (m.isLive)
                      _LiveBadge(m.clock.isEmpty ? 'LIVE' : m.clock)
                    else
                      Text(
                        m.state == LiveState.upcoming ? dayLabel(m.kickoffUtc.toLocal()) : (m.statusText.isEmpty ? m.clock : m.statusText),
                        style: tt.bodySmall?.copyWith(color: cs.onPrimaryContainer),
                      ),
                  ],
                ),
              ),
              side(m.away),
            ],
          ),
          if (started && (scorers(m.home).isNotEmpty || scorers(m.away).isNotEmpty)) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    scorers(m.home),
                    textAlign: TextAlign.center,
                    style: tt.bodySmall?.copyWith(color: cs.onPrimaryContainer),
                  ),
                ),
                const SizedBox(width: 20, child: Icon(Icons.sports_soccer, size: 14)),
                Expanded(
                  child: Text(
                    scorers(m.away),
                    textAlign: TextAlign.center,
                    style: tt.bodySmall?.copyWith(color: cs.onPrimaryContainer),
                  ),
                ),
              ],
            ),
          ],
          if (venue.isNotEmpty) ...[const SizedBox(height: 6), Text(venue, style: tt.bodySmall?.copyWith(color: cs.onPrimaryContainer))],
        ],
      ),
    );
  }
}

/// The app's own pre-match prediction for this game, when it is in today's list.
class _PredictionStrip extends StatelessWidget {
  const _PredictionStrip({required this.m});
  final LiveMatch m;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final cands = st.predictions.where((p) => p.competitionId == m.competitionId && p.kickoffUtc.difference(m.kickoffUtc).inHours.abs() < 12).toList();
    if (cands.isEmpty) return const SizedBox.shrink();
    final names = TeamMatcher({
      for (final p in cands) ...[p.home, p.away],
    });
    final h = names.resolve(m.home.name), a = names.resolve(m.away.name);
    Prediction? p;
    for (final c in cands) {
      if (c.home == h && c.away == a) p = c;
    }
    if (p == null) return const SizedBox.shrink();
    final b = p.best;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pre-match prediction', style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          ResultBar(p.p['1']!, p.p['X']!, p.p['2']!),
          if (b != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Pick: ${marketLabel(b.key, p.home, p.away)} · ${pct(b.adj)}', style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}

class _StatsView extends StatelessWidget {
  const _StatsView({required this.d});
  final LiveDetail d;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    if (d.stats.isEmpty) {
      return _Empty(
        icon: Icons.bar_chart,
        title: 'No statistics yet',
        text: d.match.state == LiveState.upcoming ? 'Statistics appear once the match kicks off.' : 'The live feed has no statistics for this match.',
      );
    }
    final homeColor = cs.primary, awayColor = cs.tertiary;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                d.match.home.shortName,
                style: tt.labelLarge?.copyWith(color: homeColor, fontWeight: FontWeight.w700),
              ),
            ),
            Expanded(
              child: Text(
                d.match.away.shortName,
                textAlign: TextAlign.right,
                style: tt.labelLarge?.copyWith(color: awayColor, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final s in d.stats)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 56,
                      child: Text(s.home, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    Expanded(
                      child: Text(s.label, textAlign: TextAlign.center, style: tt.bodyMedium),
                    ),
                    SizedBox(
                      width: 56,
                      child: Text(
                        s.away,
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _StatBar(s.homeValue, s.awayValue, homeColor, awayColor),
              ],
            ),
          ),
      ],
    );
  }
}

class _StatBar extends StatelessWidget {
  const _StatBar(this.h, this.a, this.hc, this.ac);
  final double h, a;
  final Color hc, ac;
  @override
  Widget build(BuildContext context) {
    final total = h + a;
    final hf = total <= 0 ? 0.5 : h / total;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        child: Row(
          children: [
            Expanded(
              flex: (hf * 1000).round().clamp(1, 999),
              child: ColoredBox(color: hc),
            ),
            const SizedBox(width: 2),
            Expanded(
              flex: ((1 - hf) * 1000).round().clamp(1, 999),
              child: ColoredBox(color: ac),
            ),
          ],
        ),
      ),
    );
  }
}

class _EventsView extends StatelessWidget {
  const _EventsView({required this.d});
  final LiveDetail d;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    if (d.events.isEmpty) {
      return const _Empty(icon: Icons.timeline, title: 'No events yet', text: 'Goals, cards and substitutions appear here during the match.');
    }
    // newest first while live, chronological afterwards
    final list = d.match.isLive ? d.events.reversed.toList() : d.events;
    Widget icon(LiveEventKind k) => switch (k) {
      LiveEventKind.goal || LiveEventKind.penaltyGoal => const Icon(Icons.sports_soccer, size: 20),
      LiveEventKind.ownGoal => Icon(Icons.sports_soccer, size: 20, color: cs.error),
      LiveEventKind.yellow => Icon(Icons.rectangle, size: 18, color: Colors.amber.shade600),
      LiveEventKind.red => Icon(Icons.rectangle, size: 18, color: Colors.red.shade700),
      LiveEventKind.substitution => Icon(Icons.swap_horiz, size: 20, color: Colors.green.shade700),
      LiveEventKind.period => Icon(Icons.timer_outlined, size: 18, color: cs.outline),
      LiveEventKind.other => Icon(Icons.circle, size: 8, color: cs.outline),
    };
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
      itemCount: list.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final e = list[i];
        final side = e.teamId == d.match.home.id
            ? d.match.home.shortName
            : e.teamId == d.match.away.id
            ? d.match.away.shortName
            : '';
        final important = e.kind == LiveEventKind.goal || e.kind == LiveEventKind.penaltyGoal || e.kind == LiveEventKind.ownGoal || e.kind == LiveEventKind.red;
        return ListTile(
          dense: true,
          leading: SizedBox(
            width: 84,
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  child: Text(e.minute, maxLines: 1, softWrap: false, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                ),
                icon(e.kind),
              ],
            ),
          ),
          title: Text(e.text, style: important ? const TextStyle(fontWeight: FontWeight.w700) : null),
          subtitle: side.isEmpty ? null : Text(side, style: tt.bodySmall),
        );
      },
    );
  }
}

// ===================================================================== line-ups
class _LineupsView extends StatelessWidget {
  const _LineupsView({required this.d});
  final LiveDetail d;

  @override
  Widget build(BuildContext context) {
    final h = d.homeLineup, a = d.awayLineup;
    if (h == null && a == null) {
      return const _Empty(icon: Icons.groups, title: 'Line-ups not announced yet', text: 'Teams usually publish their line-ups about an hour before kick-off.');
    }
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    Widget column(LiveTeam t, Lineup? l, Color c, bool right) {
      final align = right ? CrossAxisAlignment.end : CrossAxisAlignment.start;
      Widget player(LineupPlayer p) {
        final marks = [
          if (p.subbedOut) Icon(Icons.arrow_downward, size: 14, color: cs.error),
          if (p.subbedIn) Icon(Icons.arrow_upward, size: 14, color: Colors.green.shade700),
        ];
        final number = SizedBox(
          width: 26,
          child: Text(
            p.jersey,
            textAlign: TextAlign.center,
            style: TextStyle(color: c, fontWeight: FontWeight.w800),
          ),
        );
        final name = Flexible(
          child: Text(
            p.name,
            overflow: TextOverflow.ellipsis,
            textAlign: right ? TextAlign.right : TextAlign.left,
            style: TextStyle(fontWeight: p.starter ? FontWeight.w600 : FontWeight.w400),
          ),
        );
        final pos = Text(' ${p.position} ', style: tt.bodySmall);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            mainAxisAlignment: right ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: right ? [...marks, pos, name, number] : [number, name, pos, ...marks],
          ),
        );
      }

      return Expanded(
        child: Column(
          crossAxisAlignment: align,
          children: [
            Text(
              t.shortName,
              style: tt.titleSmall?.copyWith(color: c, fontWeight: FontWeight.w800),
            ),
            if (l != null && l.formation.isNotEmpty) Text(l.formation, style: tt.bodySmall),
            const SizedBox(height: 6),
            if (l == null)
              Text('not announced', style: tt.bodySmall)
            else ...[
              for (final p in l.starters) player(p),
              const SizedBox(height: 10),
              Text('Substitutes', style: tt.labelMedium),
              const SizedBox(height: 2),
              for (final p in l.bench) player(p),
            ],
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [column(d.match.home, h, cs.primary, false), const SizedBox(width: 10), column(d.match.away, a, cs.tertiary, true)],
        ),
      ],
    );
  }
}

// ===================================================================== table
class _TableView extends StatelessWidget {
  const _TableView({required this.d});
  final LiveDetail d;

  @override
  Widget build(BuildContext context) {
    if (d.table.isEmpty) {
      return const _Empty(icon: Icons.table_chart, title: 'No table', text: 'The live feed has no standings for this competition (e.g. knockout rounds).');
    }
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    const w = 30.0;
    Widget num(String s, {bool bold = false}) => SizedBox(
      width: w,
      child: Text(
        s,
        textAlign: TextAlign.center,
        style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w400, fontSize: 13),
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
      children: [
        if (d.tableTitle.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
            child: Text(d.tableTitle, style: tt.titleSmall),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: DefaultTextStyle(
            style: tt.labelSmall!.copyWith(color: cs.outline),
            child: Row(
              children: [
                const SizedBox(width: 26, child: Text('#')),
                const Expanded(child: Text('Team')),
                for (final h in ['P', 'W', 'D', 'L', 'GD'])
                  SizedBox(
                    width: w,
                    child: Text(h, textAlign: TextAlign.center),
                  ),
                const SizedBox(
                  width: w,
                  child: Text('Pts', textAlign: TextAlign.center),
                ),
              ],
            ),
          ),
        ),
        for (final r in d.table)
          Container(
            decoration: BoxDecoration(
              color: (r.teamId == d.match.home.id || r.teamId == d.match.away.id) ? cs.primaryContainer : null,
              borderRadius: BorderRadius.circular(6),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  child: Text('${r.rank}', style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                _Logo(r.logo, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(r.team, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                ),
                num('${r.played}'),
                num('${r.won}'),
                num('${r.drawn}'),
                num('${r.lost}'),
                num(r.goalDiff),
                num('${r.points}', bold: true),
              ],
            ),
          ),
      ],
    );
  }
}

// ===================================================================== form
Color _resultColor(String r, ColorScheme cs) => switch (r) {
  'W' => Colors.green.shade600,
  'L' => cs.error,
  'D' => Colors.grey.shade600,
  _ => cs.outline,
};

class _FormBadge extends StatelessWidget {
  const _FormBadge(this.r);
  final String r;
  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: _resultColor(r, Theme.of(context).colorScheme), borderRadius: BorderRadius.circular(5)),
    child: Text(
      r.isEmpty ? '?' : r,
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
    ),
  );
}

class _FormView extends StatelessWidget {
  const _FormView({required this.d});
  final LiveDetail d;

  @override
  Widget build(BuildContext context) {
    if (d.homeForm.isEmpty && d.awayForm.isEmpty) {
      return const _Empty(icon: Icons.history, title: 'No recent games', text: 'The live feed has no recent results for these teams.');
    }
    final tt = Theme.of(context).textTheme;
    Widget team(LiveTeam t, List<FormGame> games) {
      final pts = games.fold<int>(
        0,
        (s, g) =>
            s +
            (g.result == 'W'
                ? 3
                : g.result == 'D'
                ? 1
                : 0),
      );
      return Card(
        margin: const EdgeInsets.symmetric(vertical: 6),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _Logo(t.logo, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(t.name, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  for (final g in games) Padding(padding: const EdgeInsets.only(left: 3), child: _FormBadge(g.result)),
                ],
              ),
              if (games.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('$pts of ${games.length * 3} points from the last ${games.length} games', style: tt.bodySmall),
                ),
              const Divider(height: 16),
              for (final g in games.reversed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(width: 52, child: Text(dayLabel(g.date.toLocal()).split(' ').skip(1).join(' '), style: tt.bodySmall)),
                      Text(g.home ? 'vs ' : '@ ', style: tt.bodySmall),
                      _Logo(g.opponentLogo, size: 16),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(g.opponent, overflow: TextOverflow.ellipsis),
                            if (g.competition.isNotEmpty) Text(g.competition, overflow: TextOverflow.ellipsis, style: tt.bodySmall),
                          ],
                        ),
                      ),
                      Text(g.score, style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(width: 8),
                      _FormBadge(g.result),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 24),
      children: [
        team(d.match.home, d.homeForm),
        team(d.match.away, d.awayForm),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text('Newest game at the top; badges read oldest → newest. Scores are shown home–away.', style: tt.bodySmall),
        ),
      ],
    );
  }
}

// ===================================================================== head to head
class _H2HView extends StatelessWidget {
  const _H2HView({required this.d});
  final LiveDetail d;

  @override
  Widget build(BuildContext context) {
    if (d.h2h.isEmpty) {
      return const _Empty(icon: Icons.compare_arrows, title: 'No recent meetings', text: 'The live feed lists no recent games between these two teams.');
    }
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final key = TeamMatcher([d.match.home.name, d.match.away.name]);
    var hw = 0, dr = 0, aw = 0, goals = 0;
    for (final g in d.h2h) {
      if (g.homeScore == null || g.awayScore == null) continue;
      goals += g.homeScore! + g.awayScore!;
      if (g.homeScore == g.awayScore) {
        dr++;
        continue;
      }
      final winner = g.homeScore! > g.awayScore! ? g.home : g.away;
      if ((key.resolve(winner) ?? winner) == d.match.home.name) {
        hw++;
      } else {
        aw++;
      }
    }
    final n = hw + dr + aw;
    Widget box(String v, String l, Color c) => Expanded(
      child: Column(
        children: [
          Text(
            v,
            style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: c),
          ),
          Text(l, textAlign: TextAlign.center, style: tt.bodySmall),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Text('Last $n meetings', style: tt.titleSmall),
                const SizedBox(height: 10),
                Row(
                  children: [
                    box('$hw', '${d.match.home.shortName} wins', cs.primary),
                    box('$dr', 'Draws', Colors.grey.shade600),
                    box('$aw', '${d.match.away.shortName} wins', cs.tertiary),
                  ],
                ),
                if (n > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('${(goals / n).toStringAsFixed(1)} goals per game', style: tt.bodySmall),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        for (final g in d.h2h)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 3),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                children: [
                  Text('${dayLabel(g.date.toLocal())} ${g.date.year}${g.competition.isEmpty ? '' : ' · ${g.competition}'}', style: tt.bodySmall),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          g.home,
                          textAlign: TextAlign.right,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text('${g.homeScore ?? '-'} – ${g.awayScore ?? '-'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      ),
                      Expanded(
                        child: Text(
                          g.away,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
