/// Maps club names from other feeds (ESPN fixtures, UEFA) onto the football-data.co.uk
/// names the domestic models are trained on.
library;

const Map<String, String> _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ø': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', 'ß': 'ss', 'š': 's', 'ž': 'z', 'č': 'c', 'ć': 'c', 'ł': 'l',
};

const _filler = {
  'fc', 'cf', 'ac', 'afc', 'sc', 'sk', 'fk', 'club', 'calcio', 'de', 'the', 'kv', 'krc', 'rsc', 'cd', 'ud', 'sv',
  'rc', 'ss', 'as', 'us', 'ogc', 'losc', 'sad', 'cp', 'bc', 'kaa', 'kfc', 'rfc', 'rcd', 'sd', 'ca', 'vfb', 'vfl',
  'tsg', 'fsv', 'bv', 'pfc', 'gs', 'pae', 'gfc', '1', '04', '05', '07', '1846', '1899', '1900', '1907',
  '1909', '1910', 'and', 'football', 'hotspur',
};

/// Lower-case, accent-free, punctuation-free key without club-type words.
String teamKey(String s) {
  var t = s.toLowerCase();
  _accents.forEach((k, v) => t = t.replaceAll(k, v));
  t = t.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  t = t.replaceAll(RegExp(r'\bmanchester\b'), 'man').replaceAll(RegExp(r'\bsaint\b'), 'st');
  final words = t.split(RegExp(r'\s+')).where((w) => w.isNotEmpty && !_filler.contains(w)).toList();
  return words.isEmpty ? t.trim() : words.join(' ');
}

