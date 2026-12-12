import 'package:firebase_ai/firebase_ai.dart';

/// Central AI configuration. The Gemini model name exists only here.
abstract final class AiConfig {
  static const String model = 'gemini-3.8-flash';

  /// Tried in order when a model is not available for this project.
  static const List<String> modelFallbacks = [
    model,
    'gemini-3.6-flash',
    'gemini-2.5-flash',
  ];

  /// Gemini text-to-speech model used for every in-app listening.
  static const String ttsModel = 'gemini-3.8-flash-tts';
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
