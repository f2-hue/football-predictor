/// Models per competition + prediction + disciplined market selection.
library;

import 'dart:math' as math;

import 'markets.dart';
import 'models.dart';
import 'rating_model.dart';

/// Settings validated by the Python backtests (see About screen).
class EngineConfig {
  final double halfLifeDays;
  final double prevSeasonFactor;
  final double ridge;
  final double xgWeight;
  final double modelWeight; // share of model vs bookmaker market when odds exist
  final double cornerVar, cardVar, cornerShrink, cardShrink;
  final double trivial, selectMin, leanMin, disagreeResult, disagreeGoals;
  final int minTeamMatches;
  // UEFA model
  final double uefaHalfLifeDays, uefaRidge, uefaGoalCap, uefaAssocRidge;
  final bool uefaAssocPrior;

  const EngineConfig({
    this.halfLifeDays = 180,
    this.prevSeasonFactor = 0.7,
    this.ridge = 3.0,
    this.xgWeight = 0.6,
    this.modelWeight = 0.2,
    this.cornerVar = 1.3,
    this.cardVar = 1.35,
    this.cornerShrink = 0.8,
    this.cardShrink = 0.9,
    this.trivial = 0.88,
    this.selectMin = 0.80,
    this.leanMin = 0.72,
    this.disagreeResult = 0.12,
    this.disagreeGoals = 0.10,
    this.minTeamMatches = 6,
    this.uefaHalfLifeDays = 365,
    // UEFA settings chosen by walk-forward backtest on 2025/26 (961 matches):
    // 1X2 Brier 0.607 -> 0.582 (naive baseline 0.628)
    this.uefaRidge = 12.0,
    this.uefaGoalCap = 4,
    this.uefaAssocPrior = true,
    this.uefaAssocRidge = 3.0,
  });
}

double _weight(DateTime d, DateTime today, double halfLife, {double factor = 1}) {
  final days = math.max(today.difference(d).inHours / 24.0, 0.0);
  return math.pow(0.5, days / halfLife).toDouble() * factor;
}

double fitRho(List<(int, int, double, double, double)> data) {
  var best = -0.05, bestLl = -double.infinity;
  for (var r = -0.15; r <= 0.1001; r += 0.01) {
    var ll = 0.0;
    for (final (hg, ag, lh, la, w) in data) {
      if (hg <= 1 && ag <= 1) ll += w * math.log(dcTau(hg, ag, lh, la, r));
    }
    if (ll > bestLl) {
      bestLl = ll;
      best = r;
    }
  }
  return best;
}

/// Everything a single competition needs to predict a match.
abstract class CompetitionModel {
  RatingModel get goals;
  RatingModel? get corners;
  RatingModel? get cards;
  double get rho;
  Map<String, (double, int)> get refFactor;
  int matchesThisSeason(String team);

  /// Team IDs officially in the competition this season (membership validation).
  Set<String> get currentTeams;
}

class LeagueModel implements CompetitionModel {
  @override
  late RatingModel goals;
  @override
  RatingModel? corners, cards;
  @override
  double rho = -0.05;
  @override
  final Map<String, (double, int)> refFactor = {};
  final Map<String, int> _nCurrent = {};
  @override
  Set<String> currentTeams = {};

  @override
  int matchesThisSeason(String team) => _nCurrent[team] ?? 0;

