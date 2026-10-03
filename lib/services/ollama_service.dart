import 'dart:convert';

import 'package:http/http.dart' as http;

class OllamaException implements Exception {
  const OllamaException(this.message);

  final String message;

  @override
  String toString() => 'OllamaException: $message';
}

class OllamaService {
  OllamaService({
    this.baseUrl = 'http://localhost:11434',
    this.defaultModel = 'qwen2.5:14b',
  });

  final String baseUrl;
  final String defaultModel;

  Uri get chatUri => Uri.parse('$baseUrl/api/chat');

  String buildSummaryPrompt(String rawScheduleText) {
    return '''
Summarize this badminton schedule for club members in a polite, concise way.

Requirements:
- Keep it brief but informative.
- List the main sessions by date and time.
- Highlight any incomplete or thin rosters when obvious.
- Note any locations or courts that stand out.
- Do not invent players or sessions that are not present.
- Output plain English, not JSON.

Schedule text:
$rawScheduleText
''';
  }

  Map<String, dynamic> buildChatRequest(
    String prompt, {
    String? model,
    List<Map<String, String>>? messages,
    double? temperature,
  }) {
    final resolvedModel = (model ?? defaultModel).trim();
    final finalMessages = messages ?? [
      {'role': 'user', 'content': prompt},
    ];

    return {
      'model': resolvedModel,
      'stream': false,
      'messages': finalMessages,
      if (temperature != null) 'options': {'temperature': temperature},
    };
  }

  Future<String> complete({
    required String prompt,
    String? model,
    List<Map<String, String>>? messages,
    double? temperature,
  }) async {
    final request = buildChatRequest(
      prompt,
      model: model,
      messages: messages,
      temperature: temperature,
    );

    final response = await http.post(
      chatUri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(request),
    );

    if (response.statusCode != 200) {
      throw OllamaException(
        'Ollama request failed: ${response.statusCode} ${response.body}',
      );
    }

    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final choices = payload['message'];
    if (choices == null) {
      throw OllamaException('Ollama response missing message payload');
    }

    final content = choices['content'];
    if (content is! String || content.trim().isEmpty) {
      throw OllamaException('Ollama response content was empty');
    }

    return content;
  }

  Future<List<String>> listModels() async {
    final response = await http.get(Uri.parse('$baseUrl/api/tags'));

    if (response.statusCode != 200) {
      throw OllamaException(
        'Failed to load Ollama models: ${response.statusCode} ${response.body}',
      );
    }

    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final models = payload['models'] as List<dynamic>? ?? const [];
    return models
        .map((model) => (model as Map<String, dynamic>)['name'] as String?)
        .whereType<String>()
        .toList();
  }
}
