// ignore_for_file: avoid_print
// Walk-forward backtest of the UEFA model over the 2025/26 European season.
//   dart run bin/backtest_uefa.dart [ridge] [goalCap] [assocPrior 0/1] [assocRidge] [halfLife]
import 'dart:io';
import 'dart:math' as math;

import 'package:football_predictor_app/core/competitions.dart';
import 'package:football_predictor_app/core/data_sources.dart';
import 'package:football_predictor_app/core/models.dart';
import 'package:football_predictor_app/core/predictor.dart';

Future<void> main(List<String> a) async {
  final cfg = EngineConfig(
    uefaRidge: a.isNotEmpty ? double.parse(a[0]) : 2.0,
    uefaGoalCap: a.length > 1 ? double.parse(a[1]) : 99,
    uefaAssocPrior: a.length > 2 && a[2] == '1',
    uefaAssocRidge: a.length > 3 ? double.parse(a[3]) : 3.0,
    uefaHalfLifeDays: a.length > 4 ? double.parse(a[4]) : 365,
  );
  final dl = Downloader(Directory('${Directory.systemTemp.path}/fp_app_cache'));
  final src = UefaSource(dl);
  final all = <MatchRecord>[];
  for (final c in uefaCompetitions) {
    for (final y in [2024, 2025, 2026, 2027]) {
      all.addAll(await src.season(c, y, current: false));
    }
  }
  var day = a.length > 5 ? DateTime.parse('${a[5]}T00:00:00Z') : DateTime.utc(2025, 7, 1);
  final end = a.length > 6 ? DateTime.parse('${a[6]}T00:00:00Z') : DateTime.utc(2026, 6, 1);
  double bModel = 0, bBase = 0, llModel = 0, bO25 = 0;
  var n = 0, nPick = 0, wPick = 0;
  double sumPick = 0;
  final bins = <int, List<double>>{};
  final verdicts = <String, List<double>>{};
  while (day.isBefore(end)) {
    final wEnd = day.add(const Duration(days: 7));
    final targets = all.where((m) => m.played && !m.kickoffUtc.isBefore(day) && m.kickoffUtc.isBefore(wEnd)).toList();
    if (targets.isNotEmpty) {
      final sy = uefaSeasonYear(day);
      final train = all.where((m) => int.parse(m.season) >= sy - 1 && int.parse(m.season) <= sy).toList();
      final hist = train.where((m) => m.played && m.kickoffUtc.isBefore(day)).toList();
      // naive baseline = historical H/D/A frequencies in the training data
      final hw = hist.where((m) => m.homeGoals! > m.awayGoals!).length / hist.length;
      final dr = hist.where((m) => m.homeGoals! == m.awayGoals!).length / hist.length;
      final base = [hw, dr, 1 - hw - dr];
      final um = UefaModel().fit(train, day, '$sy', cfg);
      for (final m in targets) {
        final p = predictMatch(um, m, cfg, isUefa: true);
        final o = m.homeGoals! > m.awayGoals! ? 0 : (m.homeGoals == m.awayGoals ? 1 : 2);
        final pm = [p.p['1']!, p.p['X']!, p.p['2']!];
        for (var i = 0; i < 3; i++) {
          bModel += math.pow(pm[i] - (i == o ? 1 : 0), 2);
          bBase += math.pow(base[i] - (i == o ? 1 : 0), 2);
        }
        llModel -= math.log(math.max(pm[o], 1e-9));
        final over = m.homeGoals! + m.awayGoals! > 2.5 ? 1 : 0;
        bO25 += math.pow(p.p['O2.5']! - over, 2);
        n++;
        final b = p.best;
        if (b != null) {
          final won = settle(b.key, m.homeGoals!, m.awayGoals!);
          if (won != null) {
            nPick++;
            wPick += won;
            sumPick += b.adj;
            final bin = (b.adj * 10).floor();
            final bb = bins.putIfAbsent(bin, () => [0, 0, 0]);
            bb[0]++;
            bb[1] += b.adj;
            bb[2] += won;
            final v = verdicts.putIfAbsent(p.verdict, () => [0, 0, 0]);
            v[0]++;
            v[1] += b.adj;
            v[2] += won;
          }
        }
      }
    }
    day = wEnd;
  }
  print('cfg ridge=${cfg.uefaRidge} cap=${cfg.uefaGoalCap} assoc=${cfg.uefaAssocPrior}/${cfg.uefaAssocRidge} hl=${cfg.uefaHalfLifeDays}');
  print('matches $n  1X2 Brier model ${(bModel / n).toStringAsFixed(4)}  baseline ${(bBase / n).toStringAsFixed(4)}  '
      'logloss ${(llModel / n).toStringAsFixed(4)}  O2.5 Brier ${(bO25 / n).toStringAsFixed(4)}');
  print('best picks $nPick predicted ${(sumPick / nPick * 100).toStringAsFixed(1)}% actual ${(wPick / nPick * 100).toStringAsFixed(1)}%');
  for (final k in verdicts.keys) {
    final v = verdicts[k]!;
    print('  $k n=${v[0].toInt()} predicted ${(v[1] / v[0] * 100).toStringAsFixed(1)}% actual ${(v[2] / v[0] * 100).toStringAsFixed(1)}%');
  }
  for (final k in (bins.keys.toList()..sort())) {
    final b = bins[k]!;
    print('  bin ${k * 10}%: n=${b[0].toInt()} predicted ${(b[1] / b[0] * 100).toStringAsFixed(1)}% actual ${(b[2] / b[0] * 100).toStringAsFixed(1)}%');
  }
}