  LeagueModel fit(List<MatchRecord> matches, DateTime today, String currentSeason, EngineConfig cfg) {
    final played = matches.where((m) => m.played && m.kickoffUtc.isBefore(today)).toList();
    if (played.length < 30) throw StateError('only ${played.length} matches');
    currentTeams = {for (final m in played.where((m) => m.season == currentSeason)) ...[m.homeId, m.awayId]};
    final prevTeams = {for (final m in played.where((m) => m.season != currentSeason)) ...[m.homeId, m.awayId]};
    final prior = <String, (double, double)>{
      if (prevTeams.isNotEmpty)
        for (final t in currentTeams.difference(prevTeams)) t: (-0.20, -0.15) // promoted clubs
    };
    final rg = <RatingRow>[], rc = <RatingRow>[], ry = <RatingRow>[];
    for (final m in played) {
      final w = _weight(m.kickoffUtc, today, cfg.halfLifeDays, factor: m.season == currentSeason ? 1 : cfg.prevSeasonFactor);
      final yh = m.homeXg != null && m.awayXg != null ? cfg.xgWeight * m.homeXg! + (1 - cfg.xgWeight) * m.homeGoals! : m.homeGoals!.toDouble();
      final ya = m.homeXg != null && m.awayXg != null ? cfg.xgWeight * m.awayXg! + (1 - cfg.xgWeight) * m.awayGoals! : m.awayGoals!.toDouble();
      rg.add(RatingRow(m.homeId, m.awayId, yh, ya, w));
      if (m.homeCorners != null && m.awayCorners != null) rc.add(RatingRow(m.homeId, m.awayId, m.homeCorners!, m.awayCorners!, w));
      if (m.homeYellow != null && m.awayYellow != null) ry.add(RatingRow(m.homeId, m.awayId, m.homeYellow!, m.awayYellow!, w));
      if (m.season == currentSeason) {
        _nCurrent[m.homeId] = (_nCurrent[m.homeId] ?? 0) + 1;
        _nCurrent[m.awayId] = (_nCurrent[m.awayId] ?? 0) + 1;
      }
    }
    goals = RatingModel(ridge: cfg.ridge, prior: prior).fit(rg);
    if (rc.length >= 30) corners = RatingModel(ridge: cfg.ridge * 1.5).fit(rc);
    if (ry.length >= 30) cards = RatingModel(ridge: cfg.ridge * 2).fit(ry);
    rho = fitRho([
      for (final m in played)
        (() {
          final (lh, la) = goals.expect(m.homeId, m.awayId);
          return (m.homeGoals!, m.awayGoals!, lh, la, _weight(m.kickoffUtc, today, cfg.halfLifeDays));
        })()
    ]);
    if (cards != null) {
      final acc = <String, List<double>>{};
      for (final m in played) {
        if (m.referee.isEmpty || m.homeYellow == null) continue;
        final (eh, ea) = cards!.expect(m.homeId, m.awayId);
        final a = acc.putIfAbsent(m.referee, () => [0, 0, 0]);
        a[0] += m.homeYellow! + m.awayYellow!;
        a[1] += eh + ea;
        a[2] += 1;
      }
      const k = 8.0;
      acc.forEach((ref, a) {
        final perGame = a[1] / a[2];
        refFactor[ref] = ((a[0] + k * perGame) / (a[1] + k * perGame), a[2].toInt());
      });
    }
    return this;
  }
}

/// One pooled model for all UEFA club competitions (cross-league strengths come only from
/// European matches, incl. qualifiers). Goals only – UEFA data has no corners/cards/odds.
class UefaModel implements CompetitionModel {
  @override
  late RatingModel goals;
  @override
  RatingModel? get corners => null;
  @override
  RatingModel? get cards => null;
  @override
  double rho = -0.05;
  @override
  Map<String, (double, int)> get refFactor => const {};
  final Map<String, int> _n = {}, _nTotal = {};
  @override
  Set<String> currentTeams = {};

  @override
  int matchesThisSeason(String team) => _n[team] ?? 0;

  /// UEFA matches in the whole training window (2 seasons) – used for data quality.
  int matchesInWindow(String team) => _nTotal[team] ?? 0;

