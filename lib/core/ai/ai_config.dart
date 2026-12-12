import 'package:firebase_ai/firebase_ai.dart';

/// Central AI configuration. The Gemini model name exists only here.
abstract final class AiConfig {
  static const String model = 'gemini-3.8-flash';

  /// Tried in order when a model is not available for this project.
  static const List<String> modelFallbacks = [
    model,
    'gemini-3.6-flash',
    'gemini-2.5-flash',
    'gemini-2.5-flash-lite',
  ];

  /// Gemini text-to-speech model used for every in-app listening.
  static const String ttsModel = 'gemini-3.8-flash-tts';

  /// Ücretsiz katmanda her modelin kotası ayrıdır; biri dolunca sıradaki denenir.
  static const List<String> ttsModelFallbacks = [
    ttsModel,
    'gemini-2.5-flash-preview-tts',
  ];

  /// Tek bir model isteği bu süreyi aşarsa sıradaki modele geçilir.
  static const Duration requestTimeout = Duration(seconds: 45);

  /// Hatanın bir sonraki modelle denenmeye değer olup olmadığı: model yok,
  /// kota dolu (429) veya servis geçici olarak yoğun (503).
  static bool shouldTryNextModel(String message) {
    final m = message.toLowerCase();
    return m.contains('not found') ||
        m.contains('not supported') ||
        m.contains('is not available') ||
        m.contains('404') ||
        m.contains('quota') ||
        m.contains('resource_exhausted') ||
        m.contains('resource exhausted') ||
        m.contains('429') ||
        m.contains('rate limit') ||
        m.contains('overloaded') ||
        m.contains('unavailable') ||
        m.contains('503');
  }

  static const int dailyLimit = 40;

  /// Scoring is a structured task: long "thinking" only adds waiting time.
  /// Gemini 3 models take a thinking level, 2.5 models a token budget.
  static ThinkingConfig fastThinkingFor(String modelName) {
    if (modelName.startsWith('gemini-2.')) {
      return ThinkingConfig.withThinkingBudget(0);
    }
    return ThinkingConfig.withThinkingLevel(ThinkingLevel.low);
  }

  static const int maxAudioSeconds = 90;
}
