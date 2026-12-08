/// Data download + parsing for football-data.co.uk (domestic) and match.uefa.com (UEFA).
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'competitions.dart';
import 'models.dart';

/// Downloads with an on-disk cache so the app works offline and is gentle on sources.
class Downloader {
  final Directory cacheDir;
  final void Function(String)? log;
  Downloader(this.cacheDir, {this.log});

  /// Plain download, no file cache (gzip is negotiated automatically by dart:io).
  Future<String> fetch(Uri url) async {
    final r = await http.get(url, headers: {'User-Agent': 'football-predictor-app/1.0'}).timeout(const Duration(seconds: 60));
    if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}', uri: url);
    return utf8.decode(r.bodyBytes, allowMalformed: true);
  }

  Future<String> get(Uri url, String cacheName, Duration maxAge) async {
    final f = File('${cacheDir.path}/$cacheName');
    if (await f.exists()) {
      final age = DateTime.now().difference(await f.lastModified());
      if (age < maxAge) return f.readAsString();
    }
    try {
      final r = await http.get(url, headers: {'User-Agent': 'football-predictor-app/1.0'}).timeout(const Duration(seconds: 45));
      if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}', uri: url);
      final body = utf8.decode(r.bodyBytes, allowMalformed: true);
      await f.parent.create(recursive: true);
      await f.writeAsString(body);
      return body;
    } catch (e) {
      if (await f.exists()) {
        log?.call('download failed ($e) – using cached $cacheName');
        return f.readAsString();
      }
      rethrow;
    }
  }
}