  UefaModel fit(List<MatchRecord> matches, DateTime today, String currentSeasonYear, EngineConfig cfg) {
    final played = matches.where((m) => m.played && m.kickoffUtc.isBefore(today)).toList();
    if (played.length < 50) throw StateError('only ${played.length} UEFA matches');
    final rows = <RatingRow>[], assocRows = <RatingRow>[];
    double cap(int g) => math.min(g.toDouble(), cfg.uefaGoalCap);
    for (final m in played) {
      final w = _weight(m.kickoffUtc, today, cfg.uefaHalfLifeDays);
      rows.add(RatingRow(m.homeId, m.awayId, cap(m.homeGoals!), cap(m.awayGoals!), w, neutral: m.neutral));
      if (m.homeCountry != m.awayCountry) {
        assocRows.add(RatingRow(m.homeCountry, m.awayCountry, cap(m.homeGoals!), cap(m.awayGoals!), w, neutral: m.neutral));
      }
      if (m.season == currentSeasonYear) {
        _n[m.homeId] = (_n[m.homeId] ?? 0) + 1;
        _n[m.awayId] = (_n[m.awayId] ?? 0) + 1;
      }
      _nTotal[m.homeId] = (_nTotal[m.homeId] ?? 0) + 1;
      _nTotal[m.awayId] = (_nTotal[m.awayId] ?? 0) + 1;
    }
    // membership = every club with a fixture or result in this season's competition data
    currentTeams = {for (final m in matches.where((m) => m.season == currentSeasonYear)) ...[m.homeId, m.awayId]};
    var prior = <String, (double, double)>{};
    if (cfg.uefaAssocPrior && assocRows.length > 50) {
      // stage 1: association (country) strength from cross-country matches;
      // stage 2: club ratings shrink toward their association instead of toward zero.
      final assoc = RatingModel(ridge: cfg.uefaAssocRidge).fit(assocRows);
      final country = <String, String>{};
      for (final m in matches) {
        country[m.homeId] = m.homeCountry;
        country[m.awayId] = m.awayCountry;
      }
      final aIdx = assoc.index;
      final nA = assoc.nTeams;
      country.forEach((team, c) {
        final i = aIdx[c];
        if (i != null) prior[team] = (assoc.theta[2 + i], assoc.theta[2 + nA + i]);
      });
    }
    goals = RatingModel(ridge: cfg.uefaRidge, prior: prior, unknownPrior: (-0.3, -0.3)).fit(rows);
    rho = fitRho([
      for (final m in played)
        (() {
          final (lh, la) = goals.expect(m.homeId, m.awayId, neutral: m.neutral);
          return (m.homeGoals!, m.awayGoals!, lh, la, _weight(m.kickoffUtc, today, cfg.uefaHalfLifeDays));
        })()
    ]);
    return this;
  }
}

// ------------------------------------------------------------------- labels
const _labels = {
  '1': 'Home win',
  'X': 'Draw',
  '2': 'Away win',
  '1X': 'Home or draw (1X)',
  'X2': 'Draw or away (X2)',
  '12': 'Either team wins (12)',
  'BTTS Yes': 'Both teams score – Yes',
  'BTTS No': 'Both teams score – No',
};

String marketLabel(String key, String home, String away) {
  if (_labels.containsKey(key)) {
    return key == '1' ? '$home to win' : key == '2' ? '$away to win' : _labels[key]!;
  }
  if (key.startsWith('AH ')) {
    final p = key.split(' ');
    return '${p[1] == 'home' ? home : away} ${p[2]} (Asian handicap)';
  }
  if (key.startsWith('H ') || key.startsWith('A ')) {
    final team = key[0] == 'H' ? home : away;
    var rest = key.substring(2);
    rest = rest
        .replaceAll('=0', 'fail to score')
        .replaceAll('1-2', 'score exactly 1 or 2')
        .replaceAll('=1', 'exactly 1 goal')
        .replaceAll('=2', 'exactly 2 goals')
        .replaceFirst(RegExp(r'^O'), 'over ')
        .replaceFirst(RegExp(r'^U'), 'under ');
    return '$team $rest';
  }
  if (key.startsWith('Corners ') || key.startsWith('Cards ')) {
    final p = key.split(' ');
    final what = p[0] == 'Cards' ? 'yellow cards' : 'corners';
    return '${p[1][0] == 'O' ? 'Over' : 'Under'} ${p[1].substring(1)} $what';
  }
  if (key.startsWith('O')) return 'Over ${key.substring(1)} goals';
  if (key.startsWith('U')) return 'Under ${key.substring(1)} goals';
  return key;
}

