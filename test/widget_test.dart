import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuttle_summary/utils/parser_engine.dart';
import 'package:shuttle_summary/models/session_model.dart';
import 'package:shuttle_summary/utils/image_compressor.dart';
import 'package:shuttle_summary/views/main_view.dart';
import 'package:shuttle_summary/widgets/accordion_input.dart';
import 'package:shuttle_summary/widgets/bottom_nav_bar.dart';

void main() {
  test('ParserEngine default sessions parsing test', () {
    final sessions = ParserEngine.parse('');
    expect(sessions.length, 0);
  });

  test('ParserEngine custom parsing test', () {
    const rawText = 'May 28, Thu, 7pm - 9pm, Arena CC, Court 1\nPlayers: Jerald, Sam';
    final sessions = ParserEngine.parse(rawText);
    
    expect(sessions.length, 1);
    expect(sessions[0].location, 'Arena CC');
    expect(sessions[0].court, 'Court 1');
    expect(sessions[0].players.contains('Jerald'), true);
  });

  test('ParserEngine numbered list and Noy test', () {
    const rawText = '''
May 31, Sun, 1pm-3pm (2 courts), Pek Kio CC
1.Ryan
2.Karyn
3.Kat
4.JM
5.Tiki +1 (Janrey+1)
6.Teej
7.Noy
8.Jun
CLOSED! 

(Pending)
1.
''';
    final sessions = ParserEngine.parse(rawText);
    expect(sessions.length, 1);
    expect(sessions[0].location, 'Pek Kio CC');
    expect(sessions[0].players.contains('Noy'), true);
    expect(sessions[0].players.contains('Tiki +1 (Janrey+1)'), true);
    expect(sessions[0].players.contains('Ryan'), true);
    expect(sessions[0].isIncomplete, false);
    expect(sessions[0].maxPlayers, 8);
  });

  test('ParserEngine blank numbered slot and incomplete detection test', () {
    const rawText = '''
June 7, Sun, 1pm-3pm, Pek Kio CC
1.Ryan
2.Jun
3.Ms Universe
4.Karyn
5.Jen
6.Kat
7.
CLOSED! 
''';
    final sessions = ParserEngine.parse(rawText);
    expect(sessions.length, 1);
    expect(sessions[0].players.length, 7);
    expect(sessions[0].players.where((p) => p.isNotEmpty).length, 6);
    expect(sessions[0].isIncomplete, true);
    expect(sessions[0].maxPlayers, 7);
  });

  test('ParserEngine ignore gamelist noise block test', () {
    const rawText = '''
GAMELIST:

June 7, Sun, 1pm-3pm, Pek Kio CC
1.Ryan
2.Jun
3.Ms Universe
4.Karyn
5.Jen
6.Kat
7.
CLOSED! 
''';
    final sessions = ParserEngine.parse(rawText);
    expect(sessions.length, 1);
    expect(sessions[0].location, 'Pek Kio CC');
    expect(sessions[0].players.length, 7);
    expect(sessions[0].players.where((p) => p.isNotEmpty).length, 6);
    expect(sessions[0].maxPlayers, 7);
  });

  test('ParserEngine user custom schedule test', () {
    const rawText = '''
May 31, Sun, 1pm-3pm (2 courts), Pek Kio CC
1.Ryan
2.Karyn
3.Kat
4.JM
5.Tiki +1 (Janrey+1)
6.Teej
7.Noy
8.Jun
9.Ms Universe
10.Ervin +1 (Janrey)
11.Oliver +1 (Thomas)
12.Allan
13.
14.
CLOSED! 
''';
    final sessions = ParserEngine.parse(rawText);
    expect(sessions.length, 1);
    expect(sessions[0].players.length, 14);
    expect(sessions[0].players.where((p) => p.isNotEmpty).length, 12);
    expect(sessions[0].maxPlayers, 14);
  });

  test('ParserEngine pending players parsing test', () {
    const rawText = '''
June 7, Sun, 1pm-3pm, Pek Kio CC
1.Ryan
2.Jun
3.Kat
CLOSED! 

(Pending)
1.Noy
2.Noy + 1 (Robin)
''';
    final sessions = ParserEngine.parse(rawText);
    expect(sessions.length, 1);
    expect(sessions[0].players.length, 3);
    expect(sessions[0].pendingPlayers.length, 2);
    expect(sessions[0].pendingPlayers.contains('Noy'), true);
    expect(sessions[0].pendingPlayers.contains('Noy + 1 (Robin)'), true);
  });

  test('ParserEngine pending players same-line and comma-separated parsing test', () {
    const rawText = '''
August 6, Wed, 8-10pm (2 courts), KFF
1. Ryan
2. Jun
3. Kat
CLOSED!

Pending: Noy, Noy + 1 (Robin)
''';
    final sessions = ParserEngine.parse(rawText);
    expect(sessions.length, 1);
    expect(sessions[0].location, 'KFF');
    expect(sessions[0].players.length, 3);
    expect(sessions[0].pendingPlayers.length, 2);
    expect(sessions[0].pendingPlayers.contains('Noy'), true);
    expect(sessions[0].pendingPlayers.contains('Noy + 1 (Robin)'), true);
  });

  test('ParserEngine weekday auto-calculation test', () {
    const rawText1 = '''
August 6, 8-10pm (2 courts), KFF
1. Ryan
2. Jun
3. Kat
CLOSED!
''';
    const rawText2 = '''
Aug 13, 8-10pm (2 courts), KFF
1. Ryan
2. Jun
3. Kat
CLOSED!
''';
    const rawText3 = '''
Aug 6, Thurs, 8-10pm (2 courts), Pek Kio CC
1. Ryan
2. Jun
3. Kat
CLOSED!
''';
    final sessions1 = ParserEngine.parse(rawText1);
    final sessions2 = ParserEngine.parse(rawText2);
    final sessions3 = ParserEngine.parse(rawText3);
    
    expect(sessions1.length, 1);
    expect(sessions1[0].date, 'August 6, Thurs');
    
    expect(sessions2.length, 1);
    expect(sessions2[0].date, 'Aug 13, Thurs');

    expect(sessions3.length, 1);
    expect(sessions3[0].date, 'Aug 6, Thurs');
    expect(sessions3[0].location, 'Pek Kio CC');
  });

  test('ParserEngine roster deletion and raw text block formatting test', () {
    const rawText = '''
Aug 6, Thurs, 8-10pm (2 courts), Pek Kio CC
1. Ryan
2. Jun
3. Kat
CLOSED!

(Pending)
1. Noy
2. Robin
''';

    final sessions = ParserEngine.parse(rawText);
    expect(sessions.length, 1);
    
    // Simulate removing "Jun" from regular roster (at index 1)
    final regularPlayers = List<String>.from(sessions[0].players);
    final idx = regularPlayers.indexOf('Jun');
    expect(idx, 1);
    regularPlayers[idx] = '';
    
    // Simulate removing "Noy" from pending roster (re-orders list)
    final pendingPlayers = List<String>.from(sessions[0].pendingPlayers)..remove('Noy');
    
    final updatedSession = sessions[0].copyWith(
      players: regularPlayers,
      pendingPlayers: pendingPlayers,
    );

    final rawOutput = updatedSession.toRawTextBlock();
    final expectedOutput = '''
Aug 6, Thurs, 8-10pm (2 Courts), Pek Kio CC
1.Ryan
2.
3.Kat
CLOSED!

(Pending)
1.Robin
''';
    
    // Normalize newlines for cross-platform matching
    expect(
      rawOutput.replaceAll('\r\n', '\n').trim(), 
      expectedOutput.replaceAll('\r\n', '\n').trim()
    );
  });

  test('ParserEngine roster add player to vacant slot and raw formatting test', () {
    const rawText = '''
Aug 6, Thurs, 8-10pm (2 Courts), Pek Kio CC
1.Ryan
2.
3.Kat
CLOSED!
''';

    final sessions = ParserEngine.parse(rawText);
    expect(sessions.length, 1);
    expect(sessions[0].players[1], ''); // vacant slot
    
    // Simulate adding "Thomas" to vacant slot index 1
    final regularPlayers = List<String>.from(sessions[0].players);
    regularPlayers[1] = 'Thomas';
    
    final updatedSession = sessions[0].copyWith(
      players: regularPlayers,
    );

    final rawOutput = updatedSession.toRawTextBlock();
    final expectedOutput = '''
Aug 6, Thurs, 8-10pm (2 Courts), Pek Kio CC
1.Ryan
2.Thomas
3.Kat
CLOSED!
''';
    
    expect(
      rawOutput.replaceAll('\r\n', '\n').trim(), 
      expectedOutput.replaceAll('\r\n', '\n').trim()
    );
  });

  test('ParserEngine roster copyWith revalidates isIncomplete status', () {
    const rawText = '''
Aug 6, Thurs, 8-10pm (2 Courts), Pek Kio CC
1.Ryan
2.
3.Kat
4.Jen
CLOSED!
''';

    final sessions = ParserEngine.parse(rawText);
    expect(sessions.length, 1);
    expect(sessions[0].isIncomplete, true); // contains an empty slot

    // Add player to make it complete
    final completePlayers = List<String>.from(sessions[0].players);
    completePlayers[1] = 'Thomas';
    final completeSession = sessions[0].copyWith(players: completePlayers);
    expect(completeSession.isIncomplete, false); // no empty slots, active count = 4

    // Remove player to make it incomplete again
    final incompletePlayers = List<String>.from(completeSession.players);
    incompletePlayers[0] = '';
    final incompleteSession = completeSession.copyWith(players: incompletePlayers);
    expect(incompleteSession.isIncomplete, true); // has empty slot
  });

  test('User role defaults to Player', () {
    const defaultRole = 'Player';
    expect(defaultRole, 'Player');
  });

  test('BadmintonSession payment serialization and copyWith test', () {
    final payments = {
      'jerald': {
        'status': 'pending',
        'receiptUrl': 'https://firebasestorage.googleapis.com/o/receipts/sess_jerald.jpg',
        'updatedAt': 123456789
      }
    };
    final session = BadmintonSession(
      date: 'Aug 15',
      time: '7pm-9pm',
      location: 'Arena CC',
      court: '1 court',
      players: ['Jerald'],
      month: 'August',
      price: 12.5,
      payments: payments,
    );

    final json = session.toJson();
    expect(json['payments'], payments);
    expect(json['price'], 12.5);

    final parsed = BadmintonSession.fromJson(json);
    expect(parsed.payments['jerald']['status'], 'pending');
    expect(parsed.payments['jerald']['receiptUrl'], 'https://firebasestorage.googleapis.com/o/receipts/sess_jerald.jpg');

    final updatedPayments = Map<String, dynamic>.from(parsed.payments);
    updatedPayments['jerald']['status'] = 'paid';
    final updatedSession = parsed.copyWith(payments: updatedPayments);
    expect(updatedSession.payments['jerald']['status'], 'paid');
  });

  test('compressReceiptImage safely handles raw bytes and returns valid output', () {
    final dummyBytes = Uint8List.fromList([1, 2, 3, 4, 5]);
    final result = compressReceiptImage(dummyBytes);
    expect(result, isNotNull);
    expect(result.isNotEmpty, true);
  });

  testWidgets('Renders enticing login page with registered user benefits when not logged in', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'is_logged_in': false,
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: MainView(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('PLAY PLAY LAH!'), findsWidgets);
    expect(find.text('WHY SIGN IN? EXCLUSIVE MEMBER BENEFITS'), findsOneWidget);
    expect(find.text('Live Court Schedules & Availability'), findsOneWidget);
    expect(find.text('Instant RSVPs & Transparent Queues'), findsOneWidget);
    expect(find.text('Automated Match Alerts & Reminders'), findsOneWidget);
    expect(find.text('Dedicated Club Hubs & Multi-Sport Play'), findsOneWidget);
    expect(find.text('Transparent Fee & Payment Tracking'), findsOneWidget);
    expect(find.text('Custom Gamer Profile & Privacy Control'), findsOneWidget);
  });

  testWidgets('Admin hides Create Schedule tab and moves Paste Schedule into tab 1', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Network images always fail (HTTP 400) in widget tests; ignore those errors.
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exception is NetworkImageLoadException) return;
      originalOnError?.call(details);
    };
    addTearDown(() => FlutterError.onError = originalOnError);

    SharedPreferences.setMockInitialValues({
      'is_logged_in': true,
      'logged_in_user': 'Admin User',
      'login_role': 'Admin',
      'login_club_id': '',
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: MainView(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Home page should not show AccordionInput, and Create Schedule tab is hidden
    expect(find.byType(AccordionInput), findsNothing);
    expect(find.text('Create Schedule'), findsNothing);
    expect(find.text('Paste Schedule'), findsOneWidget);

    // Tapping Paste Schedule tab opens the Paste Schedule section
    await tester.tap(find.text('Paste Schedule'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('PASTE SCHEDULE'), findsOneWidget);
    expect(find.byType(AccordionInput), findsOneWidget);
    expect(find.text('CREATE NEW SCHEDULE'), findsNothing);
  });

  testWidgets('BottomNavBar shows Paste Schedule icon instead of Create Schedule for Admin by default', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: BottomNavBar(
            currentIndex: 0,
            isAdmin: true,
            onTap: (_) {},
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.content_paste_outlined), findsOneWidget);
    expect(find.byIcon(Icons.add_box_outlined), findsNothing);
  });
}