/// Hand-checked spellings that no generic rule can join. Both sides are passed through
/// [teamKey], so write them in plain form. Value = football-data.co.uk name.
const Map<String, String> _aliases = {
  // England
  'Wolverhampton Wanderers': 'Wolves', 'Wolverhampton': 'Wolves', 'Nottingham Forest': "Nott'm Forest",
  "Nott'm Forest": "Nott'm Forest", 'Brighton & Hove Albion': 'Brighton', 'Spurs': 'Tottenham', 'Man Utd': 'Man United',
  'Manchester United': 'Man United', 'Manchester City': 'Man City', 'Sheffield United': 'Sheffield United',
  'Leeds United': 'Leeds', 'West Ham United': 'West Ham', 'Newcastle United': 'Newcastle',
  // Spain
  'Atlético Madrid': 'Ath Madrid', 'Atletico Madrid': 'Ath Madrid', 'Atleti': 'Ath Madrid', 'Athletic Club': 'Ath Bilbao',
  'Athletic Bilbao': 'Ath Bilbao', 'Real Betis': 'Betis', 'Real Sociedad': 'Sociedad', 'Celta Vigo': 'Celta',
  'RC Celta': 'Celta', 'Espanyol': 'Espanol', 'Deportivo Alavés': 'Alaves', 'Alavés': 'Alaves', 'Rayo Vallecano': 'Vallecano',
  'Girona': 'Girona', 'Real Oviedo': 'Oviedo', 'Real Valladolid': 'Valladolid', 'Deportivo La Coruña': 'La Coruna',
  'Deportivo': 'La Coruna', 'Sporting Gijón': 'Sp Gijon', 'Racing Santander': 'Santander', 'UD Las Palmas': 'Las Palmas',
  // Italy
  'Internazionale': 'Inter', 'Inter Milan': 'Inter', 'AC Milan': 'Milan', 'AS Roma': 'Roma', 'Hellas Verona': 'Verona',
  // Germany
  'Bayern Munich': 'Bayern Munich', 'FC Bayern München': 'Bayern Munich', 'Borussia Dortmund': 'Dortmund',
  'Borussia Mönchengladbach': "M'gladbach", "Borussia M'gladbach": "M'gladbach", 'Gladbach': "M'gladbach",
  'Bayer Leverkusen': 'Leverkusen', 'Eintracht Frankfurt': 'Ein Frankfurt', 'Frankfurt': 'Ein Frankfurt',
  'FC Cologne': 'FC Koln', '1. FC Köln': 'FC Koln', 'Köln': 'FC Koln', 'Cologne': 'FC Koln', 'Mainz': 'Mainz',
  'Mainz 05': 'Mainz', 'TSG Hoffenheim': 'Hoffenheim', 'VfB Stuttgart': 'Stuttgart', 'VfL Wolfsburg': 'Wolfsburg',
  'SC Freiburg': 'Freiburg', 'Werder Bremen': 'Werder Bremen', 'Hamburg SV': 'Hamburg', 'Hamburger SV': 'Hamburg',
  'St. Pauli': 'St Pauli', 'FC St. Pauli': 'St Pauli', 'FC Augsburg': 'Augsburg', 'Union Berlin': 'Union Berlin',
  '1. FC Union Berlin': 'Union Berlin', 'FC Heidenheim': 'Heidenheim', '1. FC Heidenheim 1846': 'Heidenheim',
  'SC Paderborn 07': 'Paderborn', 'Paderborn': 'Paderborn', 'Hertha Berlin': 'Hertha', 'Hertha BSC': 'Hertha',
  'Schalke 04': 'Schalke 04', 'FC Schalke 04': 'Schalke 04', 'Fortuna Düsseldorf': 'Fortuna Dusseldorf',
  '1. FC Kaiserslautern': 'Kaiserslautern', 'SV Darmstadt 98': 'Darmstadt', 'Darmstadt 98': 'Darmstadt',
  'Holstein Kiel': 'Holstein Kiel', 'VfL Bochum': 'Bochum', 'RB Leipzig': 'RB Leipzig', 'Leipzig': 'RB Leipzig',
  '1. FC Nürnberg': 'Nurnberg', 'Hannover 96': 'Hannover', 'Karlsruher SC': 'Karlsruhe', 'Elversberg': 'Elversberg',
  'SV Elversberg': 'Elversberg', 'Magdeburg': 'Magdeburg',
  // France
  'Paris Saint-Germain': 'Paris SG', 'PSG': 'Paris SG', 'Paris': 'Paris SG', 'Paris FC': 'Paris FC',
  'Olympique de Marseille': 'Marseille', 'Olympique Lyonnais': 'Lyon', 'AS Monaco': 'Monaco', 'Stade Rennais': 'Rennes',
  'Stade Brestois 29': 'Brest', 'Brest': 'Brest', 'RC Lens': 'Lens', 'LOSC Lille': 'Lille', 'OGC Nice': 'Nice',
  'AS Saint-Étienne': 'St Etienne', 'Saint-Étienne': 'St Etienne', 'Strasbourg': 'Strasbourg',
  'RC Strasbourg Alsace': 'Strasbourg', 'Le Havre AC': 'Le Havre', 'AJ Auxerre': 'Auxerre', 'Angers SCO': 'Angers',
  'Toulouse FC': 'Toulouse', 'FC Nantes': 'Nantes', 'FC Lorient': 'Lorient', 'FC Metz': 'Metz', 'Stade de Reims': 'Reims',
  'Montpellier HSC': 'Montpellier', 'AC Ajaccio': 'Ajaccio', 'Clermont Foot': 'Clermont',
  // Portugal
  'Sporting CP': 'Sp Lisbon', 'Sporting': 'Sp Lisbon', 'Sporting Lisbon': 'Sp Lisbon', 'SL Benfica': 'Benfica',
  'FC Porto': 'Porto', 'SC Braga': 'Sp Braga', 'Braga': 'Sp Braga', 'Sporting Braga': 'Sp Braga',
  'Vitória de Guimarães': 'Guimaraes', 'Vitória SC': 'Guimaraes', 'Vitoria Guimaraes': 'Guimaraes', 'Guimarães': 'Guimaraes',
  'Gil Vicente': 'Gil Vicente', 'Famalicão': 'Famalicao', 'FC Famalicão': 'Famalicao', 'Estoril Praia': 'Estoril',
  'Casa Pia AC': 'Casa Pia', 'Rio Ave FC': 'Rio Ave', 'Moreirense FC': 'Moreirense', 'CD Nacional': 'Nacional',
  'FC Arouca': 'Arouca', 'Estrela da Amadora': 'Estrela', 'CF Estrela da Amadora': 'Estrela', 'AVS': 'AVS',
  'AVS Futebol SAD': 'AVS', 'Santa Clara': 'Santa Clara', 'CD Santa Clara': 'Santa Clara', 'CD Tondela': 'Tondela',
  'FC Alverca': 'Alverca', 'Boavista FC': 'Boavista', 'SC Farense': 'Farense', 'Farense': 'Farense',
  // Netherlands
  'PSV Eindhoven': 'PSV Eindhoven', 'PSV': 'PSV Eindhoven', 'AZ Alkmaar': 'AZ Alkmaar', 'AZ': 'AZ Alkmaar',
  'Feyenoord Rotterdam': 'Feyenoord', 'FC Twente': 'Twente', 'FC Utrecht': 'Utrecht', 'FC Groningen': 'Groningen',
  'sc Heerenveen': 'Heerenveen', 'SC Heerenveen': 'Heerenveen', 'Go Ahead Eagles': 'Go Ahead Eagles',
  'NEC Nijmegen': 'Nijmegen', 'NEC': 'Nijmegen', 'N.E.C.': 'Nijmegen', 'Sparta Rotterdam': 'Sparta Rotterdam',
  'Fortuna Sittard': 'For Sittard', 'PEC Zwolle': 'Zwolle', 'Heracles Almelo': 'Heracles', 'Heracles': 'Heracles',
  'NAC Breda': 'NAC Breda', 'FC Volendam': 'Volendam', 'Excelsior': 'Excelsior', 'Excelsior Rotterdam': 'Excelsior',
  'Telstar': 'Telstar', 'Willem II': 'Willem II', 'RKC Waalwijk': 'Waalwijk', 'Almere City FC': 'Almere City',
  'Almere City': 'Almere City', 'FC Emmen': 'Emmen', 'Vitesse': 'Vitesse',
  // Belgium
  'Club Brugge': 'Club Brugge', 'Club Brugge KV': 'Club Brugge', 'Club Bruges': 'Club Brugge', 'Anderlecht': 'Anderlecht',
  'RSC Anderlecht': 'Anderlecht', 'Union St.-Gilloise': 'St. Gilloise', 'Union Saint-Gilloise': 'St. Gilloise',
  'Royale Union Saint-Gilloise': 'St. Gilloise', 'Union SG': 'St. Gilloise', 'Royal Antwerp': 'Antwerp',
  'Antwerp': 'Antwerp', 'KRC Genk': 'Genk', 'Racing Genk': 'Genk', 'KAA Gent': 'Gent', 'Standard Liège': 'Standard',
  'Standard Liege': 'Standard', 'Cercle Brugge': 'Cercle Brugge', 'Cercle Brugge KSV': 'Cercle Brugge',
  'KV Mechelen': 'Mechelen', 'Mechelen': 'Mechelen', 'Westerlo': 'Westerlo', 'KVC Westerlo': 'Westerlo',
  'Oud-Heverlee Leuven': 'Oud-Heverlee Leuven', 'OH Leuven': 'Oud-Heverlee Leuven', 'Sint-Truiden': 'St Truiden',
  'Sint-Truidense VV': 'St Truiden', 'STVV': 'St Truiden', 'Charleroi': 'Charleroi', 'Sporting Charleroi': 'Charleroi',
  'RAAL La Louvière': 'RAAL La Louviere', 'La Louvière': 'RAAL La Louviere', 'Zulte Waregem': 'Waregem',
  'SV Zulte Waregem': 'Waregem', 'FCV Dender EH': 'Dender', 'Dender': 'Dender', 'KV Kortrijk': 'Kortrijk',
  'Beerschot': 'Beerschot VA', 'Beerschot VA': 'Beerschot VA', 'KAS Eupen': 'Eupen', 'RWD Molenbeek': 'RWD Molenbeek',
  'B. Dortmund': 'Dortmund', 'Bayern München': 'Bayern Munich', 'Aris T.': 'Aris', 'Asteras Tripoli': 'Asteras Tripolis',
  'Waasland-Beveren': 'Beveren', 'Royal Charleroi SC': 'Charleroi', 'Sint-Truidense': 'St Truiden', 'Zulte-Waregem': 'Waregem',
  'ADO Den Haag': 'Den Haag', 'SC Cambuur': 'Cambuur', 'Ajax Amsterdam': 'Ajax', 'C.D. Nacional': 'Nacional',
  'Vitória de Guimaraes': 'Guimaraes', 'Académico de Viseu': 'Academico Viseu', 'Academico de Viseu': 'Academico Viseu',
  // Scotland
  'Celtic': 'Celtic', 'Rangers': 'Rangers', 'Heart of Midlothian': 'Hearts', 'Hearts': 'Hearts', 'Hibernian': 'Hibernian',
  'Aberdeen': 'Aberdeen', 'Dundee United': 'Dundee United', 'Dundee': 'Dundee', 'Motherwell': 'Motherwell',
  'Kilmarnock': 'Kilmarnock', 'St. Mirren': 'St Mirren', 'St Mirren': 'St Mirren', 'St. Johnstone': 'St Johnstone',
  'Livingston': 'Livingston', 'Falkirk': 'Falkirk', 'Ross County': 'Ross County',
  // Greece
  'Olympiacos': 'Olympiakos', 'Olympiacos Piraeus': 'Olympiakos', 'Olympiakos': 'Olympiakos',
  'Panathinaikos': 'Panathinaikos', 'PAOK Salonika': 'PAOK', 'PAOK Thessaloniki': 'PAOK', 'PAOK': 'PAOK',
  'AEK Athens': 'AEK', 'AEK': 'AEK', 'Aris Thessaloniki': 'Aris', 'Aris': 'Aris', 'OFI Crete': 'OFI Crete', 'OFI': 'OFI Crete',
  'Asteras Tripolis': 'Asteras Tripolis', 'Asteras Aktor': 'Asteras Tripolis', 'Atromitos': 'Atromitos',
  'Panetolikos': 'Panetolikos', 'Volos NFC': 'Volos NFC', 'Volos': 'Volos NFC', 'Levadiakos': 'Levadeiakos',
  'Lamia': 'Lamia', 'PAS Lamia': 'Lamia', 'Panserraikos': 'Panserraikos', 'AE Kifisia': 'Kifisia',
  'Athens Kallithea': 'Athens Kallithea', 'AEL': 'Larisa', 'AEL Larissa': 'Larisa', 'Larissa': 'Larisa',
};

