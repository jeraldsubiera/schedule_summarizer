import 'package:flutter_test/flutter_test.dart';
import 'package:shuttle_summary/services/ollama_service.dart';

void main() {
  group('OllamaService', () {
    test('buildChatRequest includes the expected model and user message', () {
      final service = OllamaService(
        baseUrl: 'http://localhost:11434',
        defaultModel: 'qwen2.5:14b',
      );

      final request = service.buildChatRequest('hello there');

      expect(request['model'], 'qwen2.5:14b');
      expect(request['stream'], isFalse);
      expect(request['messages'], isA<List>());
      expect(request['messages'][0]['role'], 'user');
      expect(request['messages'][0]['content'], 'hello there');
    });

    test('buildSummaryPrompt includes the schedule and summary instructions', () {
      final service = OllamaService();
      final prompt = service.buildSummaryPrompt('2026-08-21, 7:00 PM, ABC Court\n1.Alice');

      expect(prompt, contains('Summarize this badminton schedule'));
      expect(prompt, contains('2026-08-21'));
      expect(prompt, contains('Alice'));
    });
  });
}
