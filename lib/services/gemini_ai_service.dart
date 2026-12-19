import 'dart:convert';
import 'dart:typed_data';

import 'http_transport.dart';
import 'http_transport_stub.dart'
    if (dart.library.js_interop) 'http_transport_web.dart'
    if (dart.library.io) 'http_transport_io.dart';

class AiQuizQuestion {
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;

  const AiQuizQuestion({
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });
}

class AiConversationTurn {
  final bool isUser;
  final String text;

  const AiConversationTurn({
    required this.isUser,
    required this.text,
  });
}

class AiReplyResult {
  final String text;
  final int usedKeyIndex;
  final bool rotatedFromExhaustedKey;

  const AiReplyResult({
    required this.text,
    required this.usedKeyIndex,
    required this.rotatedFromExhaustedKey,
  });
}

class GeminiAiException implements Exception {
  final String message;

  const GeminiAiException(this.message);

  @override
  String toString() => message;
}

class GeminiAiService {
  static const List<String> _models = [
    'gemini-flash-latest',
    'gemini-flash-lite-latest',
  ];

  final HttpTransport _transport;
  int _activeKeyIndex = 0;

  GeminiAiService({HttpTransport? transport})
      : _transport = transport ?? createHttpTransport();

  int get activeKeyIndex => _activeKeyIndex;

  Future<AiReplyResult> ask({
    required List<String> apiKeys,
    required String prompt,
    Uint8List? compressedImageBytes,
    String imageMimeType = 'image/jpeg',
    List<AiConversationTurn> recentHistory = const [],
  }) async {
    final keys =
        apiKeys.map((k) => k.trim()).where((k) => k.isNotEmpty).toList();
    if (keys.isEmpty) {
      throw const GeminiAiException(
        'Avval kamida 1 ta bepul Gemini API kalitini kiriting (aistudio.google.com).',
      );
    }

    final cleanPrompt = prompt.trim();
    if (cleanPrompt.isEmpty && compressedImageBytes == null) {
      throw const GeminiAiException('Savol yozing yoki rasm yuklang.');
    }

    final contents = <Map<String, dynamic>>[];

    // Keep only the last 4 text-only turns so previous images do not eat quota.
    final trimmedHistory = recentHistory.length > 4
        ? recentHistory.sublist(recentHistory.length - 4)
        : recentHistory;
    for (final turn in trimmedHistory) {
      if (turn.text.trim().isEmpty) continue;
      contents.add({
        'role': turn.isUser ? 'user' : 'model',
        'parts': [
          {'text': turn.text.trim()},
        ],
      });
    }

    final currentParts = <Map<String, dynamic>>[];
    currentParts.add({
      'text': cleanPrompt.isEmpty
          ? 'Ushbu rasmdagi matn yoki topshiriqni o\'zbek tilida tushuntirib ber.'
          : cleanPrompt,
    });
    if (compressedImageBytes != null && compressedImageBytes.isNotEmpty) {
      currentParts.add({
        'inline_data': {
          'mime_type': imageMimeType,
          'data': base64Encode(compressedImageBytes),
        },
      });
    }
    contents.add({'role': 'user', 'parts': currentParts});

    final payload = jsonEncode({
      'system_instruction': {
        'parts': [
          {
            'text':
                'Sen "Sokin Fokus" ilovasining aqlli o\'quv va diqqat yordamchisisan. '
                'Foydalanuvchiga doimo tushunarli, qisqa va foydali o\'zbek tilida javob ber. '
                'Agar rasm yoki inglizcha matn yuborilsa, tarjimasi, yechimi va qisqa tushuntirishini yoz.',
          },
        ],
      },
      'contents': contents,
      'generationConfig': {
        'temperature': 0.4,
        'maxOutputTokens': 1024,
      },
    });

    final startIdx = _activeKeyIndex % keys.length;
    var rotated = false;
    String lastErrorMessage = 'AI serveriga ulanib bo\'lmadi.';

    for (var attempt = 0; attempt < keys.length; attempt++) {
      final idx = (startIdx + attempt) % keys.length;
      final key = keys[idx];
      var shouldRotateKey = false;

      for (final model in _models) {
        final url =
            'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=${Uri.encodeQueryComponent(key)}';

        final SimpleHttpResponse res;
        try {
          res = await _transport.request(
            'POST',
            url,
            headers: const {'Content-Type': 'application/json'},
            body: payload,
          );
        } catch (e) {
          lastErrorMessage = 'Aloqa xatosi ($model): $e';
          break;
        }

        if (res.isOk) {
          try {
            final decoded = jsonDecode(res.body);
            final text = _extractText(decoded);
            if (text.isNotEmpty) {
              _activeKeyIndex = idx;
              return AiReplyResult(
                text: text,
                usedKeyIndex: idx,
                rotatedFromExhaustedKey: rotated,
              );
            }
            lastErrorMessage =
                'AI bo\'sh javob qaytardi. Qaytadan urinib ko\'ring.';
          } catch (e) {
            lastErrorMessage = 'Javobni o\'qishda xato ($model): $e';
          }
          break;
        }

        final isQuotaOrRateLimit =
            res.statusCode == 429 ||
            res.statusCode == 403 ||
            res.body.toLowerCase().contains('quota') ||
            res.body.toLowerCase().contains('resource_exhausted');
        final isModelUnavailable =
            res.statusCode == 404 ||
            res.statusCode == 503 ||
            res.statusCode == 500;

        lastErrorMessage = _extractErrorMessage(res.statusCode, res.body);
        if (isModelUnavailable || isQuotaOrRateLimit) {
          if (isQuotaOrRateLimit) {
            shouldRotateKey = true;
          }
          continue;
        }
        break;
      }

      if (shouldRotateKey && attempt + 1 < keys.length) {
        rotated = true;
        continue;
      }
      if (!shouldRotateKey && lastErrorMessage.isNotEmpty) {
        break;
      }
    }

    throw GeminiAiException(lastErrorMessage);
  }

