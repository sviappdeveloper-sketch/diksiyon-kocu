import 'dart:io';

import 'package:diksiyon_kocu/core/audio/recorder_service.dart';
import 'package:diksiyon_kocu/core/audio/tts_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Audio service config & helpers', () {
    test('audio constants match ARCHITECTURE specs', () {
      expect(RecorderService.sampleRateHz, 16000);
      expect(RecorderService.numChannels, 1);
      expect(RecorderService.maxDurationSeconds, 90);
      expect(RecorderService.maxStoredRecordings, 30);
      expect(TtsService.languageCode, 'tr-TR');
    });

    test('AI voice options and cache key are stable', () {
      expect(CoachVoice.kadin.geminiVoiceName, 'Kore');
      expect(CoachVoice.erkek.geminiVoiceName, 'Charon');
      expect(CoachVoice.fromName('erkek'), CoachVoice.erkek);
      expect(CoachVoice.fromName(null), CoachVoice.kadin);
      expect(fnv1a64('kadin|Merhaba'), fnv1a64('kadin|Merhaba'));
      expect(fnv1a64('kadin|Merhaba'), isNot(fnv1a64('erkek|Merhaba')));
      expect(fnv1a64(''), 'cbf29ce484222325');
    });

    test('normalizeAmplitudeDb clamps and scales dBFS values', () {
      expect(normalizeAmplitudeDb(-60.0), 0.0);
      expect(normalizeAmplitudeDb(-90.0), 0.0);
      expect(normalizeAmplitudeDb(-30.0), closeTo(0.5, 0.001));
      expect(normalizeAmplitudeDb(0.0), 1.0);
      expect(normalizeAmplitudeDb(5.0), 1.0);
      expect(normalizeAmplitudeDb(double.nan), 0.0);
      expect(normalizeAmplitudeDb(double.negativeInfinity), 0.0);
    });

    test('pruneOldRecordings retains only the newest 30 wav files', () async {
      final tempDir = await Directory.systemTemp.createTemp('diksiyon_rec_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final baseTime = DateTime.utc(2026, 12, 10, 12, 0, 0);
      for (var i = 1; i <= 35; i++) {
        final name = 'rec_${i.toString().padLeft(3, '0')}.wav';
        final file = File('${tempDir.path}${Platform.pathSeparator}$name');
        await file.writeAsBytes(const [0, 1, 2, 3]);
        await file.setLastModified(baseTime.add(Duration(seconds: i)));
      }

      // Non-wav file should be left untouched.
      final noteFile = File('${tempDir.path}${Platform.pathSeparator}note.txt');
      await noteFile.writeAsString('keep me');

      final deletedCount = await pruneOldRecordings(tempDir);
      expect(deletedCount, 5);

      final remainingWavs =
          tempDir
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.wav'))
              .map((f) => f.uri.pathSegments.last)
              .toList()
            ..sort();

      expect(remainingWavs, hasLength(30));
      expect(remainingWavs.first, 'rec_006.wav');
      expect(remainingWavs.last, 'rec_035.wav');
      expect(await noteFile.exists(), isTrue);
    });
  });
}
