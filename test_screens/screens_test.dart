// Renders real screenshots (run: flutter test test_screens --update-goldens). Not part of CI.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:football_predictor_app/core/models.dart';
import 'package:football_predictor_app/main.dart';
import 'package:football_predictor_app/ui/app_state.dart';

Future<void> _fonts() async {
  final dir = '${Platform.environment['HOME']}/development/flutter/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final f in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
    roboto.addFont(Future.value(ByteData.sublistView(File('$dir/$f').readAsBytesSync())));
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File('$dir/MaterialIcons-Regular.otf').readAsBytesSync())));
  await icons.load();
}

void main() {
  final preds = (jsonDecode(File('test/fixtures/sample_predictions.json').readAsStringSync()) as List)
      .map((e) => Prediction.fromJson(Map<String, dynamic>.from(e)))
      .toList();

  Future<void> shot(WidgetTester t, Size size, String name, {bool openFirst = false, String? tab}) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final st = AppState()
      ..predictions = (preds.where((p) => p.kickoffUtc.day == 8).toList()
        ..sort((a, b) => (a.home == 'Barcelona' ? 0 : 1).compareTo(b.home == 'Barcelona' ? 0 : 1)))
      ..selectedDay = DateTime(2026, 12, 8)
      ..lastUpdated = DateTime(2026, 12, 8, 9)
      ..trackRecord = {'settled': 0, 'pending': 9};
    await t.pumpWidget(AppScope(state: st, child: const FootballPredictorApp()));
    await t.pumpAndSettle();
    if (openFirst) {
      await t.tap(find.textContaining('Barcelona').first);
      await t.pumpAndSettle();
    }
    if (tab != null) {
      await t.tap(find.text(tab).last);
      await t.pumpAndSettle();
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
  }

  testWidgets('phone list', (t) => shot(t, const Size(400, 860), 'phone_list'));
  testWidgets('phone detail', (t) => shot(t, const Size(400, 860), 'phone_detail', openFirst: true));
  testWidgets('desktop', (t) => shot(t, const Size(1440, 900), 'desktop', openFirst: true));
  testWidgets('phone settings', (t) => shot(t, const Size(400, 860), 'phone_settings', tab: 'Settings'));
}
