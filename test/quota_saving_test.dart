import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:diksiyon_kocu/core/ai/ai_service.dart';
import 'package:diksiyon_kocu/core/ai/prompts.dart';
import 'package:diksiyon_kocu/core/audio/speech_metrics.dart';
import 'package:diksiyon_kocu/core/audio/tts_service.dart';
import 'package:diksiyon_kocu/core/data/models/curriculum.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FileAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(await File(key).readAsBytes());

  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      File(key).readAsString();
}

/// 16 kHz mono WAV built from (seconds, speaking?) segments.
Uint8List _wav(List<(double, bool)> segments) {
  const rate = 16000;
  final samples = <int>[];
  final rnd = math.Random(1);
  for (final (sec, loud) in segments) {
    final n = (sec * rate).round();
    for (var i = 0; i < n; i++) {
      samples.add(
        loud
            ? (8000 * math.sin(2 * math.pi * 220 * i / rate)).round()
            : rnd.nextInt(40) - 20,
      );
    }
  }
  final pcm = Int16List.fromList(samples);
  final out = BytesBuilder();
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
  out.add(h.buffer.asUint8List());
  out.add(pcm.buffer.asUint8List());
  return out.takeBytes();
}

Exercise _exercise(String id, String format, String text) => Exercise(
  id: id,
  type: ExerciseType.read,
  instruction: 'Oku',
  text: text,
  focus: const ['telaffuz'],
  format: format,
);

Map<String, dynamic> _evaluation(String id, int overall) => {
  'id': id,
  'overall': overall,
  'scores': {
    for (final k in [
      'telaffuz',
      'vurgu',
      'tonlama',
      'durak',
      'hiz',
      'netlik',
      'akicilik',
    ])
      k: overall,
  },
  'issues': [
    {
      'word': 'değil',
      'said': 'diil',
      'correct': 'değil',
      'type': 'telaffuz',
      'tip': 'Yumuşak g’yi yutma.',
    },
  ],
  'summary': 'İyi.',
};

Map<String, dynamic> _report() => {
  'headline': 'Başlık',
  'summary': 'Özet',
  'defects': <Object>[],
  'strengths': ['Net ses'],
  'gaps': <Object>[],
  'focusTags': ['durak'],
  'recommendedModuleIds': ['durak', 'yok'],
};

void main() {
  group('SpeechAnalyzer', () {
    test('trims edge silence, caps long pauses and measures speed', () {
      final wav = _wav([
        (2.0, false),
        (3.0, true),
        (0.5, false),
        (2.0, true),
        (3.0, false), // long pause, cut to 1.2 s
        (3.0, true),
        (2.0, false),
      ]);
      final prepared = SpeechAnalyzer.prepare(
        wav,
        referenceText: List.filled(30, 'kelime').join(' '),
      )!;
      final m = prepared.metrics;

      expect(m.totalSeconds, closeTo(15.5, 0.05));
      expect(m.speakingSeconds, closeTo(11.5, 0.1));
      expect(m.voicedSeconds, closeTo(8.0, 0.1));
      expect(m.pauseCount, 2);
      expect(m.longPauseCount, 1);
      expect(m.longestPauseSeconds, closeTo(3.0, 0.1));
      expect(m.wpm, closeTo(30 / 11.5 * 60, 2));
      // 11.5 s speech − 1.8 s of the long pause + 2 × 0.2 s edges.
      expect(m.sentSeconds, closeTo(10.1, 0.1));
      expect(m.savedAudioTokens, closeTo((15.5 - 10.1) * 32, 4));

      final again = SpeechAnalyzer.prepare(prepared.audio)!;
      expect(again.metrics.totalSeconds, closeTo(m.sentSeconds, 0.05));
    });

    test('flags a silent recording', () {
      final prepared = SpeechAnalyzer.prepare(_wav([(5.0, false)]))!;
      expect(prepared.metrics.isSilent, isTrue);
    });

    test('returns null for bytes that are not a WAV file', () {
      expect(SpeechAnalyzer.prepare(Uint8List.fromList([1, 2, 3])), isNull);
    });

    test('counts Turkish words', () {
      expect(countWords("İzmir'de dün 42 kilogram, yağış!"), 5);
    });
  });

  group('analyzePlacement', () {
    final speech = _wav([(0.5, false), (4.0, true), (0.5, false)]);
    final a = _exercise('pt-anlati', 'anlati', 'Bir iki üç dört beş altı');
    final h = _exercise('pt-haber', 'haber', 'Haber metni burada okunur');
    final t = _exercise('pt-tekerleme', 'tekerleme', 'Şu köşe yaz köşesi');
    const modules = [
      CurriculumModule(
        id: 'durak',
        title: 'Durak',
        summary: 's',
        icon: 'i',
        minLevel: 1,
        lessons: [],
      ),
    ];

    test('scores every recording and writes the report in ONE call', () async {
      var calls = 0;
      var quota = 0;
      List<Content>? sent;
      final service = FirebaseAiService(
        promptLoader: PromptLoader(bundle: _FileAssetBundle()),
        consumeQuota: (_, {required int limit}) async {
          quota++;
          return true;
        },
        generateJson: (content, _) async {
          calls++;
          sent = content;
          return jsonEncode({
            'evaluations': [
              _evaluation('pt-anlati', 70),
              _evaluation('pt-tekerleme', 50),
              _evaluation('uydurma', 10),
            ],
            'report': _report(),
          });
        },
      );

      final analysis = await service.analyzePlacement(
        uid: 'u1',
        recordings: [
          PlacementRecording(exercise: a, audio: speech),
          PlacementRecording(exercise: h), // skipped
          PlacementRecording(exercise: t, audio: speech),
        ],
        level: 2,
        modules: modules,
      );

      expect(calls, 1);
      expect(quota, 1);
      final parts = sent!.single.parts;
      expect(parts.whereType<InlineDataPart>(), hasLength(2));
      final prompt = (parts.first as TextPart).text;
      expect(prompt, contains('kayıt yok (atlandı)'));
      expect(prompt, contains('Telefonun ölçümü: kayıt'));
      expect(prompt, isNot(contains('{{')));

      expect(analysis.results.keys, {'pt-anlati', 'pt-tekerleme'});
      expect(analysis.results['pt-anlati']!.overall, 70);
      // Speed comes from the phone: 6 words in ~4 s.
      expect(analysis.results['pt-anlati']!.wpm, closeTo(90, 6));
      expect(analysis.report.recommendedModuleIds, ['durak']);
    });

    test('silent recordings never reach the model', () async {
      var calls = 0;
      final service = FirebaseAiService(
        promptLoader: PromptLoader(bundle: _FileAssetBundle()),
        consumeQuota: (_, {required int limit}) async => true,
        generateJson: (_, _) async {
          calls++;
          return '{}';
        },
      );
      await expectLater(
        service.analyzePlacement(
          uid: 'u1',
          recordings: [
            PlacementRecording(exercise: a, audio: _wav([(3.0, false)])),
          ],
          level: 1,
          modules: modules,
        ),
        throwsA(isA<AiException>()),
      );
      expect(calls, 0);
    });
  });

  test('bundled speech file name matches tool/generate_speech.py', () {
    expect(
      bundledSpeechAsset('Toplantıya yarın sen mi geleceksin?', CoachVoice.erkek),
      'assets/audio/tts/77824d5b062ae4ac.m4a',
    );
  });
}
