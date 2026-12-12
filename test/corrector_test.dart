import 'package:diksiyon_kocu/core/ai/ai_service.dart';
import 'package:diksiyon_kocu/core/ai/prompts.dart';
import 'package:diksiyon_kocu/core/data/models/correction_result.dart';
import 'package:diksiyon_kocu/features/corrector/correction_history.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => throw UnimplementedError();

  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      'Öğrencinin ifadesi: {{text}}';
}

const _json = '''
{"original":"herkez yalnış anladı bence yani",
 "corrected":"Bence herkes yanlış anladı.",
 "changes":[{"from":"herkez","to":"herkes","reason":"Yazım: herkes"},
            {"from":"yalnış","to":"yanlış","reason":"Yazım: yanlış"},
            {"from":"yani","to":"","reason":"Dolgu kelimesi"}],
 "anchorVersion":"Herkesin konuyu yanlış anladığı düşünülüyor.",
 "note":"Dolgu kelimelerini at."}
''';

void main() {
  group('CorrectionResult', () {
    test('parses model output', () {
      final r = CorrectionResult.fromJson({
        'original': ' a ',
        'corrected': 'b',
        'changes': [
          {'from': 'a', 'to': 'b', 'reason': 'r'},
          {'from': '', 'to': ''},
          'junk',
        ],
        'anchorVersion': '',
        'note': 'n',
      });
      expect(r.original, 'a');
      expect(r.changes, hasLength(1));
      expect(r.anchorVersion, 'b', reason: 'falls back to corrected');
      expect(r.hasChanges, isTrue);
    });

    test('rejects missing fields', () {
      expect(
        () => CorrectionResult.fromJson({'note': 'x'}),
        throwsFormatException,
      );
    });

    test('round-trips through toJson', () {
      final r = CorrectionResult.fromJson({
        'original': 'a',
        'corrected': 'a',
        'changes': [],
        'anchorVersion': 'A.',
        'note': '',
      }).copyWith(createdAt: DateTime(2026, 12, 12), spoken: true);
      final back = CorrectionResult.fromJson(r.toJson());
      expect(back.createdAt, DateTime(2026, 12, 12));
      expect(back.spoken, isTrue);
      expect(back.hasChanges, isFalse);
    });
  });

  group('wordDiff', () {
    test('marks removed and added words', () {
      final d = wordDiff(
        'herkez yalnış anladı bence yani',
        'Bence herkes yanlış anladı.',
      );
      expect(
        d.where((t) => t.kind == DiffKind.removed).map((t) => t.text),
        containsAll(['herkez', 'yalnış', 'yani']),
      );
      expect(
        d.where((t) => t.kind == DiffKind.added).map((t) => t.text),
        containsAll(['herkes', 'yanlış', 'Bence']),
      );
    });

    test('identical text is all same', () {
      final d = wordDiff('bir iki', 'bir  iki');
      expect(d.every((t) => t.kind == DiffKind.same), isTrue);
      expect(d, hasLength(2));
    });

    test('empty inputs', () {
      expect(wordDiff('', ''), isEmpty);
      expect(wordDiff('', 'a').single, const DiffToken('a', DiffKind.added));
    });
  });

  test('history keeps newest 20', () {
    var list = <CorrectionResult>[];
    for (var i = 0; i < 25; i++) {
      list = addToHistory(
        list,
        CorrectionResult(
          original: '$i',
          corrected: '$i',
          changes: const [],
          anchorVersion: '$i',
          note: '',
        ),
      );
    }
    expect(list, hasLength(20));
    expect(list.first.original, '24');
    expect(list.last.original, '5');
  });

  group('correctExpression', () {
    FirebaseAiService service({required bool quota, List<Object>? seen}) =>
        FirebaseAiService(
          promptLoader: PromptLoader(bundle: _FakeBundle()),
          consumeQuota: (uid, {required limit}) async => quota,
          generateJson: (content, schema) async {
            seen?.add(content);
            return _json;
          },
        );

    test('typed text returns corrections', () async {
      final r = await service(quota: true)
          .correctExpression(uid: 'u', text: 'herkez yalnış anladı bence yani');
      expect(r.corrected, 'Bence herkes yanlış anladı.');
      expect(r.changes.map((c) => c.to), containsAll(['herkes', 'yanlış']));
      expect(r.spoken, isFalse);
      expect(r.createdAt, isNotNull);
    });

    test('audio input is flagged as spoken', () async {
      final r = await service(quota: true).correctExpression(
        uid: 'u',
        audioBytes: Uint8List.fromList([1, 2, 3]),
        audioDurationSeconds: 5,
      );
      expect(r.spoken, isTrue);
    });

    test('empty input throws', () {
      expect(
        service(quota: true).correctExpression(uid: 'u', text: '  '),
        throwsA(isA<AiException>()),
      );
    });

    test('quota reached throws', () {
      expect(
        service(quota: false).correctExpression(uid: 'u', text: 'a'),
        throwsA(isA<DailyLimitReachedException>()),
      );
    });
  });
}
