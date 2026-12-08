/// Competition registry with STRICT whitelisting.
///
/// Only the highest men's first division of each supported country, plus the three
/// men's UEFA club competitions, are allowed. Everything is selected by explicit
/// competition ID – never by country search or by club name.
library;

enum CompetitionType { domesticTopFlight, uefaClub }

class Competition {
  /// Stable internal ID stored with every fixture, e.g. `FD-E0`, `UEFA-1`.
  final String id;
  final String name;
  final String country;
  final CompetitionType type;

  /// ID used by the data source (football-data.co.uk division code or UEFA competitionId).
  final String sourceCode;

  /// Number of clubs in the division this season (used as a sanity check).
  final int expectedTeams;
  final String shortName;

  const Competition({
    required this.id,
    required this.name,
    required this.shortName,
    required this.country,
    required this.type,
    required this.sourceCode,
    this.expectedTeams = 0,
  });

  bool get isUefa => type == CompetitionType.uefaClub;
}

/// The ONLY domestic leagues allowed (top tier, men's, professional).
/// football-data.co.uk codes: E0 = Premier League (E1 = Championship etc. are rejected).
const List<Competition> domesticCompetitions = [
  Competition(id: 'FD-E0', name: 'Premier League', shortName: 'EPL', country: 'England', type: CompetitionType.domesticTopFlight, sourceCode: 'E0', expectedTeams: 20),
  Competition(id: 'FD-SP1', name: 'LaLiga (Primera División)', shortName: 'LaLiga', country: 'Spain', type: CompetitionType.domesticTopFlight, sourceCode: 'SP1', expectedTeams: 20),
  Competition(id: 'FD-I1', name: 'Serie A', shortName: 'Serie A', country: 'Italy', type: CompetitionType.domesticTopFlight, sourceCode: 'I1', expectedTeams: 20),
  Competition(id: 'FD-D1', name: 'Bundesliga', shortName: 'Bundesliga', country: 'Germany', type: CompetitionType.domesticTopFlight, sourceCode: 'D1', expectedTeams: 18),
  Competition(id: 'FD-F1', name: 'Ligue 1', shortName: 'Ligue 1', country: 'France', type: CompetitionType.domesticTopFlight, sourceCode: 'F1', expectedTeams: 18),
  Competition(id: 'FD-P1', name: 'Primeira Liga', shortName: 'Liga PT', country: 'Portugal', type: CompetitionType.domesticTopFlight, sourceCode: 'P1', expectedTeams: 18),
  Competition(id: 'FD-N1', name: 'Eredivisie', shortName: 'Eredivisie', country: 'Netherlands', type: CompetitionType.domesticTopFlight, sourceCode: 'N1', expectedTeams: 18),
  Competition(id: 'FD-B1', name: 'Belgian Pro League', shortName: 'Pro League', country: 'Belgium', type: CompetitionType.domesticTopFlight, sourceCode: 'B1', expectedTeams: 16),
  Competition(id: 'FD-SC0', name: 'Scottish Premiership', shortName: 'SPFL', country: 'Scotland', type: CompetitionType.domesticTopFlight, sourceCode: 'SC0', expectedTeams: 12),
  Competition(id: 'FD-G1', name: 'Super League Greece', shortName: 'Super League', country: 'Greece', type: CompetitionType.domesticTopFlight, sourceCode: 'G1', expectedTeams: 14),
];

/// UEFA men's club competitions (match.uefa.com competitionId). Women's / youth
/// competitions have different IDs and are rejected by the whitelist + metadata checks.
const List<Competition> uefaCompetitions = [
  Competition(id: 'UEFA-1', name: 'UEFA Champions League', shortName: 'UCL', country: 'Europe', type: CompetitionType.uefaClub, sourceCode: '1'),
  Competition(id: 'UEFA-14', name: 'UEFA Europa League', shortName: 'UEL', country: 'Europe', type: CompetitionType.uefaClub, sourceCode: '14'),
  Competition(id: 'UEFA-2019', name: 'UEFA Conference League', shortName: 'UECL', country: 'Europe', type: CompetitionType.uefaClub, sourceCode: '2019'),
];

final List<Competition> allCompetitions = [...domesticCompetitions, ...uefaCompetitions];

Competition? competitionById(String id) {
  for (final c in allCompetitions) {
    if (c.id == id) return c;
  }
  return null;
}

Competition? domesticBySourceCode(String code) {
  for (final c in domesticCompetitions) {
    if (c.sourceCode == code) return c;
  }
  return null;
}

Competition? uefaBySourceId(String id) {
  for (final c in uefaCompetitions) {
    if (c.sourceCode == id) return c;
  }
  return null;
}

/// Metadata a UEFA match must carry to be accepted (checked per match).
class UefaRules {
  static const allowedAge = 'ADULT';
  static const allowedSex = 'MALE';
  static const allowedTeamCategory = 'CLUB';
  static const allowedTeamType = 'DOMESTIC_MEN_TEAM_A'; // rejects reserves / youth / women
}
