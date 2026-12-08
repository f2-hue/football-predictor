import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:football_predictor_app/core/models.dart';
import 'package:football_predictor_app/main.dart';
import 'package:football_predictor_app/ui/app_state.dart';
import 'package:football_predictor_app/ui/match_detail_page.dart';

List<Prediction> _load() => (jsonDecode(File('test/fixtures/sample_predictions.json').readAsStringSync()) as List)
    .map((e) => Prediction.fromJson(Map<String, dynamic>.from(e)))
    .toList();

Future<void> _size(WidgetTester t, Size s) async {
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

void main() {
  final preds = _load();

  for (final size in const [Size(360, 780), Size(820, 1180), Size(1440, 900)]) {
    testWidgets('home + all tabs render without overflow at $size', (t) async {
      await _size(t, size);
      final st = AppState()
        ..predictions = preds
        ..selectedDay = DateTime(2026, 12, 10)
        ..trackRecord = {'settled': 0, 'pending': preds.length};
      await t.pumpWidget(AppScope(state: st, child: const FootballPredictorApp()));
      await t.pumpAndSettle();
      expect(find.textContaining('UEFA'), findsWidgets);
      // visit every navigation destination
      for (final label in ['Record', 'Settings', 'About', 'Matches']) {
        await t.tap(find.text(label).last);
        await t.pumpAndSettle();
      }
      // open first match (wide: side panel, narrow: new page)
      await t.tap(find.textContaining(' v ').first);
      await t.pumpAndSettle();
      expect(find.text('Top statistically supported markets'), findsOneWidget);
    });
  }

  for (final size in const [Size(320, 640), Size(1200, 900)]) {
    testWidgets('every match detail renders at $size', (t) async {
      await _size(t, size);
      for (final p in preds) {
        await t.pumpWidget(MaterialApp(home: MatchDetailPage(prediction: p)));
        await t.pump();
        // scroll to the bottom to build every section
        await t.drag(find.byType(ListView).first, const Offset(0, -6000));
        await t.pump();
      }
    });
  }
}