String confidenceLabel(double p) => p >= .85
    ? 'Very strong'
    : p >= .75
        ? 'Strong'
        : p >= .65
            ? 'Moderate'
            : p >= .55
                ? 'Weak'
                : 'Avoid';

// ------------------------------------------------------------------- prediction
const _families = {
  'Total goals': ['O1.5', 'O2.5', 'O3.5', 'U1.5', 'U2.5', 'U3.5'],
  'Home team goals': ['H O0.5', 'H O1.5', 'H O2.5', 'H =0', 'H 1-2'],
  'Away team goals': ['A O0.5', 'A O1.5', 'A O2.5', 'A =0', 'A 1-2'],
  'BTTS': ['BTTS Yes', 'BTTS No'],
  'Result / double chance': ['1', 'X', '2', '1X', 'X2', '12'],
};

/// Expected corners / yellow cards for a match whose competition feed has no such data
/// (UEFA). Built from both clubs' domestic form; see [estimateCountsFromDomestic].
class CountEstimate {
  final double cornersHome, cornersAway, cardsHome, cardsAway;
  final String note;
  const CountEstimate(this.cornersHome, this.cornersAway, this.cardsHome, this.cardsAway, this.note);
}

/// Per-club domestic averages (per game, shrunk to the league mean) used for UEFA estimates.
class DomesticCountForm {
  final double cornersFor, cornersAgainst, cards; // per game
  final double leagueCorners, leagueCards; // league mean per team per game
  final int games;
  const DomesticCountForm(this.cornersFor, this.cornersAgainst, this.cards, this.leagueCorners, this.leagueCards, this.games);
}

/// Club form from one league's results (most recent [lastN] games per club).
Map<String, DomesticCountForm> domesticCountForm(List<MatchRecord> results, {int lastN = 20, double k = 5}) {
  final rows = results.where((m) => m.played && m.homeCorners != null && m.awayCorners != null && m.homeYellow != null && m.awayYellow != null).toList()
    ..sort((a, b) => b.kickoffUtc.compareTo(a.kickoffUtc));
  if (rows.length < 30) return {};
  var lc = 0.0, ly = 0.0;
  for (final m in rows) {
    lc += m.homeCorners! + m.awayCorners!;
    ly += m.homeYellow! + m.awayYellow!;
  }
  lc /= 2 * rows.length;
  ly /= 2 * rows.length;
  final acc = <String, List<double>>{}; // cf, ca, y, n
  for (final m in rows) {
    for (final home in [true, false]) {
      final t = home ? m.homeId : m.awayId;
      final a = acc.putIfAbsent(t, () => [0, 0, 0, 0]);
      if (a[3] >= lastN) continue;
      a[0] += home ? m.homeCorners! : m.awayCorners!;
      a[1] += home ? m.awayCorners! : m.homeCorners!;
      a[2] += home ? m.homeYellow! : m.awayYellow!;
      a[3] += 1;
    }
  }
  return acc.map((t, a) => MapEntry(
      t,
      DomesticCountForm((a[0] + k * lc) / (a[3] + k), (a[1] + k * lc) / (a[3] + k), (a[2] + k * ly) / (a[3] + k), lc, ly,
          a[3].toInt())));
}

/// UEFA club-competition averages per team per game (home, away) – typical of recent
/// Champions/Europa League seasons: ~10 corners and ~4 yellow cards per match.
const uefaBaseCorners = (5.4, 4.5), uefaBaseCards = (1.8, 2.1);

