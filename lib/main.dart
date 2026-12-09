import 'dart:io';

import 'package:flutter/material.dart';

import 'ui/app_state.dart';
import 'ui/live_page.dart';
import 'ui/other_pages.dart';
import 'ui/predictions_page.dart';
import 'ui/update_ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  runApp(AppScope(state: state, child: const FootballPredictorApp()));
  state.init();
}

class FootballPredictorApp extends StatelessWidget {
  const FootballPredictorApp({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    const seed = Color(0xFF1F3864);
    return MaterialApp(
      title: 'Football Predictor',
      debugShowCheckedModeBanner: false,
      themeMode: st.themeMode,
      theme: ThemeData(colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.light),
      darkTheme: ThemeData(colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.dark),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // automatic update check shortly after start-up (at most every 6 hours, silent when offline)
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future<void>.delayed(const Duration(seconds: 3), () {
          if (mounted) checkForUpdates(context, silent: true);
        });
      });
    }
  }

  static const _pages = [PredictionsPage(), LivePage(), TrackRecordPage(), SettingsPage(), AboutPage()];
  static const _dest = [
    (Icons.sports_soccer_outlined, Icons.sports_soccer, 'Matches'),
    (Icons.live_tv_outlined, Icons.live_tv, 'Live'),
    (Icons.query_stats_outlined, Icons.query_stats, 'Record'),
    (Icons.settings_outlined, Icons.settings, 'Settings'),
    (Icons.info_outline, Icons.info, 'About'),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final body = IndexedStack(index: _index, children: _pages);
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: (i) {
                setState(() => _index = i);
                currentTab.value = i;
              },
              labelType: NavigationRailLabelType.all,
              leading: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Icon(Icons.analytics, size: 32)),
              destinations: [for (final d in _dest) NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3))],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          setState(() => _index = i);
          currentTab.value = i;
        },
        destinations: [for (final d in _dest) NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3)],
      ),
    );
  }
}