  Future<({List<AiQuizQuestion> questions, bool rotated})> generateMiniQuiz({
    required List<String> apiKeys,
    required String topic,
    Uint8List? compressedImageBytes,
    String imageMimeType = 'image/jpeg',
  }) async {
    final cleanTopic = topic.trim().isEmpty
        ? 'Ingliz tili so\'zlari va fokus'
        : topic.trim();
    final quizPrompt =
        'Quyidagi mavzu yoki rasm asosida faqat JSON formatida 3 ta test savoli tuz:\n'
        'Mavzu: $cleanTopic\n'
        'Javob faqat quyidagi JSON array ko\'rinishida bo\'lsin (boshqa matn yozma):\n'
        '[{"question":"Savol matni","options":["A varianti","B varianti","C varianti","D varianti"],"correctIndex":0,"explanation":"Qisqa o\'zbekcha tushuntirish"}]';

    final result = await ask(
      apiKeys: apiKeys,
      prompt: quizPrompt,
      compressedImageBytes: compressedImageBytes,
      imageMimeType: imageMimeType,
    );

    final parsed = parseQuizQuestions(result.text);
    if (parsed.isEmpty) {
      throw const GeminiAiException(
        'Test savollarini formatlashda xatolik bo\'ldi. Mavzuni aniqroq yozib qayta urining.',
      );
    }
    return (questions: parsed, rotated: result.rotatedFromExhaustedKey);
  }

  static List<AiQuizQuestion> parseQuizQuestions(String rawText) {
    var cleaned = rawText.trim();
    final startIdx = cleaned.indexOf('[');
    final endIdx = cleaned.lastIndexOf(']');
    if (startIdx == -1 || endIdx <= startIdx) return const [];
    cleaned = cleaned.substring(startIdx, endIdx + 1);

    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is! List) return const [];
      final questions = <AiQuizQuestion>[];
      for (final item in decoded.whereType<Map>()) {
        final q = item['question']?.toString().trim() ?? '';
        final rawOpts = item['options'];
        final options = rawOpts is List
            ? rawOpts.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
            : <String>[];
        final correct = (item['correctIndex'] as num?)?.toInt() ?? 0;
        final exp = item['explanation']?.toString().trim() ?? '';
        if (q.isNotEmpty && options.length >= 2) {
          questions.add(
            AiQuizQuestion(
              question: q,
              options: options,
              correctIndex: correct.clamp(0, options.length - 1),
              explanation: exp,
            ),
          );
        }
      }
      return questions;
    } catch (_) {
      return const [];
    }
  }

  String _extractText(dynamic decoded) {
    if (decoded is! Map) return '';
    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) return '';
    final first = candidates.first;
    if (first is! Map) return '';
    final content = first['content'];
    if (content is! Map) return '';
    final parts = content['parts'];
    if (parts is! List) return '';

    final buffer = StringBuffer();
    for (final p in parts.whereType<Map>()) {
      final text = p['text'];
      if (text is String && text.isNotEmpty) {
        if (buffer.isNotEmpty) buffer.writeln();
        buffer.write(text.trim());
      }
    }
    return buffer.toString().trim();
  }

  String _extractErrorMessage(int statusCode, String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['error'] is Map) {
        final msg = decoded['error']['message']?.toString() ?? '';
        if (statusCode == 429 || msg.toLowerCase().contains('quota')) {
          return 'API kalit limiti tugadi (429). Zaxira kalit qo\'shing yoki birozdan so\'ng urining.';
        }
        if (statusCode == 400 || statusCode == 401 || statusCode == 403) {
          return 'API kalit noto\'g\'ri yoki ruxsatsiz ($statusCode). Kalitni tekshiring.';
        }
        if (msg.isNotEmpty) return msg;
      }
    } catch (_) {
      // Ignore malformed error body.
    }
    return 'Xatolik ($statusCode). Keyinroq qayta urinib ko\'ring.';
  }
}
