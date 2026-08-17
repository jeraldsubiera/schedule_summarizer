import 'package:flutter_test/flutter_test.dart';
import 'package:shuttle_summary/models/court_model.dart';
import 'package:shuttle_summary/models/session_model.dart';
import 'package:shuttle_summary/utils/court_matcher.dart';
import 'package:shuttle_summary/utils/parser_engine.dart';

void main() {
  group('CourtModel Tests', () {
    test('Constructs correctly with defaults and maps to/from Firestore doc', () {
      final court = CourtModel(
        id: 'court-1',
        name: 'Heartbeat @ Bedok',
        location: 'Bedok North Street 1',
        sport: 'Badminton',
        isAvailable: true,
        availableSlots: ['Court 1', 'Court 2', 'Court 3'],
        imageUrl: 'https://example.com/bedok.jpg',
      );

      final fields = court.toFirestoreFields();
      expect(fields['name']['stringValue'], 'Heartbeat @ Bedok');
      expect(fields['sport']['stringValue'], 'Badminton');
      expect(fields['is_available']['booleanValue'], true);

      final doc = {
        'name': 'projects/project-que-bf45e/databases/(default)/documents/courts/court-1',
        'fields': fields,
      };

      final reconstructed = CourtModel.fromFirestoreDoc(doc);
      expect(reconstructed.id, 'court-1');
      expect(reconstructed.name, 'Heartbeat @ Bedok');
      expect(reconstructed.sport, 'Badminton');
      expect(reconstructed.isAvailable, true);
      expect(reconstructed.availableSlots, ['Court 1', 'Court 2', 'Court 3']);
      expect(reconstructed.imageUrl, 'https://example.com/bedok.jpg');
    });

    test('toJson and fromJson work with list encoding', () {
      final List<CourtModel> courts = [
        CourtModel(id: 'c1', name: 'OCBC Arena', location: 'Stadium', sport: 'Badminton'),
        CourtModel(id: 'c2', name: 'Tampines Hub', location: 'Tampines', sport: 'Pickleball'),
      ];

      final jsonStr = CourtModel.encodeList(courts);
      final decoded = CourtModel.decodeList(jsonStr);

      expect(decoded.length, 2);
      expect(decoded[0].name, 'OCBC Arena');
      expect(decoded[0].sport, 'Badminton');
      expect(decoded[1].name, 'Tampines Hub');
      expect(decoded[1].sport, 'Pickleball');
    });
  });

  group('CourtMatcher Tests', () {
    final registeredCourts = [
      CourtModel(
        id: 'heartbeat-bedok',
        name: 'Heartbeat @ Bedok',
        location: '11 Bedok North Street 1, Level 4',
        sport: 'Badminton',
        availableSlots: ['Court 1', 'Court 2'],
      ),
      CourtModel(
        id: 'ocbc-arena',
        name: 'OCBC Arena',
        location: '5 Stadium Drive',
        sport: 'Badminton',
        availableSlots: ['Hall 1 Court 1', 'Hall 2 Court 3'],
      ),
      CourtModel(
        id: 'oth-tampines',
        name: 'Our Tampines Hub (OTH)',
        location: '1 Tampines Walk, Level 3',
        sport: 'Badminton',
        availableSlots: ['Court 1', 'Court 2', 'Court 3'],
      ),
      CourtModel(
        id: 'pasir-ris-sc',
        name: 'Pasir Ris Sports Centre',
        location: '120 Pasir Ris Central',
        sport: 'Badminton',
        availableSlots: ['Court 1', 'Court 2'],
      ),
      CourtModel(
        id: 'pickleball-court-1',
        name: 'Jurong East Pickleball Arena',
        location: 'Jurong East',
        sport: 'Pickleball',
      ),
    ];

    test('Matches known aliases: Bedok -> Heartbeat @ Bedok', () {
      final match = CourtMatcher.findBestMatch('Bedok Sports Hall Court 3', registeredCourts, sport: 'Badminton');
      expect(match, isNotNull);
      expect(match!.name, 'Heartbeat @ Bedok');
    });

    test('Matches known aliases: OTH / Tampines -> Our Tampines Hub (OTH)', () {
      final match1 = CourtMatcher.findBestMatch('OTH Tampines Hub', registeredCourts, sport: 'Badminton');
      expect(match1, isNotNull);
      expect(match1!.name, 'Our Tampines Hub (OTH)');

      final match2 = CourtMatcher.findBestMatch('Tampines CC', registeredCourts, sport: 'Badminton');
      expect(match2, isNotNull);
      expect(match2!.name, 'Our Tampines Hub (OTH)');
    });

    test('Matches OCBC Arena', () {
      final match = CourtMatcher.findBestMatch('OCBC Hall 1', registeredCourts, sport: 'Badminton');
      expect(match, isNotNull);
      expect(match!.name, 'OCBC Arena');
    });

    test('Filters by sport when specified', () {
      final match = CourtMatcher.findBestMatch('Jurong Arena', registeredCourts, sport: 'Pickleball');
      expect(match, isNotNull);
      expect(match!.name, 'Jurong East Pickleball Arena');
    });

    test('Validates linked vs unlinked court sessions', () {
      final linkedSession = BadmintonSession(
        date: 'Aug 20, Sun',
        time: '2pm - 5pm',
        location: 'Heartbeat @ Bedok',
        court: 'Court 1',
        players: ['', '', '', ''],
        month: 'AUG',
      );
      expect(CourtMatcher.isCourtLinked(linkedSession, registeredCourts), isTrue);

      final unlinkedSession = BadmintonSession(
        date: 'Aug 20, Sun',
        time: '2pm - 5pm',
        location: 'Unknown Secret Court 99',
        court: 'Court 1',
        players: ['', '', '', ''],
        month: 'AUG',
      );
      expect(CourtMatcher.isCourtLinked(unlinkedSession, registeredCourts), isFalse);
    });
  });

  group('BadmintonSession & ParserEngine Sport Category Tests', () {
    test('BadmintonSession defaults sport to Badminton', () {
      final session = BadmintonSession(
        date: 'Aug 20, Sun',
        time: '2pm - 5pm',
        location: 'Heartbeat @ Bedok',
        court: 'Court 1',
        players: ['', ''],
        month: 'AUG',
      );
      expect(session.sport, 'Badminton');
      expect(session.toJson()['sport'], 'Badminton');

      final deserialized = BadmintonSession.fromJson(session.toJson());
      expect(deserialized.sport, 'Badminton');
    });

    test('BadmintonSession supports custom sport and copyWith', () {
      final session = BadmintonSession(
        date: 'Aug 20, Sun',
        time: '2pm - 5pm',
        location: 'Jurong Pickleball Arena',
        court: 'Court 1',
        players: ['', ''],
        month: 'AUG',
        sport: 'Pickleball',
      );
      expect(session.sport, 'Pickleball');

      final updated = session.copyWith(sport: 'Tennis');
      expect(updated.sport, 'Tennis');
      expect(updated.toJson()['sport'], 'Tennis');
    });

    test('ParserEngine parses schedule blocks with specified sport', () {
      const scheduleText = '''
Aug 25, Sun
2pm - 5pm
OCBC Arena Court 1
1. Alice
2. Bob
3. Charlie
4. 
''';

      final sessions = ParserEngine.parse(scheduleText, sport: 'Badminton');
      expect(sessions.length, 1);
      expect(sessions[0].sport, 'Badminton');
      expect(sessions[0].date, 'Aug 25, Sun');
      expect(sessions[0].players.where((p) => p.isNotEmpty).length, 3);

      final pickleballSessions = ParserEngine.parse(scheduleText, sport: 'Pickleball');
      expect(pickleballSessions.length, 1);
      expect(pickleballSessions[0].sport, 'Pickleball');
    });
  });
}
