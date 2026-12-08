import 'package:flutter_test/flutter_test.dart';
import 'package:football_predictor_app/core/team_names.dart';

void main() {
  // football-data names (left) vs names seen in the ESPN / UEFA feeds (right)
  const cases = <String, List<String>>{
    'E0|Bournemouth': ['AFC Bournemouth'], 'E0|Brighton': ['Brighton & Hove Albion'], 'E0|Coventry': ['Coventry City'],
    'E0|Hull': ['Hull City'], 'E0|Ipswich': ['Ipswich Town'], 'E0|Leeds': ['Leeds United'], 'E0|Man City': ['Manchester City'],
    'E0|Man United': ['Manchester United', 'Man Utd'], 'E0|Newcastle': ['Newcastle United'], "E0|Nott'm Forest": ['Nottingham Forest'],
    'E0|Tottenham': ['Tottenham Hotspur'],
    'SP1|Alaves': ['Alavés'], 'SP1|Ath Bilbao': ['Athletic Club'], 'SP1|Ath Madrid': ['Atlético Madrid', 'Atleti'], 'SP1|Celta': ['Celta Vigo'],
    'SP1|La Coruna': ['Deportivo'], 'SP1|Espanol': ['Espanyol'], 'SP1|Malaga': ['Málaga'], 'SP1|Santander': ['Racing Santander'],
    'SP1|Vallecano': ['Rayo Vallecano'], 'SP1|Betis': ['Real Betis'], 'SP1|Sociedad': ['Real Sociedad'], 'SP1|Real Madrid': ['Real Madrid'],
    'I1|Milan': ['AC Milan'], 'I1|Roma': ['AS Roma'], 'I1|Inter': ['Internazionale'],
    'D1|Union Berlin': ['1. FC Union Berlin'], 'D1|Leverkusen': ['Bayer Leverkusen'], 'D1|Dortmund': ['Borussia Dortmund', 'B. Dortmund'],
    "D1|M'gladbach": ['Borussia Mönchengladbach'], 'D1|Ein Frankfurt': ['Eintracht Frankfurt', 'Frankfurt'], 'D1|Augsburg': ['FC Augsburg'],
    'D1|FC Koln': ['FC Cologne'], 'D1|Hamburg': ['Hamburg SV'], 'D1|Freiburg': ['SC Freiburg'], 'D1|Paderborn': ['SC Paderborn 07'],
    'D1|Elversberg': ['SV Elversberg'], 'D1|Hoffenheim': ['TSG Hoffenheim'], 'D1|Stuttgart': ['VfB Stuttgart'],
    'D1|Bayern Munich': ['Bayern München'], 'D1|RB Leipzig': ['Leipzig'],
    'F1|Monaco': ['AS Monaco'], 'F1|Le Havre': ['Le Havre AC'], 'F1|Paris SG': ['Paris Saint-Germain', 'Paris'], 'F1|Paris FC': ['Paris FC'],
    'F1|Rennes': ['Stade Rennais'],
    'P1|Sp Braga': ['Braga'], 'P1|Nacional': ['C.D. Nacional'], 'P1|Famalicao': ['FC Famalicao'], 'P1|Porto': ['FC Porto'],
    'P1|Sp Lisbon': ['Sporting CP'], 'P1|Guimaraes': ['Vitória de Guimaraes'],
    'N1|Den Haag': ['ADO Den Haag'], 'N1|Ajax': ['Ajax Amsterdam'], 'N1|Groningen': ['FC Groningen'], 'N1|Twente': ['FC Twente'],
    'N1|Utrecht': ['FC Utrecht'], 'N1|Feyenoord': ['Feyenoord Rotterdam'], 'N1|For Sittard': ['Fortuna Sittard'],
    'N1|Nijmegen': ['NEC Nijmegen', 'N.E.C.'], 'N1|Zwolle': ['PEC Zwolle'], 'N1|Cambuur': ['SC Cambuur'], 'N1|PSV Eindhoven': ['PSV'],
    'B1|Cercle Brugge': ['Cercle Brugge KSV'], 'B1|Gent': ['KAA Gent'], 'B1|Kortrijk': ['KV Kortrijk'], 'B1|Mechelen': ['KV Mechelen'],
    'B1|Westerlo': ['KVC Westerlo'], 'B1|RAAL La Louviere': ['RAAL La Louvière'], 'B1|Genk': ['Racing Genk'],
    'B1|Charleroi': ['Royal Charleroi SC'], 'B1|St Truiden': ['Sint-Truidense'], 'B1|Standard': ['Standard Liege'],
    'B1|St. Gilloise': ['Union St.-Gilloise', 'Union SG'], 'B1|Beveren': ['Waasland-Beveren'], 'B1|Waregem': ['Zulte-Waregem'],
    'SC0|Hearts': ['Heart of Midlothian'], 'SC0|Dundee': ['Dundee'], 'SC0|Dundee United': ['Dundee United'],
    'G1|AEK': ['AEK Athens'], 'G1|Asteras Tripolis': ['Asteras Tripoli'], 'G1|Levadeiakos': ['Levadiakos'], 'G1|Olympiakos': ['Olympiacos'],
    'G1|Aris': ['Aris T.'], 'G1|Kifisia': ['Kifisia'],
  };
  const leagues = <String, List<String>>{
    'E0': ['Arsenal', 'Aston Villa', 'Bournemouth', 'Brentford', 'Brighton', 'Burnley', 'Chelsea', 'Coventry', 'Crystal Palace', 'Everton', 'Fulham', 'Hull', 'Ipswich', 'Leeds', 'Liverpool', 'Man City', 'Man United', 'Newcastle', "Nott'm Forest", 'Sunderland', 'Tottenham', 'West Ham', 'Wolves'],
    'SP1': ['Alaves', 'Ath Bilbao', 'Ath Madrid', 'Barcelona', 'Betis', 'Celta', 'Elche', 'Espanol', 'Getafe', 'Girona', 'La Coruna', 'Levante', 'Malaga', 'Mallorca', 'Osasuna', 'Oviedo', 'Real Madrid', 'Santander', 'Sevilla', 'Sociedad', 'Valencia', 'Vallecano', 'Villarreal'],
    'I1': ['Atalanta', 'Bologna', 'Cagliari', 'Como', 'Cremonese', 'Fiorentina', 'Frosinone', 'Genoa', 'Inter', 'Juventus', 'Lazio', 'Lecce', 'Milan', 'Monza', 'Napoli', 'Parma', 'Pisa', 'Roma', 'Sassuolo', 'Torino', 'Udinese', 'Venezia', 'Verona'],
    'D1': ['Augsburg', 'Bayern Munich', 'Dortmund', 'Ein Frankfurt', 'Elversberg', 'FC Koln', 'Freiburg', 'Hamburg', 'Heidenheim', 'Hoffenheim', 'Leverkusen', "M'gladbach", 'Mainz', 'Paderborn', 'RB Leipzig', 'Schalke 04', 'St Pauli', 'Stuttgart', 'Union Berlin', 'Werder Bremen', 'Wolfsburg'],
    'F1': ['Angers', 'Auxerre', 'Brest', 'Le Havre', 'Le Mans', 'Lens', 'Lille', 'Lorient', 'Lyon', 'Marseille', 'Metz', 'Monaco', 'Nantes', 'Nice', 'Paris FC', 'Paris SG', 'Rennes', 'Strasbourg', 'Toulouse', 'Troyes'],
    'P1': ['AVS', 'Academico Viseu', 'Alverca', 'Arouca', 'Benfica', 'Casa Pia', 'Estoril', 'Estrela', 'Famalicao', 'Gil Vicente', 'Guimaraes', 'Maritimo', 'Moreirense', 'Nacional', 'Porto', 'Rio Ave', 'Santa Clara', 'Sp Braga', 'Sp Lisbon', 'Tondela'],
    'N1': ['AZ Alkmaar', 'Ajax', 'Cambuur', 'Den Haag', 'Excelsior', 'Feyenoord', 'For Sittard', 'Go Ahead Eagles', 'Groningen', 'Heerenveen', 'Heracles', 'NAC Breda', 'Nijmegen', 'PSV Eindhoven', 'Sparta Rotterdam', 'Telstar', 'Twente', 'Utrecht', 'Volendam', 'Willem II', 'Zwolle'],
    'B1': ['Anderlecht', 'Antwerp', 'Beveren', 'Cercle Brugge', 'Charleroi', 'Club Brugge', 'Dender', 'Genk', 'Gent', 'Kortrijk', 'Lommel SK', 'Mechelen', 'Oud-Heverlee Leuven', 'RAAL La Louviere', 'St Truiden', 'St. Gilloise', 'Standard', 'Waregem', 'Westerlo'],
    'SC0': ['Aberdeen', 'Celtic', 'Dundee', 'Dundee United', 'Falkirk', 'Hearts', 'Hibernian', 'Kilmarnock', 'Livingston', 'Motherwell', 'Rangers', 'St Johnstone', 'St Mirren'],
    'G1': ['AEK', 'Aris', 'Asteras Tripolis', 'Atromitos', 'Iraklis', 'Kalamata', 'Kifisia', 'Larisa', 'Levadeiakos', 'OFI Crete', 'Olympiakos', 'PAOK', 'Panathinaikos', 'Panetolikos', 'Panserraikos', 'Volos NFC'],
  };

  test('outside names map to the football-data name of the same league', () {
    final bad = <String>[];
    cases.forEach((k, outs) {
      final parts = k.split('|');
      final m = TeamMatcher(leagues[parts[0]]!);
      for (final o in outs) {
        final r = m.resolve(o);
        if (r != parts[1]) bad.add('$o -> $r (want ${parts[1]})');
      }
    });
    expect(bad, isEmpty);
  });

  test('every football-data name maps to itself and unknown clubs give null', () {
    leagues.forEach((_, names) {
      final m = TeamMatcher(names);
      for (final n in names) {
        expect(m.resolve(n), n);
      }
    });
    expect(TeamMatcher(leagues['E0']!).resolve('Torreense'), isNull);
    expect(TeamMatcher(leagues['SC0']!).resolve('Ross County'), isNull);
  });
}
