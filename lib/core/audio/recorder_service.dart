import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

/// Normalizes a dBFS amplitude value (typically -60..0) to `0.0..1.0`.
double normalizeAmplitudeDb(double dbfs, {double minDb = -60.0}) {
  if (dbfs.isNaN || dbfs.isInfinite) return 0.0;
  if (dbfs <= minDb) return 0.0;
  if (dbfs >= 0.0) return 1.0;
  return (dbfs - minDb) / -minDb;
}

/// Deletes older `.wav` files in [recordingsDir], keeping only the newest
/// [keepCount] files. Returns the number of deleted files.
Future<int> pruneOldRecordings(
  Directory recordingsDir, {
  int keepCount = RecorderService.maxStoredRecordings,
}) async {
  if (!await recordingsDir.exists()) return 0;

  final wavFiles = <({File file, DateTime modified})>[];
  await for (final entity in recordingsDir.list()) {
    if (entity is File && entity.path.toLowerCase().endsWith('.wav')) {
      final stat = await entity.stat();
      wavFiles.add((file: entity, modified: stat.modified));
    }
  }

  if (wavFiles.length <= keepCount) return 0;

  wavFiles.sort((a, b) {
    final byTime = b.modified.compareTo(a.modified);
    if (byTime != 0) return byTime;
    return b.file.path.compareTo(a.file.path);
  });

  var deleted = 0;
  for (final entry in wavFiles.skip(keepCount)) {
    try {
      await entry.file.delete();
      deleted++;
    } catch (_) {
      // Ignore individual file deletion failures so pruning continues.
    }
  }
  return deleted;
}

enum MicrophonePermissionState { granted, denied, permanentlyDenied }

abstract class MicrophonePermissionService {
  Future<MicrophonePermissionState> requestPermission();
  Future<bool> openSettings();
}

class DeviceMicrophonePermissionService implements MicrophonePermissionService {
  const DeviceMicrophonePermissionService();

  @override
  Future<MicrophonePermissionState> requestPermission() async {
    final current = await Permission.microphone.status;
    if (current.isGranted) {
      return MicrophonePermissionState.granted;
    }
    final result = await Permission.microphone.request();
    if (result.isGranted) {
      return MicrophonePermissionState.granted;
    }
    if (result.isPermanentlyDenied || result.isRestricted) {
      return MicrophonePermissionState.permanentlyDenied;
    }
    return MicrophonePermissionState.denied;
  }

  @override
  Future<bool> openSettings() => openAppSettings();
}

abstract class RecorderService {
  static const int sampleRateHz = 16000;
  static const int numChannels = 1;
  static const int maxDurationSeconds = 90;
  static const int maxStoredRecordings = 30;
  static const String recordingsFolderName = 'recordings';

  bool get isRecording;
  int get elapsedSeconds;
  Stream<int> get elapsedSecondsStream;
  Stream<double> get amplitudeStream;

  /// Emits the saved file path whenever the recorder automatically stops
  /// (for example at the 90-second hard limit).
  Stream<String?> get autoStoppedPathStream;

  Future<void> start();
  Future<String?> stop();
  Future<void> dispose();
}

class DeviceRecorderService implements RecorderService {
  DeviceRecorderService({
    AudioRecorder? recorder,
    Future<Directory> Function()? getDocumentsDir,
    this.maxDurationSeconds = RecorderService.maxDurationSeconds,
  })  : _recorder = recorder ?? AudioRecorder(),
        _getDocumentsDir = getDocumentsDir ?? getApplicationDocumentsDirectory;

  final AudioRecorder _recorder;
  final Future<Directory> Function() _getDocumentsDir;
  final int maxDurationSeconds;

  final _elapsedController = StreamController<int>.broadcast();
  final _amplitudeController = StreamController<double>.broadcast();
  final _autoStoppedController = StreamController<String?>.broadcast();

  Timer? _elapsedTimer;
  StreamSubscription<Amplitude>? _amplitudeSub;
  bool _isRecording = false;
  int _elapsedSeconds = 0;
  String? _currentPath;
  bool _isStopping = false;

  @override
  bool get isRecording => _isRecording;

  @override
  int get elapsedSeconds => _elapsedSeconds;

  @override
  Stream<int> get elapsedSecondsStream => _elapsedController.stream;

  @override
  Stream<double> get amplitudeStream => _amplitudeController.stream;

  @override
  Stream<String?> get autoStoppedPathStream => _autoStoppedController.stream;

  Future<Directory> _ensureRecordingsDir() async {
    final docsDir = await _getDocumentsDir();
    final dir = Directory(
      '${docsDir.path}${Platform.pathSeparator}${RecorderService.recordingsFolderName}',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  @override
  Future<void> start() async {
    if (_isRecording) return;

    final dir = await _ensureRecordingsDir();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final path = '${dir.path}${Platform.pathSeparator}rec_$timestamp.wav';

    const config = RecordConfig(
      encoder: AudioEncoder.wav,
      sampleRate: RecorderService.sampleRateHz,
      numChannels: RecorderService.numChannels,
    );

    await _recorder.start(config, path: path);
    _currentPath = path;
    _isRecording = true;
    _elapsedSeconds = 0;
    _elapsedController.add(0);

    _amplitudeSub?.cancel();
    _amplitudeSub = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 100))
        .listen(
          (amp) {
            if (!_amplitudeController.isClosed) {
              _amplitudeController.add(normalizeAmplitudeDb(amp.current));
            }
          },
          onError: (_) {},
        );

    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!_isRecording) {
        timer.cancel();
        return;
      }
      _elapsedSeconds += 1;
      if (!_elapsedController.isClosed) {
        _elapsedController.add(_elapsedSeconds);
      }
      if (_elapsedSeconds >= maxDurationSeconds) {
        timer.cancel();
        unawaited(_handleHardStop());
      }
    });
  }

  Future<void> _handleHardStop() async {
    final path = await stop();
    if (!_autoStoppedController.isClosed) {
      _autoStoppedController.add(path);
    }
  }

  @override
  Future<String?> stop() async {
    if (!_isRecording || _isStopping) return _currentPath;
    _isStopping = true;
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    await _amplitudeSub?.cancel();
    _amplitudeSub = null;

    String? savedPath;
    try {
      savedPath = await _recorder.stop() ?? _currentPath;
    } finally {
      _isRecording = false;
      _isStopping = false;
      if (!_amplitudeController.isClosed) {
        _amplitudeController.add(0.0);
      }
    }

    try {
      final dir = await _ensureRecordingsDir();
      await pruneOldRecordings(
        dir,
        keepCount: RecorderService.maxStoredRecordings,
      );
    } catch (_) {
      // Pruning failure must not discard the saved recording.
    }

    return savedPath;
  }

  @override
  Future<void> dispose() async {
    _elapsedTimer?.cancel();
    await _amplitudeSub?.cancel();
    if (_isRecording) {
      try {
        await _recorder.stop();
      } catch (_) {}
      _isRecording = false;
    }
    await _recorder.dispose();
    await _elapsedController.close();
    await _amplitudeController.close();
    await _autoStoppedController.close();
  }
}

final microphonePermissionProvider = Provider<MicrophonePermissionService>((
  ref,
) {
  return const DeviceMicrophonePermissionService();
});

// App-wide singleton: an autoDispose provider that is only `read` is
// disposed immediately, which broke recording on device (issue #21).
final recorderServiceProvider = Provider<RecorderService>((ref) {
  final service = DeviceRecorderService();
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});
