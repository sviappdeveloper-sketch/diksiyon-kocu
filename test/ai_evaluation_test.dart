import 'dart:convert';
import 'dart:io';

import 'package:diksiyon_kocu/core/ai/ai_config.dart';
import 'package:diksiyon_kocu/core/ai/ai_service.dart';
import 'package:diksiyon_kocu/core/ai/prompts.dart';
import 'package:diksiyon_kocu/core/data/models/curriculum.dart';
import 'package:diksiyon_kocu/core/data/models/evaluation_result.dart';
import 'package:diksiyon_kocu/core/data/user_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FileAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final bytes = await File(key).readAsBytes();
    return ByteData.sublistView(bytes);
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) {
    return File(key).readAsString();
  }
}

Map<String, dynamic> _sampleEvaluationJson() => {
  'transcript': 'Halam hala aynı dükkânda çalışıyor.',
  'overall': 82,
  'scores': {
    'telaffuz': 78,
    'vurgu': 84,
    'tonlama': 85,
    'durak': 80,
    'hiz': 86,
    'netlik': 81,
    'akicilik': 83,
  },
  'wpm': 148,
  'issues': [
    {
      'word': 'hâlâ',
      'said': 'hala',
      'correct': 'ha:la:',
      'type': 'telaffuz',
      'tip': 'Her iki heceyi de yarım hece kadar uzatarak söyle.',
    },
  ],
  'strengths': [
    'Cümle sonlarında sesini korudun.',
    'Okuma hızın haber temposuna çok yakın.',
  ],
  'nextSteps': [
    'Düzeltme işaretli uzun ünlülerde duraksamadan uzat.',
    'Kelime sonundaki r sesini hafifçe duyur.',
  ],
  'summary': 'Akıcı ve anlaşılır bir okuma yaptın. Uzun ünlülere biraz daha dikkat edersen harika olacak.',
};

