import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/updater.dart';

/// Checks GitHub Releases and offers the update. [silent]: no messages when up to date / offline
/// (used for the automatic check at start-up, at most every 6 hours).
Future<void> checkForUpdates(BuildContext context, {bool silent = false}) async {
  if (!(Platform.isAndroid || Platform.isLinux)) {
    if (!silent) _snack(context, 'Automatic updates are available on Android and Linux.');
    return;
  }
  final prefs = await SharedPreferences.getInstance();
  if (silent) {
    final last = prefs.getInt('updateCheckedAt') ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - last < const Duration(hours: 6).inMilliseconds) return;
  }
  UpdateInfo? u;
  try {
    u = await Updater().check();
    await prefs.setInt('updateCheckedAt', DateTime.now().millisecondsSinceEpoch);
  } catch (e) {
    if (!silent && context.mounted) _snack(context, 'Could not check for updates: $e');
    return;
  }
  final current = (await PackageInfo.fromPlatform()).version;
  if (!context.mounted) return;
  if (u == null) {
    if (!silent) _snack(context, 'You have the latest version ($current).');
    return;
  }
  final go = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.system_update),
      title: Text('Update available: ${u!.version}'),
      content: SingleChildScrollView(
        child: Text('You have $current.\n\n${u.notes.trim().isEmpty ? 'Improvements and fixes.' : u.notes.trim()}'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Later')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Update now')),
      ],
    ),
  );
  if (go == true && context.mounted) await _install(context, u);
}

Future<void> _install(BuildContext context, UpdateInfo u) async {
  final progress = ValueNotifier<double?>(null);
  final status = ValueNotifier<String>('Downloading…');
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (c) => AlertDialog(
      title: Text('Updating to ${u.version}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        ValueListenableBuilder<double?>(
          valueListenable: progress,
          builder: (_, v, _) => LinearProgressIndicator(value: v),
        ),
        const SizedBox(height: 12),
        ValueListenableBuilder<String>(valueListenable: status, builder: (_, s, _) => Text(s)),
      ]),
    ),
  );
  void close() {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }

  try {
    if (Platform.isAndroid) {
      final done = Completer<void>();
      OtaUpdate().execute(u.assetForThisDevice!, destinationFilename: 'football-predictor-update.apk').listen(
        (e) {
          switch (e.status) {
            case OtaStatus.DOWNLOADING:
              final p = double.tryParse(e.value ?? '');
              progress.value = p == null ? null : p / 100;
              status.value = 'Downloading… ${e.value ?? ''}%';
            case OtaStatus.INSTALLING:
            case OtaStatus.INSTALLATION_DONE:
              status.value = 'Opening the installer – tap "Update" / "Install".';
              if (!done.isCompleted) done.complete();
            default:
              if (!done.isCompleted) {
                done.completeError(e.status == OtaStatus.PERMISSION_NOT_GRANTED_ERROR
                    ? 'Allow "Install unknown apps" for Football Predictor, then try again.'
                    : 'Update failed (${e.status.name}) ${e.value ?? ''}');
              }
          }
        },
        onError: (Object err) {
          if (!done.isCompleted) done.completeError(err);
        },
      );
      await done.future;
      await Future<void>.delayed(const Duration(seconds: 2));
      close();
    } else {
      final exe = await Updater().installLinux(u, (p) {
        progress.value = p;
        status.value = 'Downloading… ${(p * 100).toStringAsFixed(0)}%';
      });
      status.value = 'Installed – restarting…';
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await Process.start(exe, const [], mode: ProcessStartMode.detached);
      exit(0);
    }
  } catch (e) {
    close();
    if (context.mounted) _snack(context, '$e');
  }
}

void _snack(BuildContext context, String m) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));

/// "Version x · Check for updates" tile for Settings.
class UpdateTile extends StatelessWidget {
  const UpdateTile({super.key});
  @override
  Widget build(BuildContext context) => FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (context, snap) => ListTile(
          leading: const Icon(Icons.system_update),
          title: const Text('Check for updates'),
          subtitle: Text('Installed version ${snap.data?.version ?? '…'} · updates come from github.com/$updateRepo'),
          onTap: () => checkForUpdates(context),
        ),
      );
}
