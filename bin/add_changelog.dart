import 'dart:convert';
import 'package:http/http.dart' as http;

Future<void> main(List<String> args) async {
  if (args.length < 3) {
    print('Usage: dart bin/add_changelog.dart "<date>" "<title>" "<description>"');
    return;
  }

  final date = args[0];
  final title = args[1];
  final description = args[2];
  final timestamp = DateTime.now().millisecondsSinceEpoch;

  final apiKey = 'AIzaSyByJGZFUWTFERkx7lwd5mCGyo87kQGXx-M';
  final url = 'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/changelogs?key=$apiKey';

  final response = await http.post(
    Uri.parse(url),
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode({
      'fields': {
        'date': {'stringValue': date},
        'title': {'stringValue': title},
        'description': {'stringValue': description},
        'timestamp': {'integerValue': timestamp.toString()},
      }
    }),
  );

  if (response.statusCode == 200) {
    print('Changelog successfully added to Firestore!');
  } else {
    print('Failed to add changelog: ${response.body}');
  }
}
