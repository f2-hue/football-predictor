/// Orchestration: load -> validate -> de-duplicate -> fit -> predict; history + evaluation.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'competitions.dart';
import 'data_sources.dart';
import 'models.dart';
import 'predictor.dart';

class EngineRequest {
  final String cacheDir;
  final DateTime fromUtc, toUtc; // prediction window (local day converted to UTC by the UI)
  final List<String> enabledCompetitionIds;
  final bool forceRefresh;
  EngineRequest(this.cacheDir, this.fromUtc, this.toUtc, this.enabledCompetitionIds, {this.forceRefresh = false});
}

class EngineResult {
  final List<Prediction> predictions;
  final List<String> log;
  final int rejectedOtherDivisions;
  final Map<String, dynamic> trackRecord;
  EngineResult(this.predictions, this.log, this.rejectedOtherDivisions, this.trackRecord);
}

String normaliseTeam(String s) {
  var t = s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  for (final w in ['fc', 'cf', 'ac', 'afc', 'sc', 'sk', 'fk', 'club', 'calcio', 'de', 'the', 'kv', 'krc', 'rsc', 'cd', 'ud', 'sv']) {
    t = t.replaceAll(RegExp('\\b$w\\b'), ' ');
  }
  t = t.replaceAll('manchester', 'man').replaceAll('saint', 'st').replaceAll(RegExp(r'\s+'), ' ').trim();
  return t;
}

/// Runs entirely in a background isolate (pure Dart + dart:io + http).
Future<EngineResult> runEngine(EngineRequest req, {EngineConfig cfg = const EngineConfig()}) async {
  final log = <String>[];
  final cache = Directory(req.cacheDir);
  if (req.forceRefresh && await cache.exists()) {
    for (final f in cache.listSync().whereType<File>()) {
      if (f.path.contains('fixtures')) {
        await f.delete();
      }
    }
  }
  final dl = Downloader(cache, log: log.add);
  final dom = DomesticSource(dl), uefa = UefaSource(dl, force: req.forceRefresh);
  final enabled = req.enabledCompetitionIds.toSet();
  final now = DateTime.now().toUtc();
  bool inWindow(MatchRecord m) => !m.kickoffUtc.isBefore(req.fromUtc) && m.kickoffUtc.isBefore(req.toUtc);

  final candidates = <MatchRecord>[];
  final models = <String, CompetitionModel>{};
  var rejected = 0;
  final resultsForEval = <String, MatchRecord>{};

  // ------------------------------------------------------------------ domestic
  if (domesticCompetitions.any((c) => enabled.contains(c.id))) {
    try {
      final (fx, rej) = await dom.fixtures(now, enabled);
      rejected = rej;
      log.add('fixtures file: kept ${fx.length} top-division fixtures, rejected $rej from other divisions');
      final window = fx.where(inWindow).toList();
      for (final comp in domesticCompetitions.where((c) => enabled.contains(c.id))) {
        final compFx = window.where((m) => m.competitionId == comp.id).toList();
        final hist = await dom.results(comp, now);
        for (final m in hist) {
          resultsForEval[m.key] = m;
        }
        if (compFx.isEmpty) continue;
        try {
          // fit with data strictly before the earliest kick-off in the window
          final lm = LeagueModel().fit(hist, compFx.map((m) => m.kickoffUtc).reduce((a, b) => a.isBefore(b) ? a : b), seasonCode(now), cfg);
          // early season: the fixture list of THIS division is also proof of membership
          if (lm.currentTeams.length < comp.expectedTeams) {
            lm.currentTeams.addAll(fx.where((m) => m.competitionId == comp.id).expand((m) => [m.homeId, m.awayId]));
          }
          if (lm.currentTeams.length > comp.expectedTeams) {
            log.add('warning: ${comp.name} shows ${lm.currentTeams.length} clubs (expected ${comp.expectedTeams})');
          }
          models[comp.id] = lm;
          candidates.addAll(compFx);
        } catch (e) {
          log.add('${comp.name}: model not fitted – $e');
        }
      }
    } catch (e) {
      log.add('domestic data unavailable: $e');
    }
  }

  // ------------------------------------------------------------------ UEFA
  final uefaEnabled = uefaCompetitions.where((c) => enabled.contains(c.id)).toList();
  if (uefaEnabled.isNotEmpty) {
    try {
      final sy = uefaSeasonYear(now);
      final all = <MatchRecord>[];
      // ALL three competitions feed the rating model (cross-competition strength), even if
      // only some are displayed.
      for (final comp in uefaCompetitions) {
        for (final y in [sy - 1, sy]) {
          all.addAll(await uefa.season(comp, y, current: y == sy));
        }
      }
      for (final m in all) {
        if (m.played) resultsForEval[m.key] = m;
      }
      final window = all.where((m) => inWindow(m) && !m.played && enabled.contains(m.competitionId)).toList();
      log.add('UEFA: ${all.length} validated matches loaded, ${window.length} in the selected window');
      if (window.isNotEmpty) {
        final first = window.map((m) => m.kickoffUtc).reduce((a, b) => a.isBefore(b) ? a : b);
        final um = UefaModel().fit(all, first, '$sy', cfg);
        for (final c in uefaCompetitions) {
          models[c.id] = um;
        }
        candidates.addAll(window);
      }
    } catch (e) {
      log.add('UEFA data unavailable: $e');
    }
  }

  // ------------------------------------------------------------------ de-duplicate
  final seen = <String>{};
  final teamDay = <String, String>{};
  final unique = <MatchRecord>[];
  for (final m in candidates..sort((a, b) => a.kickoffUtc.compareTo(b.kickoffUtc))) {
    if (!seen.add(m.key)) continue; // exact duplicate
    var clash = false;
    for (final t in [m.home, m.away]) {
      final k = '${m.dateKey}|${normaliseTeam(t)}';
      final prev = teamDay[k];
      if (prev != null && prev != m.competitionId) {
        log.add('duplicate/conflict: $t appears in $prev and ${m.competitionId} on ${m.dateKey} – kept the first');
        clash = true;
      }
    }
    if (clash) continue;
    for (final t in [m.home, m.away]) {
      teamDay['${m.dateKey}|${normaliseTeam(t)}'] = m.competitionId;
    }
    unique.add(m);
  }

  final preds = <Prediction>[];
  for (final m in unique) {
    final cm = models[m.competitionId];
    if (cm == null) continue;
    preds.add(predictMatch(cm, m, cfg, isUefa: competitionById(m.competitionId)!.isUefa));
  }

  // ------------------------------------------------------------------ history
  final store = HistoryStore(File('${req.cacheDir}/history.json'));
  await store.load();
  store.addAll(preds);
  final settled = store.settleAll(resultsForEval);
  if (settled > 0) log.add('settled $settled earlier predictions with final scores');
  await store.save();
  return EngineResult(preds, log, rejected, store.trackRecord());
}