/// Bigram (Dice) similarity of two keys, 0..1.
double _dice(String a, String b) {
  a = a.replaceAll(' ', '');
  b = b.replaceAll(' ', '');
  if (a.length < 2 || b.length < 2) return a == b ? 1 : 0;
  final ba = <String, int>{};
  for (var i = 0; i < a.length - 1; i++) {
    final g = a.substring(i, i + 2);
    ba[g] = (ba[g] ?? 0) + 1;
  }
  var inter = 0;
  for (var i = 0; i < b.length - 1; i++) {
    final g = b.substring(i, i + 2);
    final n = ba[g] ?? 0;
    if (n > 0) {
      inter++;
      ba[g] = n - 1;
    }
  }
  return 2 * inter / (a.length - 1 + b.length - 1);
}

/// Resolves an outside name to one of [known] (football-data names of ONE league).
/// Returns null when nothing matches confidently (e.g. a newly promoted club with no
/// history) – the caller then keeps the outside name and the model uses a prior rating.
class TeamMatcher {
  final Map<String, String> _byKey = {};
  final List<String> known;
  static final Map<String, String> _aliasByKey = {for (final e in _aliases.entries) teamKey(e.key): e.value};

  TeamMatcher(Iterable<String> names) : known = names.toSet().toList() {
    for (final n in known) {
      _byKey.putIfAbsent(teamKey(n), () => n);
    }
  }

  String? resolve(String name) {
    if (known.contains(name)) return name;
    final k = teamKey(name);
    // hand-checked aliases first ('Paris' = Paris SG, not Paris FC)
    final alias = _aliases[name] ?? _aliasByKey[k];
    if (alias != null) {
      if (known.contains(alias)) return alias;
      final viaKey = _byKey[teamKey(alias)];
      if (viaKey != null) return viaKey;
    }
    final direct = _byKey[k];
    if (direct != null) return direct;
    // one key's words contained in the other's ("sp braga" / "braga")
    final kw = k.split(' ').toSet();
    final contained = <String>[];
    _byKey.forEach((kk, n) {
      final w = kk.split(' ').toSet();
      if (w.containsAll(kw) || kw.containsAll(w)) contained.add(n);
    });
    if (contained.length == 1) return contained.first;
    // fuzzy, only when clearly better than the runner-up
    var best = 0.0, second = 0.0;
    String? bestName;
    _byKey.forEach((kk, n) {
      final s = _dice(k, kk);
      if (s > best) {
        second = best;
        best = s;
        bestName = n;
      } else if (s > second) {
        second = s;
      }
    });
    if (best >= 0.72 && best - second >= 0.12) return bestName;
    return null;
  }
}
