import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

abstract class PlayerService {
  bool get isPlaying;
  Stream<bool> get isPlayingStream;

  Future<void> play(String filePath);
  Future<void> stop();
  Future<void> dispose();
}

class JustAudioPlayerService implements PlayerService {
  JustAudioPlayerService({AudioPlayer? player})
      : _player = player ?? AudioPlayer() {
    _stateSub = _player.playerStateStream.listen((state) {
      final completed = state.processingState == ProcessingState.completed;
      final playing = state.playing && !completed;
      if (completed) {
        unawaited(_player.stop());
      }
      if (_isPlaying != playing) {
        _isPlaying = playing;
        if (!_isPlayingController.isClosed) {
          _isPlayingController.add(playing);
        }
      }
    });
  }

  final AudioPlayer _player;
  final _isPlayingController = StreamController<bool>.broadcast();
  StreamSubscription<PlayerState>? _stateSub;
  bool _isPlaying = false;

  @override
  bool get isPlaying => _isPlaying;

  @override
  Stream<bool> get isPlayingStream => _isPlayingController.stream;

  @override
  Future<void> play(String filePath) async {
    await _player.stop();
    await _player.setFilePath(filePath);
    await _player.play();
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    if (_isPlaying) {
      _isPlaying = false;
      if (!_isPlayingController.isClosed) {
        _isPlayingController.add(false);
      }
    }
  }

  @override
  Future<void> dispose() async {
    await _stateSub?.cancel();
    await _player.dispose();
    await _isPlayingController.close();
  }
}

// App-wide singleton: an autoDispose provider that is only `read` is
// disposed immediately, which broke recording on device (issue #21).
final playerServiceProvider = Provider<PlayerService>((ref) {
  final service = JustAudioPlayerService();
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});
