import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/curriculum.dart';
import '../data/models/evaluation_result.dart';
import '../data/user_repository.dart';
import 'ai_config.dart';
import 'prompts.dart';

class AiException implements Exception {
  const AiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DailyLimitReachedException extends AiException {
  const DailyLimitReachedException()
      : super('Bugünlük yapay zekâ hakkın doldu, yarın devam!');
}

class AudioTooLongException extends AiException {
  const AudioTooLongException()
      : super(
          'Ses kaydı 90 saniyeden uzun olamaz. Lütfen daha kısa bir kayıt yap.',
        );
}

typedef ConsumeQuotaFn = Future<bool> Function(String uid, {required int limit});
typedef GenerateJsonFn = Future<String?> Function(
  List<Content> content,
  Schema responseSchema,
);

/// Structured JSON schema matching `EvaluationResult` (ARCHITECTURE §5).
Schema buildEvaluationResultSchema() {
  return Schema.object(
    properties: {
      'transcript': Schema.string(),
      'overall': Schema.integer(minimum: 0, maximum: 100),
      'scores': Schema.object(
        properties: {
          'telaffuz': Schema.integer(minimum: 0, maximum: 100),
          'vurgu': Schema.integer(minimum: 0, maximum: 100),
          'tonlama': Schema.integer(minimum: 0, maximum: 100),
          'durak': Schema.integer(minimum: 0, maximum: 100),
          'hiz': Schema.integer(minimum: 0, maximum: 100),
          'netlik': Schema.integer(minimum: 0, maximum: 100),
          'akicilik': Schema.integer(minimum: 0, maximum: 100),
        },
      ),
      'wpm': Schema.integer(minimum: 0),
      'issues': Schema.array(
        items: Schema.object(
          properties: {
            'word': Schema.string(),
            'said': Schema.string(),
            'correct': Schema.string(),
            'type': Schema.string(),
            'tip': Schema.string(),
          },
        ),
        maxItems: 8,
      ),
      'strengths': Schema.array(
        items: Schema.string(),
        maxItems: 3,
      ),
      'nextSteps': Schema.array(
        items: Schema.string(),
        maxItems: 3,
      ),
      'summary': Schema.string(),
    },
  );
}

abstract class AiService {
  Future<EvaluationResult> evaluate({
    required String uid,
    required Uint8List audioBytes,
    required Exercise exercise,
    required int userLevel,
    int? audioDurationSeconds,
  });
}

class FirebaseAiService implements AiService {
  FirebaseAiService({
    required this.promptLoader,
    required this.consumeQuota,
    GenerateJsonFn? generateJson,
  }) : _generateJson = generateJson ?? _defaultGenerateJson;

  final PromptLoader promptLoader;
  final ConsumeQuotaFn consumeQuota;
  final GenerateJsonFn _generateJson;

  static Future<String?> _defaultGenerateJson(
    List<Content> content,
    Schema responseSchema,
  ) async {
    final model = FirebaseAI.googleAI().generativeModel(
      model: AiConfig.model,
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseSchema: responseSchema,
      ),
    );
    final response = await model.generateContent(content);
    return response.text;
  }

  @override
  Future<EvaluationResult> evaluate({
    required String uid,
    required Uint8List audioBytes,
    required Exercise exercise,
    required int userLevel,
    int? audioDurationSeconds,
  }) async {
    if (audioBytes.isEmpty) {
      throw const AiException(
        'Ses kaydı boş görünüyor. Lütfen tekrar kaydet.',
      );
    }
    if (audioDurationSeconds != null &&
        audioDurationSeconds > AiConfig.maxAudioSeconds) {
      throw const AudioTooLongException();
    }

    final allowed = await _checkQuota(uid);
    if (!allowed) {
      throw const DailyLimitReachedException();
    }

    final prompt = await promptLoader.load('evaluate', {
      'type': exercise.type.name,
      'text': exercise.text,
      'focus': exercise.focus.isEmpty ? null : exercise.focus.join(', '),
      'level': userLevel.toString(),
      'targetWpm': exercise.targetWpm?.toString(),
    });

    final content = [
      Content.multi([
        TextPart(prompt),
        InlineDataPart('audio/wav', audioBytes),
      ]),
    ];
    final schema = buildEvaluationResultSchema();

    return _generateAndParseWithRetry<EvaluationResult>(
      content: content,
      schema: schema,
      parse: EvaluationResult.fromJson,
    );
  }

  Future<bool> _checkQuota(String uid) async {
    try {
      return await consumeQuota(uid, limit: AiConfig.dailyLimit);
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable') {
        throw const AiException(
          'İnternet bağlantısı kurulamadı. Lütfen bağlantını kontrol edip tekrar dene.',
        );
      }
      throw const AiException(
        'Günlük kullanım hakkı kontrol edilemedi. Lütfen tekrar dene.',
      );
    } on SocketException {
      throw const AiException(
        'İnternet bağlantısı kurulamadı. Lütfen bağlantını kontrol edip tekrar dene.',
      );
    }
  }

  Future<T> _generateAndParseWithRetry<T>({
    required List<Content> content,
    required Schema schema,
    required T Function(Map<String, dynamic> json) parse,
  }) async {
    Object? lastParseError;

    for (var attempt = 0; attempt < 2; attempt++) {
      final rawText = await _callModel(content, schema);
      try {
        final decoded = _decodeJsonObject(rawText);
        return parse(decoded);
      } on FormatException catch (e) {
        lastParseError = e;
        // Retry once on invalid JSON or schema mismatch per ARCHITECTURE §9.
      }
    }

    assert(lastParseError != null);
    throw const AiException(
      'Değerlendirme yanıtı işlenemedi. Lütfen tekrar dene.',
    );
  }

  Future<String?> _callModel(List<Content> content, Schema schema) async {
    try {
      return await _generateJson(content, schema);
    } on QuotaExceeded {
      throw const AiException(
        'Yapay zekâ servisi şu an yoğun. Lütfen biraz sonra tekrar dene.',
      );
    } on FirebaseAIException {
      throw const AiException(
        'Yapay zekâ değerlendirmesi alınamadı. İnternet bağlantını kontrol edip tekrar dene.',
      );
    } on SocketException {
      throw const AiException(
        'İnternet bağlantısı kurulamadı. Lütfen bağlantını kontrol edip tekrar dene.',
      );
    } on AiException {
      rethrow;
    } catch (_) {
      throw const AiException(
        'Değerlendirme sırasında beklenmeyen bir hata oluştu. Lütfen tekrar dene.',
      );
    }
  }

  Map<String, dynamic> _decodeJsonObject(String? rawText) {
    if (rawText == null || rawText.trim().isEmpty) {
      throw const FormatException('Empty response from model');
    }
    var cleaned = rawText.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }
    final decoded = jsonDecode(cleaned);
    if (decoded is! Map) {
      throw const FormatException('Model output is not a JSON object');
    }
    return Map<String, dynamic>.from(decoded);
  }
}

final aiServiceProvider = Provider<AiService>((ref) {
  final userRepository = ref.watch(userRepositoryProvider);
  return FirebaseAiService(
    promptLoader: ref.watch(promptLoaderProvider),
    consumeQuota: userRepository.consumeDailyAiQuota,
  );
});
