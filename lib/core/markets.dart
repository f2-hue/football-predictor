/// Market probabilities from expected goals / corners / cards.
library;

import 'dart:math' as math;

import 'models.dart';

const int maxGoals = 10;

double dcTau(int i, int j, double lh, double la, double rho) {
  if (i == 0 && j == 0) return math.max(1 - lh * la * rho, 1e-6);
  if (i == 0 && j == 1) return math.max(1 + lh * rho, 1e-6);
  if (i == 1 && j == 0) return math.max(1 + la * rho, 1e-6);
  if (i == 1 && j == 1) return math.max(1 - rho, 1e-6);
  return 1.0;
}

List<double> poissonPmf(double lam, int n) {
  final out = List<double>.filled(n + 1, 0);
  out[0] = math.exp(-lam);
  for (var k = 1; k <= n; k++) {
    out[k] = out[k - 1] * lam / k;
  }
  return out;
}

typedef Matrix = List<List<double>>;

Matrix scoreMatrix(double lh, double la, double rho) {
  final ph = poissonPmf(lh, maxGoals), pa = poissonPmf(la, maxGoals);
  var total = 0.0;
  final m = List<List<double>>.generate(maxGoals + 1, (i) => List<double>.generate(maxGoals + 1, (j) {
        final v = ph[i] * pa[j] * dcTau(i, j, lh, la, rho);
        total += v;
        return v;
      }));
  for (final row in m) {
    for (var j = 0; j < row.length; j++) {
      row[j] /= total;
    }
  }
  return m;
}

/// Wilson–Hilferty gamma quantile (shape k, scale s) for normal quantile z.
double _gammaQuantile(double k, double s, double z) {
  final c = 1 / (9 * k);
  final v = 1 - c + z * math.sqrt(c);
  return k * s * v * v * v;
}

const _zs = [-1.645, -1.036, -0.674, -0.385, 0.0, 0.385, 0.674, 1.036, 1.645];

/// Score matrix averaged over gamma-distributed lambdas (parameter uncertainty, CV = cv).
Matrix mixedMatrix(double lh, double la, double rho, double cv) {
  if (cv <= 0) return scoreMatrix(lh, la, rho);
  final k = 1 / (cv * cv);
  final acc = List<List<double>>.generate(maxGoals + 1, (_) => List<double>.filled(maxGoals + 1, 0));
  for (final zh in _zs) {
    for (final za in _zs) {
      final m = scoreMatrix(math.max(_gammaQuantile(k, lh / k, zh), 0.02), math.max(_gammaQuantile(k, la / k, za), 0.02), rho);
      for (var i = 0; i <= maxGoals; i++) {
        for (var j = 0; j <= maxGoals; j++) {
          acc[i][j] += m[i][j];
        }
      }
    }
  }
  final s = _zs.length * _zs.length;
  for (final row in acc) {
    for (var j = 0; j < row.length; j++) {
      row[j] /= s;
    }
  }
  return acc;
}

double _sum(Matrix m, bool Function(int h, int a) f) {
  var s = 0.0;
  for (var i = 0; i < m.length; i++) {
    for (var j = 0; j < m.length; j++) {
      if (f(i, j)) s += m[i][j];
    }
  }
  return s;
}

const List<double> asianLines = [-2.5, -2.0, -1.75, -1.5, -1.25, -1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5];

String lineKey(double l) => l.toStringAsFixed(2);

Map<String, double> goalMarkets(Matrix m) {
  final o = <String, double>{};
  o['1'] = _sum(m, (h, a) => h > a);
  o['X'] = _sum(m, (h, a) => h == a);
  o['2'] = _sum(m, (h, a) => h < a);
  o['1X'] = o['1']! + o['X']!;
  o['X2'] = o['X']! + o['2']!;
  o['12'] = o['1']! + o['2']!;
  o['DNB 1'] = o['1']! / math.max(o['1']! + o['2']!, 1e-9);
  o['DNB 2'] = 1 - o['DNB 1']!;
  for (final l in [0.5, 1.5, 2.5, 3.5, 4.5]) {
    o['O$l'] = _sum(m, (h, a) => h + a > l);
    o['U$l'] = 1 - o['O$l']!;
  }
  for (var k = 0; k < 5; k++) {
    o['Exactly $k'] = _sum(m, (h, a) => h + a == k);
  }
  for (final side in ['H', 'A']) {
    int g(int h, int a) => side == 'H' ? h : a;
    o['$side O0.5'] = _sum(m, (h, a) => g(h, a) >= 1);
    o['$side O1.5'] = _sum(m, (h, a) => g(h, a) >= 2);
    o['$side O2.5'] = _sum(m, (h, a) => g(h, a) >= 3);
    o['$side =0'] = _sum(m, (h, a) => g(h, a) == 0);
    o['$side =1'] = _sum(m, (h, a) => g(h, a) == 1);
    o['$side =2'] = _sum(m, (h, a) => g(h, a) == 2);
    o['$side 1-2'] = o['$side =1']! + o['$side =2']!;
  }
  o['BTTS Yes'] = _sum(m, (h, a) => h > 0 && a > 0);
  o['BTTS No'] = 1 - o['BTTS Yes']!;
  o['H clean sheet'] = _sum(m, (h, a) => a == 0);
  o['A clean sheet'] = _sum(m, (h, a) => h == 0);
  o['H win to nil'] = _sum(m, (h, a) => h > a && a == 0);
  o['A win to nil'] = _sum(m, (h, a) => a > h && h == 0);
  return o;
}

