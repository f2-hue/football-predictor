/// Plain data classes shared by the engine and the UI.
library;

class MatchRecord {
  final String competitionId; // e.g. FD-E0 / UEFA-1
  final String competitionName;
  final String sourceMatchId; // UEFA match id, or synthetic for domestic
  final DateTime kickoffUtc;
  final String season; // '2627' style for domestic, '2027' seasonYear for UEFA
  final String home;
  final String away;
  final String homeId; // UEFA team id or team name for domestic
  final String awayId;
  final String homeCountry;
  final String awayCountry;
  final int? homeGoals; // 90-minute score
  final int? awayGoals;
  final double? homeXg, awayXg, homeCorners, awayCorners, homeYellow, awayYellow;
  final String referee;
  final Map<String, double> odds; // keys: 1 X 2 O2.5 U2.5 ah_line ah_home ah_away
  final String stage; // e.g. 'League Phase · MD6', 'Round of 16 · 2nd leg'
  final bool neutral;
  final String status; // UPCOMING / FINISHED / LIVE / POSTPONED

  MatchRecord({
    required this.competitionId,
    required this.competitionName,
    required this.sourceMatchId,
    required this.kickoffUtc,
    required this.season,
    required this.home,
    required this.away,
    String? homeId,
    String? awayId,
    this.homeCountry = '',
    this.awayCountry = '',
    this.homeGoals,
    this.awayGoals,
    this.homeXg,
    this.awayXg,
    this.homeCorners,
    this.awayCorners,
    this.homeYellow,
    this.awayYellow,
    this.referee = '',
    this.odds = const {},
    this.stage = '',
    this.neutral = false,
    this.status = 'UPCOMING',
  })  : homeId = homeId ?? home,
        awayId = awayId ?? away;

  bool get played => homeGoals != null && awayGoals != null;

  Map<String, dynamic> toJson() => {
        'c': competitionId, 'cn': competitionName, 'id': sourceMatchId, 'k': kickoffUtc.toIso8601String(), 's': season,
        'h': home, 'a': away, 'hi': homeId, 'ai': awayId, 'hc': homeCountry, 'ac': awayCountry,
        'hg': homeGoals, 'ag': awayGoals, 'st': stage, 'n': neutral, 'x': status, 'r': referee,
      };

  factory MatchRecord.fromJson(Map<String, dynamic> j) => MatchRecord(
        competitionId: j['c'], competitionName: j['cn'], sourceMatchId: j['id'], kickoffUtc: DateTime.parse(j['k']),
        season: j['s'], home: j['h'], away: j['a'], homeId: j['hi'], awayId: j['ai'],
        homeCountry: j['hc'] ?? '', awayCountry: j['ac'] ?? '', homeGoals: j['hg'], awayGoals: j['ag'],
        stage: j['st'] ?? '', neutral: j['n'] ?? false, status: j['x'] ?? '', referee: j['r'] ?? '',
      );

  /// Calendar date (UTC) used for matching results to predictions.
  String get dateKey => kickoffUtc.toIso8601String().substring(0, 10);

  String get key => '$competitionId|$dateKey|$homeId|$awayId';
}

class Pick {
  final String family;
  final String key;
  final double prob;
  final double adj;
  Pick(this.family, this.key, this.prob, this.adj);

  Map<String, dynamic> toJson() => {'family': family, 'key': key, 'prob': prob, 'adj': adj};
  factory Pick.fromJson(Map<String, dynamic> j) =>
      Pick(j['family'], j['key'], (j['prob'] as num).toDouble(), (j['adj'] as num).toDouble());
}

class AsianResult {
  final double win, halfWin, push, halfLoss, loss;
  AsianResult(this.win, this.halfWin, this.push, this.halfLoss, this.loss);
  AsianResult get mirrored => AsianResult(loss, halfLoss, push, halfWin, win);
  Map<String, dynamic> toJson() => {'w': win, 'hw': halfWin, 'p': push, 'hl': halfLoss, 'l': loss};
  factory AsianResult.fromJson(Map<String, dynamic> j) => AsianResult(
      (j['w'] as num).toDouble(), (j['hw'] as num).toDouble(), (j['p'] as num).toDouble(),
      (j['hl'] as num).toDouble(), (j['l'] as num).toDouble());
}

