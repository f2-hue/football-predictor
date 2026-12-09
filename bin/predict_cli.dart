// ignore_for_file: avoid_print
// Command-line runner for the core engine (no Flutter needed):
//   dart run bin/predict_cli.dart 2026-12-08 [days]
import 'dart:convert';
import 'dart:io';

import 'package:football_predictor_app/core/competitions.dart';
import 'package:football_predictor_app/core/engine.dart';
import 'package:football_predictor_app/core/predictor.dart';

Future<void> main(List<String> args) async {
  final day = args.isNotEmpty ? DateTime.parse(args[0]) : DateTime.now();
  final days = args.length > 1 ? int.parse(args[1]) : 1;
  final from = DateTime.utc(day.year, day.month, day.day);
  final to = from.add(Duration(days: days));
  final sw = Stopwatch()..start();
  final res = await runEngine(EngineRequest('${Directory.systemTemp.path}/fp_app_cache', from, to,
      allCompetitions.map((c) => c.id).toList()));
  for (final l in res.log) {
    print('log: $l');
  }
  for (final p in res.predictions) {
    final b = p.best;
    print('${p.kickoffUtc.toIso8601String().substring(0, 16)} ${p.competitionId.padRight(9)} '
        '${p.home.padLeft(22)} v ${p.away.padRight(22)} xG ${p.lh.toStringAsFixed(2)}-${p.la.toStringAsFixed(2)} '
        '1X2 ${(p.p['1']! * 100).round()}/${(p.p['X']! * 100).round()}/${(p.p['2']! * 100).round()} '
        'O2.5 ${(p.p['O2.5']! * 100).round()} ${p.verdict.padRight(6)} '
        '${b == null ? '-' : '${marketLabel(b.key, p.home, p.away)} ${(b.adj * 100).round()}%'} dq=${p.dataQuality}'
        '${p.flags.isEmpty ? '' : ' FLAGS: ${p.flags.join('; ')}'}'
        '${p.finished ? ' RESULT ${p.finalHome}-${p.finalAway} pick ${p.pickWon == 1 ? 'WON' : p.pickWon == 0 ? 'LOST' : 'void'}${p.savedBeforeKickoff ? '' : ' (rebuilt)'}' : ''}');
  }
  final dump = Platform.environment['FP_DUMP'];
  if (dump != null) File(dump).writeAsStringSync(jsonEncode(res.predictions.map((p) => p.toJson()).toList()));
  print('${res.predictions.length} predictions in ${sw.elapsedMilliseconds} ms; track record: ${res.trackRecord['settled']} settled');
}