/// Combines each club's domestic tendencies (relative to its own league) with UEFA
/// baselines. Ratios are damped because domestic opposition differs from European.
CountEstimate estimateCountsFromDomestic(String home, String away, DomesticCountForm? h, DomesticCountForm? a) {
  double damp(double r) => (1 + 0.6 * (r - 1)).clamp(0.6, 1.6);
  final hAtt = h == null ? 1.0 : damp(h.cornersFor / h.leagueCorners), hDef = h == null ? 1.0 : damp(h.cornersAgainst / h.leagueCorners);
  final aAtt = a == null ? 1.0 : damp(a.cornersFor / a.leagueCorners), aDef = a == null ? 1.0 : damp(a.cornersAgainst / a.leagueCorners);
  final hCard = h == null ? 1.0 : damp(h.cards / h.leagueCards), aCard = a == null ? 1.0 : damp(a.cards / a.leagueCards);
  final missing = [if (h == null) home, if (a == null) away];
  final note = missing.isEmpty
      ? 'corners & cards estimated from both clubs\' domestic league form (UEFA feed has no such data) – rough guide only'
      : 'corners & cards estimated from domestic form; no domestic data for ${missing.join(' and ')} (league not covered) – UEFA average used, rough guide only';
  return CountEstimate(uefaBaseCorners.$1 * hAtt * aDef, uefaBaseCorners.$2 * aAtt * hDef, uefaBaseCards.$1 * hCard, uefaBaseCards.$2 * aCard, note);
}