void main() {
  group('EvaluationResult.fromJson', () {
    test('parses sample JSON accurately and exposes Turkish score labels', () {
      final result = EvaluationResult.fromJson(_sampleEvaluationJson());

      expect(result.transcript, 'Halam hala aynı dükkânda çalışıyor.');
      expect(result.overall, 82);
      expect(result.wpm, 148);
      expect(result.scores.telaffuz, 78);
      expect(result.scores.vurgu, 84);
      expect(result.scores.tonlama, 85);
      expect(result.scores.durak, 80);
      expect(result.scores.hiz, 86);
      expect(result.scores.netlik, 81);
      expect(result.scores.akicilik, 83);
      expect(result.scores.labeledEntries.map((e) => e.label).toList(), [
        'Telaffuz',
        'Vurgu',
        'Tonlama',
        'Durak',
        'Hız',
        'Netlik',
        'Akıcılık',
      ]);
      expect(result.issues, hasLength(1));
      expect(result.issues.first.word, 'hâlâ');
      expect(result.issues.first.speakableCorrect, 'hala');
      expect(result.strengths, hasLength(2));
      expect(result.nextSteps, hasLength(2));
      expect(result.summary, contains('Akıcı'));
    });

    test('throws FormatException on missing required fields', () {
      expect(
        () => EvaluationResult.fromJson({'overall': 80}),
        throwsFormatException,
      );
    });
  });

  group('Prompt placeholder filling', () {
    test(
      'replaces provided placeholders and defaults missing/blank to "-"',
      () {
        const template = 'Tür: {{type}}, Metin: {{text}}, Hız: {{targetWpm}}';
        final filled = fillPromptPlaceholders(template, {
          'type': 'read',
          'text': '   ',
        });
        expect(filled, 'Tür: read, Metin: -, Hız: -');
      },
    );

    test(
      'loads real assets/prompts/evaluate.md and fills all placeholders',
      () async {
        final loader = PromptLoader(bundle: _FileAssetBundle());
        final filled = await loader.load('evaluate', {
          'type': 'news',
          'text': 'Örnek haber metni.',
          'focus': 'tonlama, durak',
          'level': '2',
          'targetWpm': null,
        });

        expect(filled, contains('Alıştırma türü: news'));
        expect(filled, contains('Örnek haber metni.'));
        expect(filled, contains('Odak noktaları: tonlama, durak'));
        expect(filled, contains('seviyesi (1–5): 2'));
        expect(filled, contains('Hedef hız (kelime/dakika, varsa): -'));
        expect(RegExp(r'\{\{\w+\}\}').hasMatch(filled), isFalse);
      },
    );
  });

  group('Daily quota, Istanbul date, streak, and session payload', () {
    test('istanbulDateString uses UTC+3 date boundary', () {
      // 2026-12-10 21:30 UTC == 2026-12-11 00:30 Europe/Istanbul
      expect(
        istanbulDateString(DateTime.utc(2026, 12, 10, 21, 30)),
        '2026-12-11',
      );
      expect(
        istanbulDateString(DateTime.utc(2026, 12, 10, 20, 59)),
        '2026-12-10',
      );
    });

    test('computeNextDailyAi enforces daily limit and resets on a new day', () {
      expect(
        computeNextDailyAi(
          currentDate: '2026-12-10',
          currentCount: 39,
          today: '2026-12-10',
          limit: AiConfig.dailyLimit,
        ),
        (date: '2026-12-10', count: 40),
      );
      expect(
        computeNextDailyAi(
          currentDate: '2026-12-10',
          currentCount: 40,
          today: '2026-12-10',
          limit: AiConfig.dailyLimit,
        ),
        isNull,
      );
      expect(
        computeNextDailyAi(
          currentDate: '2026-12-10',
          currentCount: 40,
          today: '2026-12-11',
          limit: AiConfig.dailyLimit,
        ),
        (date: '2026-12-11', count: 1),
      );
    });

    test('computeNextStreak increments once per consecutive day', () {
      expect(
        computeNextStreak(
          currentStreak: 0,
          lastPracticeDate: '',
          today: '2026-12-10',
        ),
        1,
      );
      expect(
        computeNextStreak(
          currentStreak: 3,
          lastPracticeDate: '2026-12-10',
          today: '2026-12-10',
        ),
        3,
      );
      expect(
        computeNextStreak(
          currentStreak: 3,
          lastPracticeDate: '2026-12-10',
          today: '2026-12-11',
        ),
        4,
      );
      expect(
        computeNextStreak(
          currentStreak: 3,
          lastPracticeDate: '2026-12-08',
          today: '2026-12-11',
        ),
        1,
      );
    });

    test('buildSessionData caps issueWords at 10 and includes all fields', () {
      final json = _sampleEvaluationJson();
      json['issues'] = List.generate(
        12,
        (i) => {
          'word': 'kelime$i',
          'said': 's$i',
          'correct': 'c$i',
          'type': 'telaffuz',
          'tip': 'ipucu',
        },
      );
      final result = EvaluationResult.fromJson(json);
      final payload = UserRepository.buildSessionData(
        exerciseId: 'unluler-2-b',
        lessonId: 'unluler-2',
        type: 'read',
        result: result,
        createdAt: '2026-12-10T22:00:00Z',
      );

      expect(payload['exerciseId'], 'unluler-2-b');
      expect(payload['lessonId'], 'unluler-2');
      expect(payload['type'], 'read');
      expect(payload['overall'], 82);
      expect(payload['wpm'], 148);
      expect((payload['issueWords'] as List).length, 10);
      expect(payload['summary'], result.summary);
    });
  });

  group('FirebaseAiService behavior', () {
    const sampleExercise = Exercise(
      id: 'nefes-1-c',
      type: ExerciseType.read,
      instruction: 'Oku.',
      text: 'Deneme metni.',
      focus: ['netlik'],
    );

    test(
      'retries once on invalid JSON and succeeds on second attempt',
      () async {
        var attempts = 0;
        final service = FirebaseAiService(
          promptLoader: PromptLoader(bundle: _FileAssetBundle()),
          consumeQuota: (_, {required int limit}) async => true,
          generateJson: (_, _) async {
            attempts++;
            if (attempts == 1) return '{not valid json';
            return jsonEncode(_sampleEvaluationJson());
          },
        );

        final result = await service.evaluate(
          uid: 'u1',
          audioBytes: Uint8List.fromList([1, 2, 3, 4]),
          exercise: sampleExercise,
          userLevel: 1,
          audioDurationSeconds: 10,
        );

        expect(attempts, 2);
        expect(result.overall, 82);
      },
    );

    test('throws DailyLimitReachedException when quota is exhausted', () async {
      var modelCalled = false;
      final service = FirebaseAiService(
        promptLoader: PromptLoader(bundle: _FileAssetBundle()),
        consumeQuota: (_, {required int limit}) async => false,
        generateJson: (_, _) async {
          modelCalled = true;
          return jsonEncode(_sampleEvaluationJson());
        },
      );

      await expectLater(
        () => service.evaluate(
          uid: 'u1',
          audioBytes: Uint8List.fromList([1, 2, 3]),
          exercise: sampleExercise,
          userLevel: 1,
          audioDurationSeconds: 10,
        ),
        throwsA(
          isA<DailyLimitReachedException>().having(
            (e) => e.message,
            'message',
            'Bugünlük yapay zekâ hakkın doldu, yarın devam!',
          ),
        ),
      );
      expect(modelCalled, isFalse);
    });

    test(
      'refuses audio longer than 90 seconds before checking quota',
      () async {
        var quotaCalled = false;
        final service = FirebaseAiService(
          promptLoader: PromptLoader(bundle: _FileAssetBundle()),
          consumeQuota: (_, {required int limit}) async {
            quotaCalled = true;
            return true;
          },
          generateJson: (_, _) async => jsonEncode(_sampleEvaluationJson()),
        );

        await expectLater(
          () => service.evaluate(
            uid: 'u1',
            audioBytes: Uint8List.fromList([1, 2, 3]),
            exercise: sampleExercise,
            userLevel: 1,
            audioDurationSeconds: 91,
          ),
          throwsA(isA<AudioTooLongException>()),
        );
        expect(quotaCalled, isFalse);
      },
    );
  });
}