// ---------------------------------------------------------------- CSV
List<Map<String, String>> parseCsv(String text) {
  if (text.startsWith('﻿')) text = text.substring(1);
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        cell.write(ch);
      }
    } else if (ch == '"') {
      inQuotes = true;
    } else if (ch == ',') {
      row.add(cell.toString());
      cell.clear();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      if (row.any((c) => c.isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      cell.write(ch);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    row.add(cell.toString());
    if (row.any((c) => c.isNotEmpty)) rows.add(row);
  }
  if (rows.isEmpty) return [];
  final header = rows.first.map((h) => h.trim()).toList();
  return [
    for (final r in rows.skip(1))
      {for (var i = 0; i < header.length && i < r.length; i++) header[i]: r[i].trim()}
  ];
}

double? _d(String? s) => (s == null || s.isEmpty) ? null : double.tryParse(s);

// ---------------------------------------------------------------- seasons / time
/// Domestic season code: 2026-12-07 -> '2627'.
String seasonCode(DateTime d, {int offset = 0}) {
  final start = (d.month >= 7 ? d.year : d.year - 1) + offset;
  String two(int y) => (y % 100).toString().padLeft(2, '0');
  return '${two(start)}${two(start + 1)}';
}

/// UEFA seasonYear = year the season ends: 2026/27 -> 2027.
int uefaSeasonYear(DateTime d) => d.month >= 7 ? d.year + 1 : d.year;

/// football-data.co.uk times are UK local time. Convert to UTC (handles BST).
DateTime ukToUtc(int y, int m, int d, int hh, int mm) {
  DateTime lastSunday(int year, int month) {
    var t = DateTime.utc(year, month + 1, 1).subtract(const Duration(days: 1));
    while (t.weekday != DateTime.sunday) {
      t = t.subtract(const Duration(days: 1));
    }
    return t;
  }

  final naive = DateTime.utc(y, m, d, hh, mm);
  final bstStart = lastSunday(y, 3).add(const Duration(hours: 1));
  final bstEnd = lastSunday(y, 10).add(const Duration(hours: 1));
  final inBst = naive.isAfter(bstStart) && naive.isBefore(bstEnd);
  return inBst ? naive.subtract(const Duration(hours: 1)) : naive;
}

DateTime? _ukDate(String date, String time) {
  final p = date.split('/');
  if (p.length != 3) return null;
  var y = int.tryParse(p[2]) ?? 0;
  if (y < 100) y += 2000;
  final m = int.tryParse(p[1]) ?? 0, d = int.tryParse(p[0]) ?? 0;
  var hh = 15, mm = 0;
  final t = time.split(':');
  if (t.length == 2) {
    hh = int.tryParse(t[0]) ?? 15;
    mm = int.tryParse(t[1]) ?? 0;
  }
  if (m < 1 || d < 1) return null;
  return ukToUtc(y, m, d, hh, mm);
}

// ---------------------------------------------------------------- domestic
const _fdBase = 'https://www.football-data.co.uk';

MatchRecord? _fdRow(Map<String, String> r, Competition comp, String season) {
  final home = r['HomeTeam'], away = r['AwayTeam'];
  if (home == null || away == null || home.isEmpty || away.isEmpty) return null;
  final ko = _ukDate(r['Date'] ?? '', r['Time'] ?? '');
  if (ko == null) return null;
  final hg = _d(r['FTHG']), ag = _d(r['FTAG']);
  final odds = <String, double>{};
  void o(String k, String col) {
    final v = _d(r[col]);
    if (v != null) odds[k] = v;
  }
  o('1', 'AvgH');
  o('X', 'AvgD');
  o('2', 'AvgA');
  o('O2.5', 'Avg>2.5');
  o('U2.5', 'Avg<2.5');
  o('ah_line', 'AHh');
  o('ah_home', 'AvgAHH');
  o('ah_away', 'AvgAHA');
  return MatchRecord(
    competitionId: comp.id,
    competitionName: comp.name,
    sourceMatchId: '${comp.sourceCode}-${r['Date']}-$home-$away',
    kickoffUtc: ko,
    season: season,
    home: home,
    away: away,
    homeCountry: comp.country,
    awayCountry: comp.country,
    homeGoals: hg?.toInt(),
    awayGoals: ag?.toInt(),
    homeXg: _d(r['HxG']),
    awayXg: _d(r['AxG']),
    homeCorners: _d(r['HC']),
    awayCorners: _d(r['AC']),
    homeYellow: _d(r['HY']),
    awayYellow: _d(r['AY']),
    referee: r['Referee'] ?? '',
    odds: odds,
    stage: comp.shortName,
    status: hg != null ? 'FINISHED' : 'UPCOMING',
  );
}

class DomesticSource {
  final Downloader dl;
  DomesticSource(this.dl);

  /// Results of the current and previous season for one whitelisted division.
  Future<List<MatchRecord>> results(Competition comp, DateTime today) async {
    final out = <MatchRecord>[];
    for (final off in [-1, 0]) {
      final sc = seasonCode(today, offset: off);
      final maxAge = off == 0 ? const Duration(hours: 6) : const Duration(days: 30);
      try {
        final txt = await dl.get(Uri.parse('$_fdBase/mmz4281/$sc/${comp.sourceCode}.csv'), 'fd_${sc}_${comp.sourceCode}.csv', maxAge);
        for (final r in parseCsv(txt)) {
          // STRICT: the row's division code must be exactly this competition's code
          if ((r['Div'] ?? comp.sourceCode) != comp.sourceCode) continue;
          final m = _fdRow(r, comp, sc);
          if (m != null && m.played) out.add(m);
        }
      } catch (e) {
        dl.log?.call('could not load ${comp.name} $sc: $e');
      }
    }
    return out;
  }

  /// Upcoming fixtures. The file mixes many divisions (E1, D2, I2 …) – only whitelisted
  /// first-division codes are kept; everything else is rejected and counted.
  Future<(List<MatchRecord>, int)> fixtures(DateTime today, Set<String> enabledIds) async {
    final txt = await dl.get(Uri.parse('$_fdBase/fixtures.csv'), 'fd_fixtures.csv', const Duration(hours: 3));
    final out = <MatchRecord>[];
    var rejected = 0;
    for (final r in parseCsv(txt)) {
      final comp = domesticBySourceCode(r['Div'] ?? '');
      if (comp == null || !enabledIds.contains(comp.id)) {
        rejected++;
        continue;
      }
      final m = _fdRow(r, comp, seasonCode(today));
      if (m != null) out.add(m);
    }
    return (out, rejected);
  }
}

// ---------------------------------------------------------------- UEFA
const _uefaBase = 'https://match.uefa.com/v5/matches';

class UefaSource {
  final Downloader dl;
  final bool force; // user pressed refresh: update the current season now (incrementally)
  UefaSource(this.dl, {this.force = false});

  /// All validated matches (incl. qualifiers) of one competition season.
  /// Raw UEFA JSON is large, so only a compact parsed copy is cached. Past seasons are
  /// downloaded once; the current season is refreshed incrementally (recent date window).
  Future<List<MatchRecord>> season(Competition comp, int seasonYear, {required bool current}) async {
    final f = File('${dl.cacheDir.path}/uefa_compact_${comp.sourceCode}_$seasonYear.json');
    Map<String, MatchRecord> byId = {};
    DateTime? fetched;
    if (await f.exists()) {
      try {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        fetched = DateTime.parse(j['fetched']);
        for (final m in (j['matches'] as List)) {
          final r = MatchRecord.fromJson(Map<String, dynamic>.from(m));
          byId[r.sourceMatchId] = r;
        }
      } catch (_) {
        byId = {};
        fetched = null;
      }
    }
    final now = DateTime.now().toUtc();
    final fresh = fetched != null && (!current || (!force && now.difference(fetched) < const Duration(hours: 2)));
    if (fresh) return byId.values.toList();
    try {
      final Uri base;
      if (fetched == null || byId.isEmpty) {
        base = Uri.parse('$_uefaBase?competitionId=${comp.sourceCode}&seasonYear=$seasonYear&order=ASC');
      } else {
        // incremental: everything from 10 days before the last refresh to 6 weeks ahead
        String d(DateTime t) => t.toIso8601String().substring(0, 10);
        base = Uri.parse('$_uefaBase?competitionId=${comp.sourceCode}&seasonYear=$seasonYear'
            '&fromDate=${d(fetched.subtract(const Duration(days: 10)))}&toDate=${d(now.add(const Duration(days: 42)))}&order=ASC');
      }
      const limit = 500;
      for (var offset = 0; offset < 5000; offset += limit) {
        final txt = await dl.fetch(Uri.parse('$base&offset=$offset&limit=$limit'));
        final data = jsonDecode(txt);
        if (data is! List) break;
        for (final m in data) {
          final rec = parseUefaMatch(Map<String, dynamic>.from(m), comp);
          if (rec != null) byId[rec.sourceMatchId] = rec;
        }
        if (data.length < limit) break;
      }
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode({'fetched': now.toIso8601String(), 'matches': byId.values.map((m) => m.toJson()).toList()}));
    } catch (e) {
      if (byId.isEmpty) rethrow;
      dl.log?.call('UEFA ${comp.shortName} $seasonYear refresh failed ($e) – using cached data');
    }
    return byId.values.toList();
  }
}

