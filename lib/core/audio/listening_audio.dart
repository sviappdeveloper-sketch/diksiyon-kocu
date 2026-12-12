import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'tts_service.dart';

/// One sample recording of the level test.
typedef ListeningClip = ({String? asset, String text});

/// Plays the sample recordings of the level test.
///
/// A studio recording bundled under `assets/audio/seviye/` is always
/// preferred. Until the recordings are supplied, the same text is read by
/// the AI news-anchor voice (Gemini TTS). Those clips are generated in
/// advance ([prefetch]) and kept on the device, so pressing "Dinle" starts
/// immediately.
abstract class ListeningAudio {
  /// Prepares the clips in the background; safe to call more than once.
  void prefetch(List<ListeningClip> clips);

  /// Plays the clip once and completes when playback has finished.
  Future<void> play(ListeningClip clip);

  Future<void> stop();
}

class AssetOrTtsListeningAudio implements ListeningAudio {
  AssetOrTtsListeningAudio({
    SynthesizeFn? synthesize,
    AssetBundle? bundle,
    AudioPlayer? player,
    Future<Directory> Function()? cacheDir,
    this.voice = CoachVoice.erkek,
  }) : _synthesize = synthesize ?? synthesizeWithGemini,
       _bundle = bundle ?? rootBundle,
       _playerOverride = player,
       _cacheDir = cacheDir ?? getApplicationSupportDirectory;

  final SynthesizeFn _synthesize;
  final AssetBundle _bundle;
  final AudioPlayer? _playerOverride;
  final Future<Directory> Function() _cacheDir;

  /// Professional news voice used for every clip.
  final CoachVoice voice;

  AudioPlayer? _player;
  final Map<String, Future<File>> _files = {};
  final Map<String, Future<bool>> _assets = {};

  AudioPlayer get _audio => _player ??= _playerOverride ?? AudioPlayer();

  Future<bool> _hasAsset(String? asset) {
    if (asset == null) return Future.value(false);
    return _assets[asset] ??= _bundle
        .load(asset)
        .then((_) => true)
        .catchError((Object _) => false);
  }

  /// The studio recording if there is one, else the pre-generated AI voice
  /// bundled with the app; null when neither exists.
  Future<String?> _bundledFor(ListeningClip clip) async {
    if (await _hasAsset(clip.asset)) return clip.asset;
    final generated = bundledSpeechAsset(clip.text, voice);
    if (await _hasAsset(generated)) return generated;
    return null;
  }

  Future<File> _ttsFile(String text) {
    final pending = _files[text] ??= _generate(text);
    // A failed generation is retried on the next request.
    pending.then<void>((_) {}, onError: (Object _) => _files.remove(text));
    return pending;
  }

  Future<File> _generate(String text) async {
    final base = await _cacheDir();
    final dir = Directory('${base.path}${Platform.pathSeparator}listening');
    if (!await dir.exists()) await dir.create(recursive: true);
    final key = fnv1a64('v2|${voice.name}|$text');
    final file = File('${dir.path}${Platform.pathSeparator}$key.wav');
    if (await file.exists() && await file.length() > 44) return file;
    final bytes = await _synthesize(text, voice);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  @override
  void prefetch(List<ListeningClip> clips) {
    for (final clip in clips) {
      unawaited(() async {
        if (await _bundledFor(clip) != null) return;
        try {
          await _ttsFile(clip.text);
        } catch (_) {
          // play() retries and reports the error.
        }
      }());
    }
  }

  @override
  Future<void> play(ListeningClip clip) async {
    final player = _audio;
    await player.stop();
    final bundled = await _bundledFor(clip);
    if (bundled != null) {
      await player.setAsset(bundled);
    } else {
      final file = await _ttsFile(clip.text);
      await player.setFilePath(file.path);
    }
    await player.seek(Duration.zero);
    await player.play(); // completes when playback ends or is stopped
    await player.stop();
  }

  @override
  Future<void> stop() async {
    await _player?.stop();
  }

  Future<void> dispose() async {
    await _player?.dispose();
    _player = null;
  }
}

final listeningAudioProvider = Provider<ListeningAudio>((ref) {
  final audio = AssetOrTtsListeningAudio();
  ref.onDispose(() => unawaited(audio.dispose()));
  return audio;
});
