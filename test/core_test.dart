import 'package:flutter_test/flutter_test.dart';
import 'package:football_predictor_app/core/competitions.dart';
import 'package:football_predictor_app/core/data_sources.dart';
import 'package:football_predictor_app/core/markets.dart';
import 'package:football_predictor_app/core/predictor.dart';

void main() {
  group('strict competition filtering', () {
    test('only top divisions are whitelisted', () {
      expect(domesticBySourceCode('E0')?.name, 'Premier League');
      for (final lower in ['E1', 'E2', 'D2', 'I2', 'SP2', 'F2', 'SC1', 'EC']) {
        expect(domesticBySourceCode(lower), isNull, reason: lower);
      }
      expect(uefaCompetitions.map((c) => c.sourceCode), ['1', '14', '2019']);
    });

    Map<String, dynamic> uefaMatch({String compId = '1', String sex = 'MALE', String age = 'ADULT', String teamType = 'DOMESTIC_MEN_TEAM_A', bool placeholder = false}) => {
          'id': '1',
          'status': 'FINISHED',
          'seasonYear': '2027',
          'kickOffTime': {'dateTime': '2026-12-08T20:00:00Z'},
          'competition': {'id': compId, 'age': age, 'sex': sex, 'teamCategory': 'CLUB'},
          'homeTeam': {'id': '10', 'internationalName': 'A', 'countryCode': 'ENG', 'teamTypeDetail': teamType, 'isPlaceHolder': placeholder},
          'awayTeam': {'id': '11', 'internationalName': 'B', 'countryCode': 'ESP', 'teamTypeDetail': 'DOMESTIC_MEN_TEAM_A'},
          'score': {'regular': {'home': 2, 'away': 1}, 'total': {'home': 3, 'away': 1}},
          'round': {'metaData': {'name': 'League Phase'}},
        };

    test('UEFA metadata validation', () {
      final ucl = uefaBySourceId('1')!;
      final ok = parseUefaMatch(uefaMatch(), ucl)!;
      expect(ok.competitionId, 'UEFA-1');
      expect(ok.homeGoals, 2, reason: '90-minute score, not extra time');
      expect(parseUefaMatch(uefaMatch(sex: 'FEMALE'), ucl), isNull);
      expect(parseUefaMatch(uefaMatch(age: 'U19'), ucl), isNull);
      expect(parseUefaMatch(uefaMatch(teamType: 'DOMESTIC_WOMEN_TEAM_A'), ucl), isNull);
      expect(parseUefaMatch(uefaMatch(placeholder: true), ucl), isNull);
      expect(parseUefaMatch(uefaMatch(compId: '27'), ucl), isNull, reason: 'wrong competition ID');
    });
  });

  group('markets', () {
    final m = scoreMatrix(1.6, 1.1, -0.05);
    final p = goalMarkets(m);
    test('probabilities sum to one', () {
      expect(p['1']! + p['X']! + p['2']!, closeTo(1, 1e-9));
      expect(p['O2.5']! + p['U2.5']!, closeTo(1, 1e-9));
    });
    test('asian handicap settlement', () {
      expect(asian(m, -0.5).win, closeTo(p['1']!, 1e-9));
      expect(asian(m, 0).push, closeTo(p['X']!, 1e-9));
      final q = asian(m, -0.25);
      expect(q.halfLoss, closeTo(p['X']!, 1e-9));
      expect(q.win, closeTo(p['1']!, 1e-9));
    });
    test('blend solver hits targets', () {
      final (lh, la) = fitToTargets(1.6, 1.1, -0.05, 0.10, 0.50);
      final q = goalMarkets(scoreMatrix(lh, la, -0.05));
      expect(q['1']! - q['2']!, closeTo(0.10, 1e-3));
      expect(q['O2.5']!, closeTo(0.50, 1e-3));
    });
    test('negative binomial pmf sums to one', () {
      expect(nbPmf(5.0, 1.3, 60).reduce((a, b) => a + b), closeTo(1, 1e-6));
    });
  });

  group('settlement', () {
    test('pick keys', () {
      expect(settle('O1.5', 1, 1), 1);
      expect(settle('H =0', 0, 2), 1);
      expect(settle('A 1-2', 0, 3), 0);
      expect(settle('AH home +1.5', 0, 1), 1);
      expect(settle('AH away -1.5', 0, 1), 0);
      expect(settle('Cards U4.5', 1, 1, hy: 2, ay: 3), 0);
      expect(settle('Corners O9.5', 1, 1), isNull);
    });
  });

  test('UK time conversion handles BST', () {
    expect(ukToUtc(2026, 12, 7, 20, 0), DateTime.utc(2026, 12, 7, 20, 0));
    expect(ukToUtc(2026, 8, 21, 20, 0), DateTime.utc(2026, 8, 21, 19, 0));
  });
}