/// Parse + validate one UEFA match. Returns null when ANY strict rule fails.
MatchRecord? parseUefaMatch(Map<String, dynamic> m, Competition expected) {
  final c = m['competition'];
  if (c is! Map) return null;
  // 1) competition must be exactly the whitelisted ID with men's adult club metadata
  if ('${c['id']}' != expected.sourceCode) return null;
  if (c['age'] != UefaRules.allowedAge || c['sex'] != UefaRules.allowedSex || c['teamCategory'] != UefaRules.allowedTeamCategory) {
    return null;
  }
  final h = m['homeTeam'], a = m['awayTeam'];
  if (h is! Map || a is! Map) return null;
  // 2) both clubs must be senior men's first teams, not placeholders ("Winner match 5")
  for (final t in [h, a]) {
    if (t['isPlaceHolder'] == true) return null;
    if (t['teamTypeDetail'] != null && t['teamTypeDetail'] != UefaRules.allowedTeamType) return null;
  }
  final ko = DateTime.tryParse(m['kickOffTime']?['dateTime'] ?? '');
  if (ko == null) return null;
  final status = '${m['status'] ?? ''}';
  int? hg, ag;
  final score = m['score'];
  if (status == 'FINISHED' && score is Map) {
    final reg = score['regular'] ?? score['total'];
    if (reg is Map) {
      hg = (reg['home'] as num?)?.toInt();
      ag = (reg['away'] as num?)?.toInt();
    }
  }
  final round = (m['round']?['metaData']?['name'] ?? '') as String;
  final md = (m['matchday']?['longName'] ?? '') as String;
  final leg = m['leg']?['number'];
  final stage = [round, if (md.isNotEmpty && round == 'League Phase') md, if (leg != null) 'leg $leg'].join(' · ');
  String refName = '';
  final refs = m['referees'];
  if (refs is List) {
    for (final r in refs) {
      if (r is Map && (r['role'] == 'REFEREE' || refs.length == 1)) {
        refName = '${r['person']?['translations']?['name']?['EN'] ?? ''}';
        break;
      }
    }
  }
  return MatchRecord(
    competitionId: expected.id,
    competitionName: expected.name,
    sourceMatchId: '${m['id']}',
    kickoffUtc: ko.toUtc(),
    season: '${m['seasonYear']}',
    home: '${h['internationalName']}',
    away: '${a['internationalName']}',
    homeId: 'U${h['id']}',
    awayId: 'U${a['id']}',
    homeCountry: '${h['countryCode'] ?? ''}',
    awayCountry: '${a['countryCode'] ?? ''}',
    homeGoals: hg,
    awayGoals: ag,
    referee: refName,
    stage: stage,
    neutral: round == 'Final',
    status: status,
  );
}

