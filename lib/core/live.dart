/// Live scores, match events and statistics from ESPN's public soccer feed.
///
/// STRICT: only the whitelisted competitions are requested (one ESPN league slug per
/// competition ID) and every response must carry that same slug.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'competitions.dart';
import 'data_sources.dart' show espnSlugByCompetition;

const Map<String, String> liveSlugByCompetition = {
  ...espnSlugByCompetition,
  'UEFA-1': 'uefa.champions',
  'UEFA-14': 'uefa.europa',
  'UEFA-2019': 'uefa.europa.conf',
};

enum LiveState { upcoming, live, finished, postponed }

class LiveTeam {
  final String id, name, shortName, abbreviation, logo;
  final int? score;
  const LiveTeam({required this.id, required this.name, required this.shortName, required this.abbreviation, required this.logo, this.score});

  factory LiveTeam.fromCompetitor(Map<String, dynamic> c) {
    final t = (c['team'] as Map?)?.cast<String, dynamic>() ?? const {};
    return LiveTeam(
      id: '${t['id'] ?? ''}',
      name: '${t['displayName'] ?? t['name'] ?? '?'}',
      shortName: '${t['shortDisplayName'] ?? t['displayName'] ?? '?'}',
      abbreviation: '${t['abbreviation'] ?? ''}',
      logo: '${t['logo'] ?? ''}',
      score: int.tryParse('${c['score'] ?? ''}'),
    );
  }
}

class LiveMatch {
  final String id, slug, competitionId;
  final DateTime kickoffUtc;
  final LiveTeam home, away;
  final LiveState state;
  final String clock; // e.g. 67'  /  HT  /  FT
  final String statusText; // e.g. "Second Half", "Full Time"
  final List<LiveEvent> goalsAndCards; // from the scoreboard (summary has more)

  LiveMatch({
    required this.id,
    required this.slug,
    required this.competitionId,
    required this.kickoffUtc,
    required this.home,
    required this.away,
    required this.state,
    required this.clock,
    required this.statusText,
    this.goalsAndCards = const [],
  });

  Competition get competition => competitionById(competitionId)!;
  bool get isLive => state == LiveState.live;
}

enum LiveEventKind { goal, ownGoal, penaltyGoal, yellow, red, substitution, period, other }

class LiveEvent {
  final String minute;
  final LiveEventKind kind;
  final String teamId;
  final String text;
  const LiveEvent(this.minute, this.kind, this.teamId, this.text);
}

class LiveStat {
  final String label;
  final String home, away;
  final double homeValue, awayValue;
  const LiveStat(this.label, this.home, this.away, this.homeValue, this.awayValue);
}

class LineupPlayer {
  final String jersey, name, position;
  final bool starter, subbedIn, subbedOut;
  const LineupPlayer(this.jersey, this.name, this.position, this.starter, this.subbedIn, this.subbedOut);
}

class Lineup {
  final String formation;
  final List<LineupPlayer> players;
  const Lineup(this.formation, this.players);
  List<LineupPlayer> get starters => players.where((p) => p.starter).toList();
  List<LineupPlayer> get bench => players.where((p) => !p.starter).toList();
}

class FormGame {
  final DateTime date;
  final String opponent, opponentLogo, score, result, competition; // result W / D / L
  final bool home;
  const FormGame(this.date, this.opponent, this.opponentLogo, this.score, this.result, this.competition, this.home);
}

class H2HGame {
  final DateTime date;
  final String home, away, competition;
  final int? homeScore, awayScore;
  const H2HGame(this.date, this.home, this.away, this.homeScore, this.awayScore, this.competition);
}

class TableRow {
  final int rank;
  final String teamId, team, logo;
  final int played, won, drawn, lost, points;
  final String goalDiff;
  const TableRow(this.rank, this.teamId, this.team, this.logo, this.played, this.won, this.drawn, this.lost, this.goalDiff, this.points);
}

