import '../models/court_model.dart';
import '../models/session_model.dart';

class CourtMatcher {
  /// Known aliases / abbreviations for common courts and venues
  static final Map<String, List<String>> _knownAliases = {
    'heartbeat-bedok': ['bedok', 'heartbeat', 'heartbeat@bedok', 'bedok cc', 'heartbeat bedok'],
    'ocbc-arena': ['ocbc', 'ocbc arena', 'kallang ocbc', 'sports hub ocbc', 'ocbc hall'],
    'oth-tampines': ['oth', 'tampines', 'our tampines hub', 'tampines hub', 'our tampines'],
    'pasir-ris-sc': ['pasir ris', 'pasir ris sports centre', 'pasir ris cc', 'pasir ris hall'],
  };

  /// Normalizes a string for comparison by lowercasing and stripping special characters
  static String normalize(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[@\-_,.:;\/\\()\[\]]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Calculates a match score between 0.0 and 1.0 between a query and a court
  static double scoreMatch(String query, CourtModel court) {
    if (query.trim().isEmpty) return 0.0;

    final normQuery = normalize(query);
    final normName = normalize(court.name);
    final normLoc = normalize(court.location);
    final normId = normalize(court.id);

    // Exact full matches
    if (normQuery == normName || normQuery == normId) return 1.0;
    if (normName.contains(normQuery) && normQuery.length >= 3) return 0.95;
    if (normQuery.contains(normName) && normName.length >= 3) return 0.95;

    // Check known aliases for this court ID or name
    final aliases = _knownAliases[court.id.toLowerCase()] ?? [];
    for (final alias in aliases) {
      final normAlias = normalize(alias);
      if (normQuery == normAlias) return 0.95;
      if (normQuery.contains(normAlias) && normAlias.length >= 3) return 0.90;
      if (normAlias.contains(normQuery) && normQuery.length >= 3) return 0.90;
    }

    // Check location match
    if (normLoc.contains(normQuery) && normQuery.length >= 4) return 0.85;
    if (normQuery.contains(normLoc) && normLoc.length >= 4) return 0.85;

    // Token / Word overlap
    final queryTokens = normQuery.split(' ').where((t) => t.length > 1).toSet();
    final nameTokens = normName.split(' ').where((t) => t.length > 1).toSet();
    final locTokens = normLoc.split(' ').where((t) => t.length > 1).toSet();
    final allCourtTokens = {...nameTokens, ...locTokens, court.id.toLowerCase()};

    if (queryTokens.isEmpty || allCourtTokens.isEmpty) return 0.0;

    int intersectionCount = 0;
    for (final token in queryTokens) {
      if (allCourtTokens.contains(token)) {
        intersectionCount++;
      } else {
        // Partial substring token match
        for (final cToken in allCourtTokens) {
          if (cToken.length >= 4 && token.length >= 4) {
            if (cToken.contains(token) || token.contains(cToken)) {
              intersectionCount++;
              break;
            }
          }
        }
      }
    }

    final double tokenScore = (intersectionCount * 2.0) / (queryTokens.length + nameTokens.length);
    return tokenScore.clamp(0.0, 0.80);
  }

  /// Finds the single best matching court for a given text query (e.g. session location or raw line)
  static CourtModel? findBestMatch(
    String query,
    List<CourtModel> courts, {
    String? sport,
    double minThreshold = 0.50,
  }) {
    if (courts.isEmpty || query.trim().isEmpty) return null;

    final candidateCourts = sport != null && sport.isNotEmpty
        ? courts.where((c) => c.sport.toLowerCase() == sport.toLowerCase()).toList()
        : courts;

    final listToSearch = candidateCourts.isNotEmpty ? candidateCourts : courts;

    CourtModel? bestCourt;
    double highestScore = 0.0;

    for (final court in listToSearch) {
      final score = scoreMatch(query, court);
      if (score > highestScore && score >= minThreshold) {
        highestScore = score;
        bestCourt = court;
      }
    }

    return bestCourt;
  }

  /// Checks if a session's venue is recognized and linked to a registered court
  static bool isCourtLinked(BadmintonSession session, List<CourtModel> courts) {
    if (courts.isEmpty) return false;
    final match = findBestMatch('${session.location} ${session.court}', courts, minThreshold: 0.65);
    return match != null;
  }

  /// Returns a ranked list of suggested courts for a query or session
  static List<CourtModel> suggestCourts(
    String query,
    List<CourtModel> courts, {
    String? sport,
    int limit = 4,
    double minThreshold = 0.35,
  }) {
    if (courts.isEmpty) return [];

    final scored = <MapEntry<CourtModel, double>>[];

    for (final court in courts) {
      // Bonus if sport matches
      double score = scoreMatch(query, court);
      if (sport != null && sport.isNotEmpty && court.sport.toLowerCase() == sport.toLowerCase()) {
        score += 0.05;
      }
      if (score >= minThreshold) {
        scored.add(MapEntry(court, score));
      }
    }

    scored.sort((a, b) => b.value.compareTo(a.value));
    return scored.map((e) => e.key).take(limit).toList();
  }
}
