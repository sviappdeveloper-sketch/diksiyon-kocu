import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ai/ai_config.dart';
import 'wav_utils.dart';

/// Voice the user picked for every in-app listening.
enum CoachVoice {
  kadin('Kadın', 'Kore'),
  erkek('Erkek', 'Charon');

  const CoachVoice(this.label, this.geminiVoiceName);

  final String label;

  /// Gemini prebuilt voice: Kore (firm, female), Charon (informative, male).
  final String geminiVoiceName;

  static CoachVoice fromName(String? name) => CoachVoice.values.firstWhere(
    (v) => v.name == name,
    orElse: () => CoachVoice.kadin,
  );
}

class CoachVoiceNotifier extends Notifier<CoachVoice> {
  static const _prefsKey = 'coach_voice';

  @override
  CoachVoice build() {
    unawaited(_load());
    return CoachVoice.kadin;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = CoachVoice.fromName(prefs.getString(_prefsKey));
      if (stored != state) state = stored;
    } catch (_) {}
  }

  Future<void> select(CoachVoice voice) async {
    state = voice;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, voice.name);
    } catch (_) {}
  }
}

final coachVoiceProvider = NotifierProvider<CoachVoiceNotifier, CoachVoice>(
  CoachVoiceNotifier.new,
);

class TtsException implements Exception {
  const TtsException(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class TtsService {
  static const String languageCode = 'tr-TR';

  bool get isSpeaking;
  Stream<bool> get isSpeakingStream;

  Future<void> speak(String text);
  Future<void> stop();
  Future<void> dispose();
}

typedef SynthesizeFn = Future<Uint8List> Function(
  String text,
  CoachVoice voice,
);

/// Reads text aloud with a Gemini TTS voice (no device/robot voice).
/// Generated audio is cached on the device per (voice, text), so a sentence
/// is synthesised only once.
class GeminiTtsService implements TtsService {
  GeminiTtsService({
    required CoachVoice Function() currentVoice,
    SynthesizeFn? synthesize,
    AudioPlayer? player,
    Future<Directory> Function()? cacheDir,
    AssetBundle? bundle,
  }) : _currentVoice = currentVoice,
       _bundle = bundle ?? rootBundle,
       _synthesize = synthesize ?? synthesizeWithGemini,
       _player = player ?? AudioPlayer(),
       _cacheDir = cacheDir ?? getApplicationSupportDirectory {
    _stateSub = _player.playerStateStream.listen((state) {
      final done = state.processingState == ProcessingState.completed;
      if (done) {
        unawaited(_player.stop());
        _setSpeaking(false);
      } else if (state.playing) {
        _setSpeaking(true);
      }
    });
  }

  final CoachVoice Function() _currentVoice;
  final AssetBundle _bundle;
  final SynthesizeFn _synthesize;
  final AudioPlayer _player;
  final Future<Directory> Function() _cacheDir;
  final _speakingController = StreamController<bool>.broadcast();
  StreamSubscription<PlayerState>? _stateSub;
  bool _isSpeaking = false;
  int _requestId = 0;

  @override
  bool get isSpeaking => _isSpeaking;

  @override
  Stream<bool> get isSpeakingStream => _speakingController.stream;

  void _setSpeaking(bool value) {
    if (_isSpeaking == value) return;
    _isSpeaking = value;
    if (!_speakingController.isClosed) _speakingController.add(value);
  }

  @override
  Future<void> speak(String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final myRequest = ++_requestId;
    await _player.stop();
    _setSpeaking(true); // also covers the time spent generating audio
    try {
      final voice = _currentVoice();
      // Fixed lesson texts ship with the app: no AI request at all.
      final asset = bundledSpeechAsset(clean, voice);
      if (await hasBundledAsset(_bundle, asset)) {
        if (myRequest != _requestId) return;
        await _player.setAsset(asset);
        await _player.play();
        return;
      }
      final file = await _cachedFile(clean, voice);
      if (!await file.exists()) {
        final bytes = await _synthesize(clean, voice);
        await file.writeAsBytes(bytes, flush: true);
      }
      if (myRequest != _requestId) return; // stopped or replaced meanwhile
      await _player.setFilePath(file.path);
      await _player.play();
    } catch (error, stackTrace) {
      developer.log(
        'AI voice failed',
        name: 'GeminiTtsService',
        error: error,
        stackTrace: stackTrace,
      );
      if (myRequest == _requestId) _setSpeaking(false);
      final detail = kDebugMode
          ? '\n[Teknik ayrıntı: ${error is FirebaseAIException ? error.message : error}]'
          : '';
      throw TtsException(
        'Yapay zekâ sesi şu an hazırlanamadı. İnternet bağlantını kontrol edip tekrar dene.$detail',
      );
    }
  }

  Future<File> _cachedFile(String text, CoachVoice voice) async {
    final base = await _cacheDir();
    final dir = Directory('${base.path}${Platform.pathSeparator}tts_cache');
    if (!await dir.exists()) await dir.create(recursive: true);
    final key = fnv1a64('v2|${voice.name}|$text');
    return File('${dir.path}${Platform.pathSeparator}$key.wav');
  }

  @override
  Future<void> stop() async {
    _requestId++;
    await _player.stop();
    _setSpeaking(false);
  }

  @override
  Future<void> dispose() async {
    await _stateSub?.cancel();
    await _player.dispose();
    await _speakingController.close();
  }
}

/// Where the pre-recorded AI voice of a fixed text is bundled
/// (generated by `tool/generate_speech.py`). The Gemini TTS free tier allows
/// only a few requests per day for the whole project, so every fixed text
/// is generated once by the developer instead of on each phone.
String bundledSpeechAsset(String text, CoachVoice voice) =>
    'assets/audio/tts/${fnv1a64('v2|${voice.name}|${text.trim()}')}.m4a';

final Map<String, Future<bool>> _bundledAssetCache = {};

Future<bool> hasBundledAsset(AssetBundle bundle, String asset) {
  return _bundledAssetCache[asset] ??= bundle
      .load(asset)
      .then((_) => true)
      .catchError((Object _) => false);
}

/// Stable 64-bit FNV-1a hash (hex) used as the cache file name.
String fnv1a64(String input) {
  var hash = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.parse('100000001b3', radix: 16);
  final mask = (BigInt.one << 64) - BigInt.one;
  for (final byte in utf8.encode(input)) {
    hash = ((hash ^ BigInt.from(byte)) * prime) & mask;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

/// Calls the Gemini TTS model; returns WAV bytes (24 kHz, 16-bit, mono).
Future<Uint8List> synthesizeWithGemini(String text, CoachVoice voice) async {
  Object? lastError;
  for (final modelName in AiConfig.ttsModelFallbacks) {
    try {
      final bytes = await _synthesizeWith(modelName, text, voice);
      if (bytes != null) return bytes;
    } on FirebaseAIException catch (e) {
      lastError = e;
      if (!AiConfig.shouldTryNextModel(e.message)) rethrow;
    } on TimeoutException catch (e) {
      lastError = e;
    }
  }
  if (lastError != null) throw lastError;
  throw const TtsException('Ses üretilemedi.');
}

Future<Uint8List?> _synthesizeWith(
  String modelName,
  String text,
  CoachVoice voice,
) async {
  final model = FirebaseAI.googleAI().generativeModel(
    model: modelName,
    generationConfig: GenerationConfig(
      responseModalities: [ResponseModalities.audio],
      speechConfig: SpeechConfig(
        voiceName: voice.geminiVoiceName,
        languageCode: TtsService.languageCode,
      ),
    ),
  );
  final response = await model
      .generateContent([
        Content.multi([
          TextPart(
            text,
            speechMetadata: SpeechMetadata(
              style:
                  'Deneyimli bir Türk haber spikeri gibi; net, doğal, '
                  'ölçülü bir tempoyla ve İstanbul Türkçesi diksiyonuyla',
            ),
          ),
        ]),
      ])
      .timeout(AiConfig.requestTimeout);
  for (final candidate in response.candidates) {
    for (final part in candidate.content.parts) {
      if (part is InlineDataPart && part.mimeType.startsWith('audio/')) {
        return padSpeechAudio(part.bytes, mimeType: part.mimeType);
      }
    }
  }
  return null;
}

// App-wide singleton: an autoDispose provider that is only `read` is
// disposed immediately, which broke recording on device (issue #21).
final ttsServiceProvider = Provider<TtsService>((ref) {
  final service = GeminiTtsService(
    currentVoice: () => ref.read(coachVoiceProvider),
  );
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});