class LiveDetail {
  final LiveMatch match;
  final List<LiveEvent> events;
  final List<LiveStat> stats;
  final String venue;
  final Lineup? homeLineup, awayLineup;
  final List<FormGame> homeForm, awayForm;
  final String h2hSummary;
  final List<H2HGame> h2h;
  final String tableTitle;
  final List<TableRow> table;
  const LiveDetail(
    this.match,
    this.events,
    this.stats,
    this.venue, {
    this.homeLineup,
    this.awayLineup,
    this.homeForm = const [],
    this.awayForm = const [],
    this.h2hSummary = '',
    this.h2h = const [],
    this.tableTitle = '',
    this.table = const [],
  });
}

LiveState _state(Map<String, dynamic>? type) {
  final name = '${type?['name'] ?? ''}';
  if (name.contains('POSTPONED') || name.contains('CANCELED') || name.contains('ABANDONED') || name.contains('SUSPENDED')) {
    return LiveState.postponed;
  }
  switch ('${type?['state'] ?? ''}') {
    case 'in':
      return LiveState.live;
    case 'post':
      return LiveState.finished;
    default:
      return LiveState.upcoming;
  }
}

LiveEventKind _kind(Map<String, dynamic> e) {
  final t = '${(e['type'] as Map?)?['text'] ?? ''}'.toLowerCase();
  if (e['ownGoal'] == true || t.contains('own goal')) return LiveEventKind.ownGoal;
  if (t.startsWith('goal') || e['scoringPlay'] == true) {
    return (e['penaltyKick'] == true || t.contains('penalty')) ? LiveEventKind.penaltyGoal : LiveEventKind.goal;
  }
  if (e['redCard'] == true || t.contains('red card')) return LiveEventKind.red;
  if (e['yellowCard'] == true || t.contains('yellow card')) return LiveEventKind.yellow;
  if (t.contains('substitution')) return LiveEventKind.substitution;
  if (t.contains('half') || t.contains('kickoff') || t.contains('end regular') || t.contains('full time')) return LiveEventKind.period;
  return LiveEventKind.other;
}

/// Statistics shown on the match page, in this order: ESPN label -> display label.
const _statOrder = [
  ('Possession', 'Possession'),
  ('SHOTS', 'Shots'),
  ('ON GOAL', 'Shots on target'),
  ('Corner Kicks', 'Corners'),
  ('Fouls', 'Fouls'),
  ('Yellow Cards', 'Yellow cards'),
  ('Red Cards', 'Red cards'),
  ('Offsides', 'Offsides'),
  ('Saves', 'Saves'),
  ('Passes', 'Passes'),
  ('Pass Completion %', 'Pass accuracy'),
  ('Crosses', 'Crosses'),
  ('Tackles', 'Tackles'),
  ('Interceptions', 'Interceptions'),
  ('Clearances', 'Clearances'),
];

class LiveService {
  LiveService({http.Client? client}) : _c = client ?? http.Client();
  final http.Client _c;

