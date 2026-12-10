import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

abstract class TtsService {
  static const String languageCode = 'tr-TR';
  static const double speechRate = 0.47;

  bool get isSpeaking;
  Stream<bool> get isSpeakingStream;

  Future<void> speak(String text);
  Future<void> stop();
  Future<void> dispose();
}

class FlutterTtsService implements TtsService {
  FlutterTtsService({FlutterTts? tts}) : _tts = tts ?? FlutterTts() {
    _tts.setStartHandler(() => _setSpeaking(true));
    _tts.setCompletionHandler(() => _setSpeaking(false));
    _tts.setCancelHandler(() => _setSpeaking(false));
    _tts.setErrorHandler((_) => _setSpeaking(false));
  }

  final FlutterTts _tts;
  final _isSpeakingController = StreamController<bool>.broadcast();
  bool _configured = false;
  bool _isSpeaking = false;

  @override
  bool get isSpeaking => _isSpeaking;

  @override
  Stream<bool> get isSpeakingStream => _isSpeakingController.stream;

  void _setSpeaking(bool speaking) {
    if (_isSpeaking == speaking) return;
    _isSpeaking = speaking;
    if (!_isSpeakingController.isClosed) {
      _isSpeakingController.add(speaking);
    }
  }

  Future<void> _ensureConfigured() async {
    if (_configured) return;
    await _tts.setLanguage(TtsService.languageCode);
    await _tts.setSpeechRate(TtsService.speechRate);
    _configured = true;
  }

  @override
  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    await _ensureConfigured();
    await _tts.stop();
    _setSpeaking(true);
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
    _setSpeaking(false);
  }

  @override
  Future<void> dispose() async {
    try {
      await _tts.stop();
    } catch (_) {}
    await _isSpeakingController.close();
  }
}

// App-wide singleton: an autoDispose provider that is only `read` is
// disposed immediately, which broke recording on device (issue #21).
final ttsServiceProvider = Provider<TtsService>((ref) {
  final service = FlutterTtsService();
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});
