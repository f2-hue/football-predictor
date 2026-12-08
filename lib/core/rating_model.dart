/// Weighted Poisson log-linear team ratings with ridge shrinkage (Newton-Raphson).
///   log E[y_home] = mu + homeAdv + att[h] - def[a]
///   log E[y_away] = mu           + att[a] - def[h]
/// Works on non-integer targets (xG blends, corners, cards) – Poisson quasi-likelihood.
library;

import 'dart:math' as math;

class RatingRow {
  final String home, away;
  final double yHome, yAway, weight;
  final bool neutral;
  RatingRow(this.home, this.away, this.yHome, this.yAway, this.weight, {this.neutral = false});
}

class RatingModel {
  final double ridge;
  final Map<String, int> index = {};
  List<double> theta = [];
  final Map<String, (double, double)> prior;
  final (double, double) unknownPrior;

  RatingModel({this.ridge = 3.0, this.prior = const {}, this.unknownPrior = (-0.2, -0.15)});

  bool known(String team) => index.containsKey(team);
  int get nTeams => index.length;

  RatingModel fit(List<RatingRow> rows, {int maxIter = 60}) {
    final teams = <String>{for (final r in rows) ...[r.home, r.away]}.toList()..sort();
    for (var i = 0; i < teams.length; i++) {
      index[teams[i]] = i;
    }
    final n = teams.length, p = 2 + 2 * n;
    final p0 = List<double>.filled(p, 0);
    prior.forEach((t, v) {
      final i = index[t];
      if (i != null) {
        p0[2 + i] = v.$1;
        p0[2 + n + i] = v.$2;
      }
    });
    var sw = 0.0, swy = 0.0;
    for (final r in rows) {
      sw += 2 * r.weight;
      swy += r.weight * (r.yHome + r.yAway);
    }
    theta = List<double>.from(p0);
    theta[0] = math.log(math.max(swy / math.max(sw, 1e-9), 0.05));

    for (var it = 0; it < maxIter; it++) {
      final grad = List<double>.filled(p, 0);
      final hess = List<List<double>>.generate(p, (_) => List<double>.filled(p, 0));
      for (final r in rows) {
        final hi = index[r.home]!, ai = index[r.away]!;
        // each observation touches at most 4 parameters -> sparse accumulation
        final obs = [
          (r.yHome, <int>[0, if (!r.neutral) 1, 2 + hi, 2 + n + ai], <double>[1, if (!r.neutral) 1, 1, -1]),
          (r.yAway, <int>[0, 2 + ai, 2 + n + hi], <double>[1, 1, -1]),
        ];
        for (final (y, idx, x) in obs) {
          var eta = 0.0;
          for (var k = 0; k < idx.length; k++) {
            eta += theta[idx[k]] * x[k];
          }
          eta = eta.clamp(-10.0, 10.0);
          final mu = math.exp(eta);
          final res = r.weight * (y - mu), wmu = r.weight * mu;
          for (var k = 0; k < idx.length; k++) {
            grad[idx[k]] += res * x[k];
            for (var l = 0; l < idx.length; l++) {
              hess[idx[k]][idx[l]] += wmu * x[k] * x[l];
            }
          }
        }
      }
      for (var j = 0; j < p; j++) {
        final pen = j >= 2 ? ridge : 0.0;
        grad[j] -= pen * (theta[j] - p0[j]);
        hess[j][j] += pen + 1e-8;
      }
      final step = _choleskySolve(hess, grad);
      var maxStep = 0.0;
      for (var j = 0; j < p; j++) {
        theta[j] += step[j];
        maxStep = math.max(maxStep, step[j].abs());
      }
      if (maxStep < 1e-7) break;
    }
    return this;
  }

  double _att(String t) {
    final i = index[t];
    return i == null ? (prior[t]?.$1 ?? unknownPrior.$1) : theta[2 + i];
  }

  double _def(String t) {
    final i = index[t];
    return i == null ? (prior[t]?.$2 ?? unknownPrior.$2) : theta[2 + nTeams + i];
  }

  double get homeAdvantage => theta[1];

  (double, double) expect(String home, String away, {bool neutral = false}) {
    final ha = neutral ? 0.0 : theta[1];
    return (
      math.exp(theta[0] + ha + _att(home) - _def(away)),
      math.exp(theta[0] + _att(away) - _def(home)),
    );
  }

  /// Overall strength (attack + defence) – used for display / sorting.
  double strength(String t) => _att(t) + _def(t);
}

/// Solve A x = b for symmetric positive-definite A (in place copy).
List<double> _choleskySolve(List<List<double>> a, List<double> b) {
  final n = b.length;
  final l = List<List<double>>.generate(n, (_) => List<double>.filled(n, 0));
  for (var i = 0; i < n; i++) {
    for (var j = 0; j <= i; j++) {
      var s = a[i][j];
      final li = l[i], lj = l[j];
      for (var k = 0; k < j; k++) {
        s -= li[k] * lj[k];
      }
      if (i == j) {
        li[i] = math.sqrt(math.max(s, 1e-12));
      } else {
        li[j] = s / lj[j];
      }
    }
  }
  final y = List<double>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    var s = b[i];
    for (var k = 0; k < i; k++) {
      s -= l[i][k] * y[k];
    }
    y[i] = s / l[i][i];
  }
  final x = List<double>.filled(n, 0);
  for (var i = n - 1; i >= 0; i--) {
    var s = y[i];
    for (var k = i + 1; k < n; k++) {
      s -= l[k][i] * x[k];
    }
    x[i] = s / l[i][i];
  }
  return x;
}