AsianResult asian(Matrix m, double line) {
  final halves = (line * 4).round().abs() % 2 == 1 ? [line - 0.25, line + 0.25] : [line, line];
  final acc = <int, double>{2: 0, 1: 0, 0: 0, -1: 0, -2: 0};
  for (var i = 0; i < m.length; i++) {
    for (var j = 0; j < m.length; j++) {
      var s = 0;
      for (final l in halves) {
        final v = i - j + l;
        s += v > 1e-9 ? 1 : (v < -1e-9 ? -1 : 0);
      }
      acc[s] = acc[s]! + m[i][j];
    }
  }
  return AsianResult(acc[2]!, acc[1]!, acc[0]!, acc[-1]!, acc[-2]!);
}

Map<String, AsianResult> asianMarkets(Matrix m) => {for (final l in asianLines) lineKey(l): asian(m, l)};

double asianEv(AsianResult r, double odds) {
  final b = odds - 1;
  return r.win * b + r.halfWin * b / 2 - r.halfLoss * 0.5 - r.loss;
}

List<MapEntry<String, double>> topScores(Matrix m, [int n = 5]) {
  final all = <MapEntry<String, double>>[];
  for (var i = 0; i < m.length; i++) {
    for (var j = 0; j < m.length; j++) {
      all.add(MapEntry('$i-$j', m[i][j]));
    }
  }
  all.sort((a, b) => b.value.compareTo(a.value));
  return all.take(n).toList();
}

// --------------------------------------------------------------- counts (corners / cards)
/// Negative-binomial pmf with given mean and variance/mean ratio (exact, no simulation).
List<double> nbPmf(double mean, double varRatio, int n) {
  if (varRatio <= 1.0001) return poissonPmf(mean, n);
  final k = mean / (varRatio - 1);
  final p = k / (k + mean);
  final out = List<double>.filled(n + 1, 0);
  out[0] = math.pow(p, k).toDouble();
  for (var x = 0; x < n; x++) {
    out[x + 1] = out[x] * (x + k) / (x + 1) * (1 - p);
  }
  return out;
}

Map<String, double> countMarkets(String prefix, double mh, double ma, double varRatio, List<double> lines, List<double> teamLines,
    {double shrink = 1.0}) {
  const n = 40;
  final ph = nbPmf(mh, varRatio, n), pa = nbPmf(ma, varRatio, n);
  final tot = List<double>.filled(2 * n + 1, 0);
  for (var i = 0; i <= n; i++) {
    for (var j = 0; j <= n; j++) {
      tot[i + j] += ph[i] * pa[j];
    }
  }
  double over(List<double> pmf, double l) {
    var s = 0.0;
    for (var k = 0; k < pmf.length; k++) {
      if (k > l) s += pmf[k];
    }
    return s;
  }

  double cal(double p) => 0.5 + shrink * (p - 0.5);
  final o = <String, double>{'exp_home': mh, 'exp_away': ma, 'exp_total': mh + ma};
  for (final l in lines) {
    o['$prefix O$l'] = cal(over(tot, l));
    o['$prefix U$l'] = cal(1 - over(tot, l));
  }
  for (final l in teamLines) {
    o['H $prefix O$l'] = cal(over(ph, l));
    o['A $prefix O$l'] = cal(over(pa, l));
    o['H $prefix U$l'] = cal(1 - over(ph, l));
    o['A $prefix U$l'] = cal(1 - over(pa, l));
  }
  return o;
}

// --------------------------------------------------------------- market blending
Map<String, double> devig(Map<String, double> odds) {
  final out = <String, double>{};
  final h = odds['1'], d = odds['X'], a = odds['2'];
  if (h != null && d != null && a != null && h > 1 && d > 1 && a > 1) {
    final s = 1 / h + 1 / d + 1 / a;
    out['1'] = 1 / h / s;
    out['X'] = 1 / d / s;
    out['2'] = 1 / a / s;
    out['margin'] = s - 1;
  }
  final ov = odds['O2.5'], un = odds['U2.5'];
  if (ov != null && un != null && ov > 1 && un > 1) {
    out['O2.5'] = (1 / ov) / (1 / ov + 1 / un);
  }
  return out;
}

/// Adjust (lh, la) so the DC matrix reproduces target P(1)-P(2) and/or P(O2.5).
(double, double) fitToTargets(double lh, double la, double rho, double? diffTarget, double? o25Target) {
  var t = lh + la, s = lh - la;
  (double, double) probs(double t, double s) {
    final m = scoreMatrix(math.max((t + s) / 2, 0.05), math.max((t - s) / 2, 0.05), rho);
    return (_sum(m, (h, a) => h > a) - _sum(m, (h, a) => h < a), _sum(m, (h, a) => h + a > 2.5));
  }

  for (var it = 0; it < 5; it++) {
    if (diffTarget != null) {
      var lo = -t + 0.1, hi = t - 0.1;
      for (var k = 0; k < 30; k++) {
        final mid = (lo + hi) / 2;
        if (probs(t, mid).$1 < diffTarget) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      s = (lo + hi) / 2;
    }
    if (o25Target == null) break;
    var lo = s.abs() + 0.1, hi = 8.0;
    for (var k = 0; k < 30; k++) {
      final mid = (lo + hi) / 2;
      if (probs(mid, s).$2 < o25Target) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    t = (lo + hi) / 2;
  }
  return (math.max((t + s) / 2, 0.05), math.max((t - s) / 2, 0.05));
}