class Prediction {
  final String competitionId;
  final String competitionName;
  final String sourceMatchId;
  final DateTime kickoffUtc;
  final String home, away, homeId, awayId;
  final String stage, referee;
  final double lh, la;
  final String dataQuality;
  final int nHome, nAway;
  final Map<String, double> p; // goal / result markets
  final Map<String, AsianResult> asian; // home-side lines, key = line as string
  final Map<String, double>? corners; // includes exp_home/exp_away/exp_total
  final Map<String, double>? cards;
  final bool cardsRefereeKnown;
  final Map<String, double> market; // de-vigged market probabilities
  final Map<String, double> modelOnly;
  final Map<String, double> odds;
  final List<Pick> picks;
  final String verdict;
  final List<String> flags;
  final List<String> notes;
  final List<MapEntry<String, double>> topScores;
  final bool validated; // competition membership validated
  // past matches: final 90-minute score, whether the main pick won, and whether the
  // prediction was saved before kick-off (false = rebuilt afterwards from pre-match data)
  int? finalHome, finalAway, pickWon;
  bool savedBeforeKickoff;

  Prediction({
    required this.competitionId,
    required this.competitionName,
    required this.sourceMatchId,
    required this.kickoffUtc,
    required this.home,
    required this.away,
    required this.homeId,
    required this.awayId,
    required this.stage,
    required this.referee,
    required this.lh,
    required this.la,
    required this.dataQuality,
    required this.nHome,
    required this.nAway,
    required this.p,
    required this.asian,
    required this.corners,
    required this.cards,
    required this.cardsRefereeKnown,
    required this.market,
    required this.modelOnly,
    required this.odds,
    required this.picks,
    required this.verdict,
    required this.flags,
    required this.notes,
    required this.topScores,
    required this.validated,
    this.finalHome,
    this.finalAway,
    this.pickWon,
    this.savedBeforeKickoff = true,
  });

  bool get finished => finalHome != null && finalAway != null;

  String get dateKey => kickoffUtc.toIso8601String().substring(0, 10);
  String get key => '$competitionId|$dateKey|$homeId|$awayId';
  Pick? get best => picks.isEmpty ? null : picks.first;

  Map<String, dynamic> toJson() => {
        'competitionId': competitionId,
        'competitionName': competitionName,
        'sourceMatchId': sourceMatchId,
        'kickoffUtc': kickoffUtc.toIso8601String(),
        'home': home,
        'away': away,
        'homeId': homeId,
        'awayId': awayId,
        'stage': stage,
        'referee': referee,
        'lh': lh,
        'la': la,
        'dataQuality': dataQuality,
        'nHome': nHome,
        'nAway': nAway,
        'p': p,
        'asian': asian.map((k, v) => MapEntry(k, v.toJson())),
        'corners': corners,
        'cards': cards,
        'cardsRefereeKnown': cardsRefereeKnown,
        'market': market,
        'modelOnly': modelOnly,
        'odds': odds,
        'picks': picks.map((e) => e.toJson()).toList(),
        'verdict': verdict,
        'flags': flags,
        'notes': notes,
        'topScores': topScores.map((e) => [e.key, e.value]).toList(),
        'validated': validated,
        if (finished) 'fh': finalHome,
        if (finished) 'fa': finalAway,
        if (pickWon != null) 'pw': pickWon,
        if (!savedBeforeKickoff) 'sb': false,
      };

  static Map<String, double> _dmap(dynamic m) =>
      m == null ? {} : (m as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble()));

  factory Prediction.fromJson(Map<String, dynamic> j) => Prediction(
        competitionId: j['competitionId'],
        competitionName: j['competitionName'],
        sourceMatchId: j['sourceMatchId'] ?? '',
        kickoffUtc: DateTime.parse(j['kickoffUtc']),
        home: j['home'],
        away: j['away'],
        homeId: j['homeId'],
        awayId: j['awayId'],
        stage: j['stage'] ?? '',
        referee: j['referee'] ?? '',
        lh: (j['lh'] as num).toDouble(),
        la: (j['la'] as num).toDouble(),
        dataQuality: j['dataQuality'],
        nHome: j['nHome'],
        nAway: j['nAway'],
        p: _dmap(j['p']),
        asian: (j['asian'] as Map).map((k, v) => MapEntry(k as String, AsianResult.fromJson(Map<String, dynamic>.from(v)))),
        corners: j['corners'] == null ? null : _dmap(j['corners']),
        cards: j['cards'] == null ? null : _dmap(j['cards']),
        cardsRefereeKnown: j['cardsRefereeKnown'] ?? false,
        market: _dmap(j['market']),
        modelOnly: _dmap(j['modelOnly']),
        odds: _dmap(j['odds']),
        picks: (j['picks'] as List).map((e) => Pick.fromJson(Map<String, dynamic>.from(e))).toList(),
        verdict: j['verdict'],
        flags: List<String>.from(j['flags']),
        notes: List<String>.from(j['notes']),
        topScores: (j['topScores'] as List).map((e) => MapEntry(e[0] as String, (e[1] as num).toDouble())).toList(),
        validated: j['validated'] ?? true,
        finalHome: j['fh'],
        finalAway: j['fa'],
        pickWon: j['pw'],
        savedBeforeKickoff: j['sb'] ?? true,
      );
}