// ---------------------------------------------------------------- ESPN (domestic fixture calendar)
/// football-data.co.uk's fixtures file only lists the next few days. ESPN's public
/// scoreboard gives the fixture calendar of each league for ANY date, so it is used as a
/// second fixture source. STRICT: each competition maps to exactly one ESPN league slug,
/// and the slug in the response must match it – no search by country or club.
const Map<String, String> espnSlugByCompetition = {
  'FD-E0': 'eng.1',
  'FD-SP1': 'esp.1',
  'FD-I1': 'ita.1',
  'FD-D1': 'ger.1',
  'FD-F1': 'fra.1',
  'FD-P1': 'por.1',
  'FD-N1': 'ned.1',
  'FD-B1': 'bel.1',
  'FD-SC0': 'sco.1',
  'FD-G1': 'gre.1',
};

class EspnSource {
  final Downloader dl;
  final bool force;
  EspnSource(this.dl, {this.force = false});

  /// Fixtures of one competition on one UTC calendar date. Team names are ESPN's; the
  /// engine maps them to the football-data names used by the model.
  Future<List<MatchRecord>> fixtures(Competition comp, DateTime dayUtc, String season) async {
    final slug = espnSlugByCompetition[comp.id];
    if (slug == null) return [];
    final ymd = '${dayUtc.year}${dayUtc.month.toString().padLeft(2, '0')}${dayUtc.day.toString().padLeft(2, '0')}';
    final today = DateTime.now().toUtc();
    final ageDays = DateTime.utc(dayUtc.year, dayUtc.month, dayUtc.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    // past days rarely change; today/upcoming days are refreshed more often
    final maxAge = force ? Duration.zero : (ageDays < -1 ? const Duration(days: 7) : const Duration(hours: 2));
    final txt = await dl.get(Uri.parse('https://site.api.espn.com/apis/site/v2/sports/soccer/$slug/scoreboard?dates=$ymd'),
        'espn_fixtures_${slug}_$ymd.json', maxAge);
    final j = jsonDecode(txt) as Map<String, dynamic>;
    final leagues = (j['leagues'] as List?) ?? const [];
    if (leagues.isEmpty || (leagues.first as Map)['slug'] != slug) {
      throw StateError('ESPN returned a different league for $slug – ignored');
    }
    final out = <MatchRecord>[];
    for (final e in (j['events'] as List? ?? const [])) {
      try {
        final ev = e as Map<String, dynamic>;
        final comps = (ev['competitions'] as List?) ?? const [];
        if (comps.isEmpty) continue;
        final c0 = comps.first as Map<String, dynamic>;
        final type = ((ev['status'] as Map?)?['type'] as Map?) ?? const {};
        final stName = '${type['name'] ?? ''}';
        if (stName.contains('POSTPONED') || stName.contains('CANCELED') || stName.contains('ABANDONED')) continue;
        String? home, away;
        int? hg, ag;
        for (final t in (c0['competitors'] as List? ?? const [])) {
          final tm = t as Map<String, dynamic>;
          final name = '${(tm['team'] as Map?)?['displayName'] ?? ''}'.trim();
          final score = int.tryParse('${tm['score'] ?? ''}');
          if (tm['homeAway'] == 'home') {
            home = name;
            hg = score;
          } else if (tm['homeAway'] == 'away') {
            away = name;
            ag = score;
          }
        }
        if (home == null || away == null || home.isEmpty || away.isEmpty) continue;
        final ko = DateTime.parse('${ev['date']}').toUtc();
        final state = '${type['state'] ?? ''}';
        final finished = state == 'post' && type['completed'] == true;
        out.add(MatchRecord(
          competitionId: comp.id,
          competitionName: comp.name,
          sourceMatchId: 'espn-${ev['id']}',
          kickoffUtc: ko,
          season: season,
          home: home,
          away: away,
          homeCountry: comp.country,
          awayCountry: comp.country,
          homeGoals: finished ? hg : null,
          awayGoals: finished ? ag : null,
          stage: comp.shortName,
          status: finished ? 'FINISHED' : (state == 'in' ? 'LIVE' : 'UPCOMING'),
        ));
      } catch (_) {
        // one malformed event must not hide the rest of the day
      }
    }
    return out;
  }
}
