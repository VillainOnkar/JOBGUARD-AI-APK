import 'dart:convert';
import 'package:http/http.dart' as http;
import 'ai_config.dart';

class QuizAiService {
  static const String _apiUrl =
      'https://api.groq.com/openai/v1/chat/completions';
  static const String _model = 'openai/gpt-oss-120b';

  static Future<List<Map<String, dynamic>>> generateQuiz({
    String difficulty = 'Medium',
    String language = 'English',
  }) async {
    final apiKey = AiConfig.groqApiKey.trim();
    if (apiKey.isEmpty) throw Exception('Groq API key is missing.');

    final prompt = '''Generate exactly 10 unique multiple-choice questions for a Job and Internship Scam Awareness Quiz.
Difficulty: $difficulty
Language: $language
Cover fake job offers, recruitment fees, phishing links, fake recruiters, company verification, OTP/banking fraud, fake internships, personal data safety, QR scams, and reporting scams in India.
Return ONLY valid JSON in this structure:
{"questions":[{"question":"...","options":["...","...","...","..."],"correctAnswer":"exact option text","explanation":"..."}]}
Rules: exactly 10 questions; exactly 4 distinct options each; correctAnswer must exactly match one option; all text in requested language; practical and factually accurate; no Markdown or text outside JSON.''';

    final response = await http.post(
      Uri.parse(_apiUrl),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $apiKey',
      },
      body: jsonEncode({
        'model': _model,
        'messages': [
          {
            'role': 'system',
            'content': 'You are JobGuard AI, an expert job-scam awareness quiz generator. Return valid JSON only.',
          },
          {'role': 'user', 'content': prompt},
        ],
        'temperature': 0.8,
        'max_completion_tokens': 5000,
      }),
    ).timeout(const Duration(seconds: 60));

    if (response.statusCode != 200) {
      throw Exception('Groq API error (${response.statusCode}). Please check API access and try again.');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final content = data['choices']?[0]?['message']?['content']?.toString();
    if (content == null || content.trim().isEmpty) {
      throw Exception('Groq returned an empty quiz.');
    }
    return _parseQuiz(content);
  }

  static List<Map<String, dynamic>> _parseQuiz(String content) {
    var cleaned = content.trim()
        .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\s*```$'), '');
    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start < 0 || end <= start) throw Exception('AI response was not valid JSON.');
    final decoded = jsonDecode(cleaned.substring(start, end + 1));
    final raw = decoded is Map ? decoded['questions'] : null;
    if (raw is! List) throw Exception('AI quiz format is invalid.');

    final result = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final question = item['question']?.toString().trim() ?? '';
      final rawOptions = item['options'];
      final correct = item['correctAnswer']?.toString().trim() ?? '';
      final explanation = item['explanation']?.toString().trim() ?? '';
      if (question.isEmpty || rawOptions is! List || rawOptions.length != 4 || correct.isEmpty || explanation.isEmpty) continue;
      final options = rawOptions.map((e) => e.toString().trim()).toList();
      if (options.any((e) => e.isEmpty) || options.toSet().length != 4 || !options.contains(correct)) continue;
      result.add({'question': question, 'options': options, 'correctAnswer': correct, 'explanation': explanation});
    }
    if (result.length != 10) throw Exception('AI generated ${result.length} valid questions instead of 10. Please retry.');
    return result;
  }
}