Prediction predictMatch(CompetitionModel cm, MatchRecord fx, EngineConfig cfg, {required bool isUefa, CountEstimate? countEstimate}) {
  final notes = <String>[], flags = <String>[];
  final h = fx.homeId, a = fx.awayId;
  // ---- membership validation (strict) -----------------------------------------------
  final validated = cm.currentTeams.isEmpty || (cm.currentTeams.contains(h) && cm.currentTeams.contains(a));
  if (!validated) flags.add('club not found in this season\'s ${fx.competitionName} data – membership unverified');
  final unknown = [for (final t in [fx.home, fx.away]) if (!cm.goals.known(t == fx.home ? h : a)) t];
  if (unknown.isNotEmpty) notes.add('no rated history for ${unknown.join(', ')} – prior rating used');

  final nh = cm.matchesThisSeason(h), na = cm.matchesThisSeason(a);
  final minN = math.min(nh, na);
  final String dq;
  if (cm is UefaModel) {
    // model-only, so never 'high'; needs enough European games over two seasons
    final nw = math.min(cm.matchesInWindow(h), cm.matchesInWindow(a));
    dq = nw >= 10 ? 'medium' : 'low';
  } else {
    dq = minN >= 12 ? 'high' : minN >= cfg.minTeamMatches ? 'medium' : 'low';
  }
  final cv = {'high': 0.08, 'medium': 0.12, 'low': 0.18}[dq]!;

  var (lh, la) = cm.goals.expect(h, a, neutral: fx.neutral);
  final modelOnly = goalMarkets(scoreMatrix(lh, la, cm.rho));
  final mk = devig(fx.odds);
  if (cfg.modelWeight < 1 && mk.containsKey('1')) {
    final w = cfg.modelWeight;
    final tDiff = w * (modelOnly['1']! - modelOnly['2']!) + (1 - w) * (mk['1']! - mk['2']!);
    final tO25 = mk.containsKey('O2.5') ? w * modelOnly['O2.5']! + (1 - w) * mk['O2.5']! : null;
    (lh, la) = fitToTargets(lh, la, cm.rho, tDiff, tO25);
    notes.add('blended ${(w * 100).round()}% model / ${((1 - w) * 100).round()}% bookmaker odds');
  } else if (isUefa) {
    notes.add('no bookmaker odds in the UEFA feed – model-only estimate (less accurate)');
  }
  final m = mixedMatrix(lh, la, cm.rho, cv);
  final p = goalMarkets(m);
  final ah = asianMarkets(m);

  Map<String, double>? corners, cards;
  var refKnown = false;
  if (cm.corners != null) {
    final (ch, ca) = cm.corners!.expect(h, a);
    corners = countMarkets('Corners', ch, ca, cfg.cornerVar, [7.5, 8.5, 9.5, 10.5, 11.5, 12.5], [3.5, 4.5, 5.5, 6.5], shrink: cfg.cornerShrink);
  }
  if (cm.cards != null) {
    final (yh, ya) = cm.cards!.expect(h, a);
    final rf = cm.refFactor[fx.referee];
    final f = rf?.$1 ?? 1.0;
    if (fx.referee.isNotEmpty && rf != null) notes.add('referee ${fx.referee}: ${rf.$2} league games, card factor ×${f.toStringAsFixed(2)}');
    refKnown = rf != null && rf.$2 >= 5;
    cards = countMarkets('Cards', yh * f, ya * f, cfg.cardVar, [2.5, 3.5, 4.5, 5.5, 6.5], [0.5, 1.5, 2.5], shrink: cfg.cardShrink);
  }
  // estimated (not fitted) corners/cards: shown for information, never used as a pick
  var countsEstimated = false;
  if (corners == null && cards == null && countEstimate != null) {
    final e = countEstimate;
    corners = countMarkets('Corners', e.cornersHome, e.cornersAway, cfg.cornerVar, [7.5, 8.5, 9.5, 10.5, 11.5, 12.5], [3.5, 4.5, 5.5, 6.5],
        shrink: cfg.cornerShrink * 0.75);
    cards = countMarkets('Cards', e.cardsHome, e.cardsAway, cfg.cardVar, [2.5, 3.5, 4.5, 5.5, 6.5], [0.5, 1.5, 2.5], shrink: cfg.cardShrink * 0.75);
    countsEstimated = true;
    notes.add(e.note);
  }

  final gapRes = mk.containsKey('1') ? math.max((modelOnly['1']! - mk['1']!).abs(), (modelOnly['2']! - mk['2']!).abs()) : null;
  final gapGoals = mk.containsKey('O2.5') ? (modelOnly['O2.5']! - mk['O2.5']!).abs() : null;
  if (gapRes != null && gapRes > 0.15) flags.add('model and bookmakers disagree on the result by ${(gapRes * 100).round()}%');
  if (gapGoals != null && gapGoals > 0.12) flags.add('model and bookmakers disagree on Over 2.5 by ${(gapGoals * 100).round()}%');
  if (dq == 'low') flags.add('few matches this season – thin data');
  if (fx.stage.contains('leg 2')) notes.add('second leg – the aggregate score may change both teams\' approach');

  // ---- picks -------------------------------------------------------------------------
  final raw = <(String, String, double)>[];
  _families.forEach((fam, keys) {
    final c = [for (final k in keys) if (p[k]! <= cfg.trivial) (k, p[k]!)];
    if (c.isNotEmpty) {
      c.sort((x, y) => y.$2.compareTo(x.$2));
      raw.add((fam, c.first.$1, c.first.$2));
    }
  });
  final hc = <(String, double)>[];
  for (final l in [-1.5, 1.5]) {
    final r = ah[lineKey(l)]!;
    hc.add(('AH home ${l > 0 ? '+' : ''}${l.toStringAsFixed(1)}', r.win));
    hc.add(('AH away ${-l > 0 ? '+' : ''}${(-l).toStringAsFixed(1)}', r.loss));
  }
  hc.removeWhere((e) => e.$2 > cfg.trivial);
  if (hc.isNotEmpty) {
    hc.sort((x, y) => y.$2.compareTo(x.$2));
    raw.add(('Handicap', hc.first.$1, hc.first.$2));
  }
  void countFamily(String fam, Map<String, double>? block, String prefix, List<double> main, {double? cap}) {
    if (block == null) return;
    final c = <(String, double)>[];
    block.forEach((k, v) {
      if (!k.startsWith('$prefix ')) return;
      final line = double.tryParse(k.split(' ').last.substring(1));
      if (line != null && main.contains(line) && v <= cfg.trivial) c.add((k, v));
    });
    if (c.isEmpty) return;
    c.sort((x, y) => y.$2.compareTo(x.$2));
    raw.add((fam, c.first.$1, cap == null ? c.first.$2 : math.min(c.first.$2, cap)));
  }

  if (!countsEstimated) {
    countFamily('Corners', corners, 'Corners', [7.5, 8.5, 9.5, 10.5]);
    countFamily('Cards', cards, 'Cards', [2.5, 3.5, 4.5, 5.5], cap: refKnown ? null : 0.74);
  }

  final picks = <Pick>[];
  for (final (fam, k, pr) in raw) {
    var pen = 0.0;
    if ((fam == 'Result / double chance' || fam == 'Handicap') && gapRes != null && gapRes > cfg.disagreeResult) pen += 0.05;
    if ((fam == 'Total goals' || fam == 'BTTS') && gapGoals != null && gapGoals > cfg.disagreeGoals) pen += 0.04;
    if (dq == 'low') pen += 0.04;
    if (isUefa && !mk.containsKey('1')) pen += 0.03; // model-only: be a little more cautious
    picks.add(Pick(fam, k, pr, pr - pen));
  }
  picks.sort((x, y) => y.adj.compareTo(x.adj));

  String verdict;
  if (picks.isEmpty || dq == 'low' || !validated) {
    verdict = 'NO BET';
  } else if (flags.isNotEmpty) {
    verdict = picks.first.adj >= cfg.selectMin ? 'LEAN' : 'NO BET';
  } else {
    final q = picks.first.adj;
    verdict = q >= cfg.selectMin ? 'SELECT' : q >= cfg.leanMin ? 'LEAN' : 'NO BET';
  }

  return Prediction(
    competitionId: fx.competitionId,
    competitionName: fx.competitionName,
    sourceMatchId: fx.sourceMatchId,
    kickoffUtc: fx.kickoffUtc,
    home: fx.home,
    away: fx.away,
    homeId: h,
    awayId: a,
    stage: fx.stage,
    referee: fx.referee,
    lh: lh,
    la: la,
    dataQuality: dq,
    nHome: nh,
    nAway: na,
    p: p,
    asian: ah,
    corners: corners,
    cards: cards,
    cardsRefereeKnown: refKnown,
    market: mk,
    modelOnly: {for (final k in ['1', 'X', '2', 'O2.5', 'BTTS Yes']) k: modelOnly[k]!},
    odds: fx.odds,
    picks: picks,
    verdict: verdict,
    flags: flags,
    notes: notes,
    topScores: topScores(m),
    validated: validated,
  );
}

