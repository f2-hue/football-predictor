// In-app updates from GitHub Releases (https://github.com/f2-hue/football-predictor/releases).
//
// Every push to `main` makes GitHub Actions build the app and publish a release
// tagged vMAJOR.MINOR.BUILD with these assets:
//   football-predictor-android-arm64.apk / -armv7.apk / -x86_64.apk / -universal.apk
//   football-predictor-linux-x64.tar.gz
// The app compares the release version with its own and, if newer, downloads and
// installs it (Android: system installer prompt; Linux: replaces the installed bundle).
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

const updateRepo = 'f2-hue/football-predictor';

class UpdateInfo {
  UpdateInfo({required this.version, required this.notes, required this.assets, required this.pageUrl});
  final String version; // e.g. 1.0.7
  final String notes;
  final Map<String, String> assets; // name -> download url
  final String pageUrl;

  /// The download for this device, or null if this platform cannot self-update.
  String? get assetForThisDevice {
    if (Platform.isAndroid) {
      final v = Platform.version; // ... on "android_arm64"
      final abi = v.contains('android_arm64')
          ? 'arm64'
          : v.contains('android_arm')
              ? 'armv7'
              : v.contains('android_x64')
                  ? 'x86_64'
                  : 'universal';
      return assets['football-predictor-android-$abi.apk'] ?? assets['football-predictor-android-universal.apk'];
    }
    if (Platform.isLinux) return assets['football-predictor-linux-x64.tar.gz'];
    return null;
  }
}

/// Numeric comparison of dotted versions: 1.0.10 > 1.0.9.
int compareVersions(String a, String b) {
  List<int> p(String s) => s.replaceFirst(RegExp(r'^v'), '').split(RegExp(r'[.+]')).map((e) => int.tryParse(e) ?? 0).toList();
  final x = p(a), y = p(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}

class Updater {
  Updater({http.Client? client}) : _c = client ?? http.Client();
  final http.Client _c;

  Future<String> currentVersion() async => (await PackageInfo.fromPlatform()).version;

  /// Latest published release, or null when none / offline.
  Future<UpdateInfo?> latest() async {
    final r = await _c.get(Uri.parse('https://api.github.com/repos/$updateRepo/releases/latest'),
        headers: {'Accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 20));
    if (r.statusCode == 404) return null; // no releases yet
    if (r.statusCode != 200) throw HttpException('GitHub returned ${r.statusCode}');
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    return UpdateInfo(
      version: (j['tag_name'] as String).replaceFirst(RegExp(r'^v'), ''),
      notes: (j['body'] as String?) ?? '',
      pageUrl: j['html_url'] as String,
      assets: {
        for (final a in (j['assets'] as List).cast<Map<String, dynamic>>())
          a['name'] as String: a['browser_download_url'] as String,
      },
    );
  }

  /// Returns the newer release if there is one for this device.
  Future<UpdateInfo?> check() async {
    final l = await latest();
    if (l == null || l.assetForThisDevice == null) return null;
    return compareVersions(l.version, await currentVersion()) > 0 ? l : null;
  }

  /// Linux: download the bundle and swap it in place of the running installation.
  /// Returns the path of the new executable (caller restarts the app).
  Future<String> installLinux(UpdateInfo u, void Function(double) progress, {String? exePath}) async {
    final exe = File(exePath ?? linuxExecutable());
    final appDir = exe.parent;
    final parent = appDir.parent;
    if (!await _writable(parent)) {
      throw FileSystemException('The app folder is not writable; reinstall with linux/packaging/install.sh', appDir.path);
    }
    final tmp = await Directory.systemTemp.createTemp('fp-update-');
    try {
      final tgz = File('${tmp.path}/update.tar.gz');
      final req = await _c.send(http.Request('GET', Uri.parse(u.assetForThisDevice!)));
      if (req.statusCode != 200) throw HttpException('download failed (${req.statusCode})');
      final total = req.contentLength ?? 0;
      var got = 0;
      final sink = tgz.openWrite();
      await for (final chunk in req.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) progress(got / total);
      }
      await sink.close();
      final x = await Process.run('tar', ['-xzf', tgz.path, '-C', tmp.path]);
      if (x.exitCode != 0) throw ProcessException('tar', [], '${x.stderr}', x.exitCode);
      final newDir = Directory('${tmp.path}/football-predictor');
      final newExe = File('${newDir.path}/${exe.uri.pathSegments.last}');
      if (!await newExe.exists()) throw const FileSystemException('update archive is missing the program');
      // swap: current -> .old, new -> current (same filesystem via a staging copy next to it)
      final staging = Directory('${appDir.path}.new');
      if (await staging.exists()) await staging.delete(recursive: true);
      final cp = await Process.run('cp', ['-a', newDir.path, staging.path]);
      if (cp.exitCode != 0) throw ProcessException('cp', [], '${cp.stderr}', cp.exitCode);
      final old = Directory('${appDir.path}.old');
      if (await old.exists()) await old.delete(recursive: true);
      await appDir.rename(old.path);
      await staging.rename(appDir.path);
      await old.delete(recursive: true).catchError((_) => old);
      return exe.path;
    } finally {
      await tmp.delete(recursive: true).catchError((_) => tmp);
    }
  }

  /// The installed program. If the files were replaced while the app was running,
  /// Linux reports the old path with a " (deleted)" suffix – strip it, and fall back to
  /// the standard install location.
  static String linuxExecutable() {
    var p = Platform.resolvedExecutable.replaceFirst(RegExp(r' \(deleted\)$'), '');
    if (!File(p).existsSync()) {
      final std = '${Platform.environment['HOME']}/.local/opt/football-predictor/football_predictor_app';
      if (File(std).existsSync()) p = std;
    }
    return p;
  }

  Future<bool> _writable(Directory d) async {
    try {
      final f = File('${d.path}/.fp-write-test');
      await f.writeAsString('x');
      await f.delete();
      return true;
    } catch (_) {
      return false;
    }
  }
}