// ======================================================================= history store
class HistoryStore {
  final File file;
  Map<String, Map<String, dynamic>> items = {};
  HistoryStore(this.file);

  Future<void> load() async {
    if (await file.exists()) {
      try {
        final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        items = j.map((k, v) => MapEntry(k, Map<String, dynamic>.from(v)));
      } catch (_) {
        items = {};
      }
    }
  }

  Future<void> save() async {
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(items));
  }

  void addAll(List<Prediction> preds) {
    for (final p in preds) {
      final existing = items[p.key];
      if (existing != null && existing['result'] != null) continue; // never overwrite settled
      items[p.key] = {'prediction': p.toJson(), 'result': null};
    }
  }

  int settleAll(Map<String, MatchRecord> results) {
    var n = 0;
    items.forEach((key, v) {
      if (v['result'] != null) return;
      final r = results[key];
      if (r == null || !r.played) return;
      final p = Prediction.fromJson(Map<String, dynamic>.from(v['prediction']));
      final best = p.best;
      v['result'] = {
        'hg': r.homeGoals,
        'ag': r.awayGoals,
        'pickWon': best == null
            ? null
            : settle(best.key, r.homeGoals!, r.awayGoals!, hc: r.homeCorners, ac: r.awayCorners, hy: r.homeYellow, ay: r.awayYellow),
      };
      n++;
    });
    return n;
  }

  Map<String, dynamic> trackRecord() {
    final done = items.values.where((v) => v['result'] != null).toList();
    double brier3(List<double> p, int o) => [0, 1, 2].fold(0.0, (s, i) => s + math.pow(p[i] - (i == o ? 1 : 0), 2));
    var bm = 0.0, bk = 0.0, nk = 0;
    final byVerdict = <String, List<int>>{}; // [n, wins]
    final byVerdictProb = <String, double>{};
    final bins = <int, List<double>>{}; // decile -> [n, sumP, wins]
    final byComp = <String, List<int>>{};
    for (final v in done) {
      final p = Prediction.fromJson(Map<String, dynamic>.from(v['prediction']));
      final r = Map<String, dynamic>.from(v['result']);
      final hg = r['hg'] as int, ag = r['ag'] as int;
      final o = hg > ag ? 0 : (hg == ag ? 1 : 2);
      bm += brier3([p.p['1']!, p.p['X']!, p.p['2']!], o);
      if (p.market.containsKey('1')) {
        bk += brier3([p.market['1']!, p.market['X']!, p.market['2']!], o);
        nk++;
      }
      final won = r['pickWon'] as int?;
      if (won != null && p.best != null) {
        final b = byVerdict.putIfAbsent(p.verdict, () => [0, 0]);
        b[0]++;
        b[1] += won;
        byVerdictProb[p.verdict] = (byVerdictProb[p.verdict] ?? 0) + p.best!.adj;
        final bin = (p.best!.adj * 10).floor().clamp(0, 9);
        final bb = bins.putIfAbsent(bin, () => [0, 0, 0]);
        bb[0]++;
        bb[1] += p.best!.adj;
        bb[2] += won;
        final c = byComp.putIfAbsent(p.competitionName, () => [0, 0]);
        c[0]++;
        c[1] += won;
      }
    }
    return {
      'settled': done.length,
      'pending': items.length - done.length,
      'brierModel': done.isEmpty ? null : bm / done.length,
      'brierMarket': nk == 0 ? null : bk / nk,
      'verdicts': byVerdict.map((k, v) => MapEntry(k, {'n': v[0], 'hit': v[1] / v[0], 'avgProb': byVerdictProb[k]! / v[0]})),
      'calibration': (bins.keys.toList()..sort()).map((b) => {
            'bin': '${b * 10}–${b * 10 + 10}%',
            'n': bins[b]![0].toInt(),
            'predicted': bins[b]![1] / bins[b]![0],
            'actual': bins[b]![2] / bins[b]![0],
          }).toList(),
      'competitions': byComp.map((k, v) => MapEntry(k, {'n': v[0], 'hit': v[1] / v[0]})),
    };
  }
}
