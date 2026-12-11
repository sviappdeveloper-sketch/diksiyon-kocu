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
  static const int maxAudioSeconds = 90;
}