  Future<Map<String, dynamic>> _get(String url) async {
    final r = await _c.get(Uri.parse(url), headers: {'User-Agent': 'football-predictor-app/1.0'}).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true)) as Map<String, dynamic>;
  }

  static String _ymd(DateTime d) => '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  /// Matches of one competition whose kick-off falls inside [fromUtc, toUtc).
  Future<List<LiveMatch>> scoreboard(String competitionId, DateTime fromUtc, DateTime toUtc) async {
    final slug = liveSlugByCompetition[competitionId];
    if (slug == null) return [];
    final dates = <String>{_ymd(fromUtc), _ymd(toUtc.subtract(const Duration(seconds: 1)))};
    final out = <String, LiveMatch>{};
    for (final d in dates) {
      final j = await _get('https://site.api.espn.com/apis/site/v2/sports/soccer/$slug/scoreboard?dates=$d');
      final leagues = (j['leagues'] as List?) ?? const [];
      if (leagues.isEmpty || (leagues.first as Map)['slug'] != slug) continue; // strict whitelist
      for (final e in (j['events'] as List? ?? const [])) {
        final m = _parseEvent(e as Map<String, dynamic>, slug, competitionId);
        if (m == null || m.kickoffUtc.isBefore(fromUtc) || !m.kickoffUtc.isBefore(toUtc)) continue;
        out[m.id] = m;
      }
    }
    return out.values.toList()..sort((a, b) => a.kickoffUtc.compareTo(b.kickoffUtc));
  }

  LiveMatch? _parseEvent(Map<String, dynamic> e, String slug, String competitionId) {
    try {
      final comps = (e['competitions'] as List?) ?? const [];
      if (comps.isEmpty) return null;
      final c0 = comps.first as Map<String, dynamic>;
      final competitors = (c0['competitors'] as List? ?? const []).cast<Map<String, dynamic>>();
      final h = competitors.where((c) => c['homeAway'] == 'home').firstOrNull;
      final a = competitors.where((c) => c['homeAway'] == 'away').firstOrNull;
      if (h == null || a == null) return null;
      final status = (e['status'] as Map?)?.cast<String, dynamic>() ?? const {};
      final type = (status['type'] as Map?)?.cast<String, dynamic>();
      final st = _state(type);
      final clock = switch (st) {
        LiveState.live => '${type?['shortDetail'] ?? status['displayClock'] ?? ''}',
        LiveState.finished => '${type?['shortDetail'] ?? 'FT'}',
        LiveState.postponed => 'PP',
        LiveState.upcoming => '',
      };
      final events = <LiveEvent>[
        for (final d in (c0['details'] as List? ?? const []).cast<Map<String, dynamic>>())
          LiveEvent(
            '${(d['clock'] as Map?)?['displayValue'] ?? ''}',
            _kind(d),
            '${(d['team'] as Map?)?['id'] ?? ''}',
            [
              for (final x in ((d['athletesInvolved'] as List?) ?? const []).cast<Map>()) '${x['displayName'] ?? ''}',
              // the summary header uses 'participants' instead
              for (final x in ((d['participants'] as List?) ?? const []).cast<Map>()) '${(x['athlete'] as Map?)?['displayName'] ?? ''}',
            ].where((n) => n.isNotEmpty).join(', '),
          ),
      ];
      return LiveMatch(
        id: '${e['id']}',
        slug: slug,
        competitionId: competitionId,
        kickoffUtc: DateTime.parse('${e['date']}').toUtc(),
        home: LiveTeam.fromCompetitor(h),
        away: LiveTeam.fromCompetitor(a),
        state: st,
        clock: clock,
        statusText: '${type?['description'] ?? ''}',
        goalsAndCards: events.where((x) => x.kind != LiveEventKind.other && x.kind != LiveEventKind.substitution).toList(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Full match centre: timeline of events and team statistics.
  Future<LiveDetail> detail(LiveMatch m) async {
    final j = await _get('https://site.api.espn.com/apis/site/v2/sports/soccer/${m.slug}/summary?event=${m.id}');
    // refresh score/clock from the summary header when present
    var match = m;
    final hc = (((j['header'] as Map?)?['competitions'] as List?) ?? const []).cast<Map<String, dynamic>>().firstOrNull;
    if (hc != null) {
      final parsed = _parseEvent(
        {
          'id': m.id,
          'date': hc['date'] ?? m.kickoffUtc.toIso8601String(),
          'status': hc['status'],
          'competitions': [hc],
        },
        m.slug,
        m.competitionId,
      );
      if (parsed != null) match = parsed;
    }
    final events = <LiveEvent>[];
    for (final k in (j['keyEvents'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final kind = _kind(k);
      final text = '${k['text'] ?? (k['type'] as Map?)?['text'] ?? ''}'.trim();
      if (text.isEmpty) continue;
      events.add(LiveEvent('${(k['clock'] as Map?)?['displayValue'] ?? ''}', kind, '${(k['team'] as Map?)?['id'] ?? ''}', text));
    }
    final stats = <LiveStat>[];
    final teams = (((j['boxscore'] as Map?)?['teams'] as List?) ?? const []).cast<Map<String, dynamic>>();
    Map<String, String> statsOf(String side) {
      final t = teams.where((t) => t['homeAway'] == side).firstOrNull;
      return {
        for (final s in ((t?['statistics'] as List?) ?? const []).cast<Map<String, dynamic>>()) '${s['label'] ?? s['name']}': '${s['displayValue'] ?? ''}',
      };
    }

    final hs = statsOf('home'), as = statsOf('away');
    for (final (key, label) in _statOrder) {
      final h = hs[key], a = as[key];
      if (h == null || a == null) continue;
      double v(String s) => double.tryParse(s.replaceAll('%', '')) ?? 0;
      var hv = v(h), av = v(a);
      var hd = h, ad = a;
      if (key == 'Possession') {
        hd = '${hv.round()}%';
        ad = '${av.round()}%';
      } else if (key.endsWith('%')) {
        if (hv <= 1 && av <= 1) {
          hv *= 100;
          av *= 100;
        }
        hd = '${hv.round()}%';
        ad = '${av.round()}%';
      }
      stats.add(LiveStat(label, hd, ad, hv, av));
    }
    final venue = '${(((j['gameInfo'] as Map?)?['venue'] as Map?)?['fullName']) ?? ''}';

    // ---- line-ups (published about an hour before kick-off)
    Lineup? lineup(String side) {
      final r = ((j['rosters'] as List?) ?? const []).cast<Map<String, dynamic>>().where((r) => r['homeAway'] == side).firstOrNull;
      final roster = ((r?['roster'] as List?) ?? const []).cast<Map<String, dynamic>>();
      if (r == null || roster.isEmpty) return null;
      final players = [
        for (final p in roster)
          LineupPlayer(
            '${p['jersey'] ?? ''}',
            '${(p['athlete'] as Map?)?['displayName'] ?? '?'}',
            '${(p['position'] as Map?)?['abbreviation'] ?? ''}',
            p['starter'] == true,
            p['subbedIn'] == true,
            p['subbedOut'] == true,
          ),
      ];
      final placed = roster.where((p) => p['starter'] == true).toList();
      // starters in formation order (goalkeeper first)
      final order = {for (final p in placed) '${(p['athlete'] as Map?)?['displayName']}': int.tryParse('${p['formationPlace'] ?? ''}') ?? 99};
      players.sort((a, b) => a.starter != b.starter ? (a.starter ? -1 : 1) : (a.starter ? (order[a.name] ?? 99).compareTo(order[b.name] ?? 99) : 0));
      return Lineup('${r['formation'] ?? ''}', players);
    }

    // ---- last five games of each team
    List<FormGame> form(String teamId) {
      final t = ((j['lastFiveGames'] as List?) ?? const []).cast<Map<String, dynamic>>().where((t) => '${(t['team'] as Map?)?['id']}' == teamId).firstOrNull;
      return [
        for (final e in ((t?['events'] as List?) ?? const []).cast<Map<String, dynamic>>())
          FormGame(
            DateTime.tryParse('${e['gameDate']}')?.toUtc() ?? DateTime(2000),
            '${(e['opponent'] as Map?)?['displayName'] ?? '?'}',
            '${e['opponentLogo'] ?? (e['opponent'] as Map?)?['logo'] ?? ''}',
            // ESPN's 'score' is winner-first; build home–away from the separate fields
            (e['homeTeamScore'] != null && e['awayTeamScore'] != null) ? '${e['homeTeamScore']}-${e['awayTeamScore']}' : '${e['score'] ?? ''}',
            '${e['gameResult'] ?? ''}',
            '${e['leagueAbbreviation'] ?? e['leagueName'] ?? ''}',
            '${e['homeTeamId']}' == teamId,
          ),
      ];
    }

    // ---- head to head (last meetings)
    var h2hSummary = '';
    final h2h = <H2HGame>[];
    for (final series in ((j['seasonseries'] as List?) ?? const []).cast<Map<String, dynamic>>()) {
      if (h2hSummary.isEmpty) h2hSummary = '${series['summary'] ?? ''}';
      for (final e in ((series['events'] as List?) ?? const []).cast<Map<String, dynamic>>()) {
        final cs = ((e['competitors'] as List?) ?? const []).cast<Map<String, dynamic>>();
        final h = cs.where((c) => c['homeAway'] == 'home').firstOrNull, a = cs.where((c) => c['homeAway'] == 'away').firstOrNull;
        if (h == null || a == null || '${(e['statusType'] as Map?)?['state'] ?? e['status']}' != 'post') continue;
        if (h2h.any((x) => x.date == DateTime.tryParse('${e['date']}'))) continue;
        h2h.add(
          H2HGame(
            DateTime.tryParse('${e['date']}')?.toUtc() ?? DateTime(2000),
            '${(h['team'] as Map?)?['displayName']}',
            '${(a['team'] as Map?)?['displayName']}',
            int.tryParse('${h['score']}'),
            int.tryParse('${a['score']}'),
            '${e['competitionName'] ?? ''}',
          ),
        );
      }
    }
    h2h.sort((x, y) => y.date.compareTo(x.date));

    // ---- standings table of this competition
    final groups = ((((j['standings'] as Map?)?['groups']) as List?) ?? const []).cast<Map<String, dynamic>>();
    var tableTitle = '';
    final table = <TableRow>[];
    // pick the group that contains one of the two teams (UEFA: league phase = one table)
    String entryTeamId(dynamic e) => '${(e as Map)['team'] is Map ? (e['team'] as Map)['id'] : e['id']}';
    final g =
        groups
            .where(
              (g) => ((((g['standings'] as Map?)?['entries']) as List?) ?? const []).any(
                (e) => entryTeamId(e) == match.home.id || entryTeamId(e) == match.away.id,
              ),
            )
            .firstOrNull ??
        groups.firstOrNull;
    if (g != null) {
      tableTitle = '${g['header'] ?? ''}';
      final entries = ((((g['standings'] as Map?)?['entries']) as List?) ?? const []).cast<Map<String, dynamic>>();
      for (var i = 0; i < entries.length; i++) {
        final e = entries[i];
        final st = {
          for (final x in ((e['stats'] as List?) ?? const []).cast<Map<String, dynamic>>()) '${x['abbreviation'] ?? x['name']}': '${x['displayValue'] ?? ''}',
        };
        int n(String k) => int.tryParse(st[k] ?? '') ?? 0;
        final team = e['team'];
        table.add(
          TableRow(
            int.tryParse(st['R'] ?? '') ?? i + 1,
            entryTeamId(e),
            '${team is Map ? team['displayName'] : team}',
            '${(e['logo'] is List && (e['logo'] as List).isNotEmpty) ? ((e['logo'] as List).first as Map)['href'] : (team is Map ? team['logo'] ?? '' : '')}',
            n('GP'),
            n('W'),
            n('D'),
            n('L'),
            st['GD'] ?? '0',
            n('P'),
          ),
        );
      }
      table.sort((a, b) => a.rank.compareTo(b.rank));
    }
    return LiveDetail(
      match,
      events,
      stats,
      venue,
      homeLineup: lineup('home'),
      awayLineup: lineup('away'),
      homeForm: form(match.home.id),
      awayForm: form(match.away.id),
      h2hSummary: h2hSummary,
      h2h: h2h,
      tableTitle: tableTitle,
      table: table,
    );
  }
}