/// Settle a pick key against a final score (1 win, 0 loss, null push/unsettleable).
int? settle(String key, int hg, int ag, {double? hc, double? ac, double? hy, double? ay}) {
  final tot = hg + ag, d = hg - ag;
  final simple = {
    '1': d > 0, 'X': d == 0, '2': d < 0, '1X': d >= 0, 'X2': d <= 0, '12': d != 0,
    'BTTS Yes': hg > 0 && ag > 0, 'BTTS No': !(hg > 0 && ag > 0),
  };
  if (simple.containsKey(key)) return simple[key]! ? 1 : 0;
  final ou = RegExp(r'^([OU])(\d+(\.\d+)?)$').firstMatch(key);
  if (ou != null) {
    final l = double.parse(ou.group(2)!);
    return (ou.group(1) == 'O' ? tot > l : tot < l) ? 1 : 0;
  }
  if (key.startsWith('H ') || key.startsWith('A ')) {
    final g = key[0] == 'H' ? hg : ag;
    final rest = key.substring(2);
    if (rest == '=0') return g == 0 ? 1 : 0;
    if (rest == '1-2') return (g == 1 || g == 2) ? 1 : 0;
    if (rest.startsWith('O')) return g > double.parse(rest.substring(1)) ? 1 : 0;
  }
  if (key.startsWith('AH ')) {
    final parts = key.split(' ');
    final margin = (parts[1] == 'home' ? d : -d) + double.parse(parts[2]);
    return margin == 0 ? null : (margin > 0 ? 1 : 0);
  }
  for (final (prefix, x, y) in [('Corners ', hc, ac), ('Cards ', hy, ay)]) {
    if (key.startsWith(prefix)) {
      if (x == null || y == null) return null;
      final tok = key.split(' ').last;
      final l = double.parse(tok.substring(1));
      return (tok[0] == 'O' ? x + y > l : x + y < l) ? 1 : 0;
    }
  }
  return null;
}
