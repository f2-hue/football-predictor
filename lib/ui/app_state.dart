import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/competitions.dart';
import '../core/engine.dart';
import '../core/models.dart';

/// Holds settings + the latest predictions. The heavy work runs in a background isolate.
class AppState extends ChangeNotifier {
  Set<String> enabled = allCompetitions.map((c) => c.id).toSet();
  ThemeMode themeMode = ThemeMode.system;
  bool picksOnly = false;
  DateTime selectedDay = _today();

  bool loading = false;
  String? error;
  List<Prediction> predictions = [];
  List<String> log = [];
  int rejected = 0;
  Map<String, dynamic> trackRecord = {};
  DateTime? lastUpdated;
  String? _cacheDir;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('enabled');
    if (saved != null) {
      // keep only IDs that are still in the whitelist
      enabled = saved.where((id) => competitionById(id) != null).toSet();
    }
    themeMode = ThemeMode.values[prefs.getInt('theme') ?? 0];
    picksOnly = prefs.getBool('picksOnly') ?? false;
    _cacheDir = '${(await getApplicationSupportDirectory()).path}/fp_cache';
    notifyListeners();
    await refresh();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('enabled', enabled.toList());
    await prefs.setInt('theme', themeMode.index);
    await prefs.setBool('picksOnly', picksOnly);
  }

  void setTheme(ThemeMode m) {
    themeMode = m;
    _save();
    notifyListeners();
  }

  void setPicksOnly(bool v) {
    picksOnly = v;
    _save();
    notifyListeners();
  }

  Future<void> toggleCompetition(String id, bool on) async {
    if (on) {
      enabled.add(id);
    } else {
      enabled.remove(id);
    }
    await _save();
    notifyListeners();
  }

  Future<void> selectDay(DateTime d) async {
    selectedDay = DateTime(d.year, d.month, d.day);
    notifyListeners();
    await refresh();
  }

  Future<void> refresh({bool force = false}) async {
    if (_cacheDir == null || loading) return;
    loading = true;
    error = null;
    notifyListeners();
    final from = selectedDay.toUtc();
    final to = DateTime(selectedDay.year, selectedDay.month, selectedDay.day + 1).toUtc();
    final req = EngineRequest(_cacheDir!, from, to, enabled.toList(), forceRefresh: force);
    try {
      final res = await Isolate.run(() => runEngine(req));
      predictions = res.predictions..sort((a, b) => a.kickoffUtc.compareTo(b.kickoffUtc));
      log = res.log;
      rejected = res.rejectedOtherDivisions;
      trackRecord = res.trackRecord;
      lastUpdated = DateTime.now();
    } catch (e) {
      error = '$e';
    }
    loading = false;
    notifyListeners();
  }

  List<Prediction> get visible => predictions
      .where((p) => enabled.contains(p.competitionId))
      .where((p) => !picksOnly || p.verdict != 'NO BET')
      .toList();
}

/// Minimal InheritedNotifier so widgets can read the state without extra packages.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
