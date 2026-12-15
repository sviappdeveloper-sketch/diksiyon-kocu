import 'dart:math' as math;
import 'dart:typed_data';

import 'package:diksiyon_kocu/core/audio/local_scorer.dart';
import 'package:diksiyon_kocu/core/audio/speech_metrics.dart';
import 'package:diksiyon_kocu/core/data/models/evaluation_result.dart';
import 'package:flutter_test/flutter_test.dart';

/// 16 kHz mono WAV: (seconds, pitch Hz or 0 for silence, glide in Hz/s).
Uint8List _wav(List<(double, double, double)> parts, {double gain = 8000}) {
  const rate = 16000;
  final samples = <int>[];
  var phase = 0.0;
  for (final (sec, hz, glide) in parts) {
    final n = (sec * rate).round();
    for (var i = 0; i < n; i++) {
      if (hz == 0) {
        samples.add(0);
        continue;
      }
      final f = hz + glide * i / rate;
      phase += 2 * math.pi * f / rate;
      // A syllable-like loudness wobble at 5 Hz.
      final env = 0.6 + 0.4 * math.sin(2 * math.pi * 5 * i / rate).abs();
      samples.add((gain * env * math.sin(phase)).round());
    }
  }
  final pcm = Int16List.fromList(samples);
  final h = ByteData(44);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      h.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  h.setUint32(4, 36 + pcm.lengthInBytes, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  h.setUint32(16, 16, Endian.little);
  h.setUint16(20, 1, Endian.little);
  h.setUint16(22, 1, Endian.little);
  h.setUint32(24, rate, Endian.little);
  h.setUint32(28, rate * 2, Endian.little);
  h.setUint16(32, 2, Endian.little);
  h.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  h.setUint32(40, pcm.lengthInBytes, Endian.little);
  return (BytesBuilder()
        ..add(h.buffer.asUint8List())
        ..add(pcm.buffer.asUint8List()))
      .takeBytes();
}

EvaluationResult _score(Uint8List wav, String text, {int target = 140}) =>
    LocalScorer.score(
      SpeechAnalyzer.prepare(wav, referenceText: text)!,
      text: text,
      targetWpm: target,
    );

void main() {
  const text = 'Bir iki üç dört beş altı yedi sekiz. Dokuz on bir iki üç dört.';

  test('a flat voice scores low on tonlama, a moving one high', () {
    final flat = _score(_wav([(0.3, 0, 0), (6, 150, 0), (0.3, 0, 0)]), text);
    final moving = _score(
      _wav([
        (0.3, 0, 0),
        (1.5, 120, 40),
        (1.5, 180, -40),
        (1.5, 120, 50),
        (1.5, 195, -50),
        (0.3, 0, 0),
      ]),
      text,
    );
    expect(flat.scores.tonlama, lessThan(60));
    expect(moving.scores.tonlama, greaterThanOrEqualTo(85));
  });

  test('speed, missing sentence break and very long pauses', () {
    // 14 words in 6 s = 140 wpm, no break between the two sentences.
    final fast = _score(_wav([(0.3, 0, 0), (6, 150, 0), (0.3, 0, 0)]), text);
    expect(fast.wpm, closeTo(140, 6));
    expect(fast.scores.durak, 85);

    final halting = _score(
      _wav([
        (0.3, 0, 0),
        (3, 150, 0),
        (2.5, 0, 0),
        (3, 150, 0),
        (0.3, 0, 0),
      ]),
      text,
    );
    final clean = _score(
      _wav([
        (0.3, 0, 0),
        (3, 150, 0),
        (0.5, 0, 0),
        (3, 150, 0),
        (0.3, 0, 0),
      ]),
      text,
    );
    expect(clean.scores.durak, 100);
    expect(halting.scores.durak, lessThan(clean.scores.durak));
    expect(halting.scores.akicilik, lessThan(100));
    expect(halting.nextSteps.join(), contains('Uzun sessizlik'));
  });

  test('quiet voice lowers netlik', () {
    final loud = _score(_wav([(0.3, 0, 0), (6, 150, 0), (0.3, 0, 0)]), text);
    final quiet = _score(
      _wav([(0.3, 0, 0), (6, 150, 0), (0.3, 0, 0)], gain: 300),
      text,
    );
    expect(quiet.scores.netlik, lessThan(loud.scores.netlik));
  });

  test('telaffuz and vurgu are not shown or stored', () {
    final r = _score(_wav([(0.3, 0, 0), (6, 150, 0), (0.3, 0, 0)]), text);
    expect(r.onDevice, isTrue);
    expect(r.scores.toJson().keys, isNot(contains('telaffuz')));
    expect(r.scores.labeledEntries.map((e) => e.key), isNot(contains('vurgu')));
    expect(r.toJson()['onDevice'], isTrue);
  });

  test('report names the weakest area and known modules only', () {
    final flat = _score(_wav([(0.3, 0, 0), (6, 150, 0), (0.3, 0, 0)]), text);
    final report = LocalScorer.report(
      {'a': flat},
      knownModules: {'tonlama', 'durak', 'unluler'},
    );
    expect(report.focusTags.first, 'tonlama');
    expect(report.defects.first.category, 'tonlama');
    expect(report.recommendedModuleIds, everyElement(isIn(['tonlama', 'durak', 'unluler'])));
  });
}
