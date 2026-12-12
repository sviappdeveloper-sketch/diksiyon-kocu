import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import 'tts_service.dart';

/// Plays the sample recordings of the level test.
///
/// A studio recording bundled under `assets/audio/seviye/` is always
/// preferred. Until the recordings are supplied, the same text is read by
/// the AI news-anchor voice (Gemini TTS) so the test still works.
abstract class ListeningAudio {
  /// Plays the clip once and completes when playback has finished.
  Future<void> play({required String? asset, required String text});

  Future<void> stop();
}

class AssetOrTtsListeningAudio implements ListeningAudio {
  AssetOrTtsListeningAudio({
    required TtsService tts,
    AssetBundle? bundle,
    AudioPlayer Function()? playerFactory,
  }) : _tts = tts,
       _bundle = bundle ?? rootBundle,
       _playerFactory = playerFactory ?? AudioPlayer.new;

  final TtsService _tts;
  final AssetBundle _bundle;
  final AudioPlayer Function() _playerFactory;
  AudioPlayer? _player;

  Future<bool> _hasAsset(String asset) async {
    try {
      await _bundle.load(asset);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> play({required String? asset, required String text}) async {
    await stop();
    if (asset != null && await _hasAsset(asset)) {
      final player = _player = _playerFactory();
      try {
        await player.setAsset(asset);
        await player.play(); // completes when playback ends
      } finally {
        await player.dispose();
        if (identical(_player, player)) _player = null;
      }
      return;
    }
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    final player = _player;
    _player = null;
    if (player != null) {
      await player.stop();
      await player.dispose();
    }
    await _tts.stop();
  }
}

final listeningAudioProvider = Provider<ListeningAudio>((ref) {
  final audio = AssetOrTtsListeningAudio(tts: ref.watch(ttsServiceProvider));
  ref.onDispose(() => unawaited(audio.stop()));
  return audio;
});
