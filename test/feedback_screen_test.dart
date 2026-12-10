import 'package:diksiyon_kocu/core/audio/player_service.dart';
import 'package:diksiyon_kocu/core/audio/tts_service.dart';
import 'package:diksiyon_kocu/core/data/models/curriculum.dart';
import 'package:diksiyon_kocu/core/data/models/evaluation_result.dart';
import 'package:diksiyon_kocu/features/practice/feedback_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'practice_screen_test.dart';

void main() {
  testWidgets(
    'FeedbackScreen displays score ring, 7 bars, highlighted word sheet with TTS, and actions',
    (WidgetTester tester) async {
      final player = FakePlayerService();
      final tts = FakeTtsService();

      const exercise = Exercise(
        id: 'haber-1-a',
        type: ExerciseType.news,
        instruction: 'Spiker gibi oku.',
        text: 'Halam hâlâ aynı dükkânda çalışıyor.',
        targetWpm: 150,
        focus: ['telaffuz'],
      );

      const result = EvaluationResult(
        transcript: 'Halam hâlâ aynı dükkânda çalışıyor.',
        overall: 84,
        scores: EvaluationScores(
          telaffuz: 80,
          vurgu: 85,
          tonlama: 88,
          durak: 82,
          hiz: 86,
          netlik: 83,
          akicilik: 84,
        ),
        wpm: 148,
        issues: [
          EvaluationIssue(
            word: 'hâlâ',
            said: 'hala',
            correct: 'ha:la:',
            type: 'telaffuz',
            tip: 'Uzun ünlüyü biraz daha belirgin söyle.',
          ),
        ],
        strengths: ['Tonlaman çok dengeli.'],
        nextSteps: ['Uzun ünlülere dikkat et.'],
        summary: 'Harika bir bülten okuması oldu.',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            playerServiceProvider.overrideWithValue(player),
            ttsServiceProvider.overrideWithValue(tts),
          ],
          child: const MaterialApp(
            home: FeedbackScreen(
              args: FeedbackScreenArgs(
                title: 'Haber Sunumu',
                exercise: exercise,
                result: result,
                audioPath: '/tmp/rec.wav',
              ),
            ),
          ),
        ),
      );

      expect(find.text('84'), findsAtLeastNWidgets(1));
      expect(find.text('148 kelime/dk'), findsOneWidget);
      expect(find.text('Hedef: 150 kelime/dk'), findsOneWidget);
      expect(find.text('Harika bir bülten okuması oldu.'), findsOneWidget);

      for (final label in [
        'Telaffuz',
        'Vurgu',
        'Tonlama',
        'Durak',
        'Hız',
        'Netlik',
        'Akıcılık',
      ]) {
        await tester.scrollUntilVisible(
          find.text(label),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(label), findsOneWidget);
      }

      // Scroll to transcript and tap highlighted issue word.
      await tester.scrollUntilVisible(
        find.text('hâlâ'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('hâlâ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('hâlâ'));
      await tester.pumpAndSettle();

      expect(find.text('Söylenen'), findsOneWidget);
      expect(find.text('hala'), findsOneWidget);
      expect(find.text('Doğrusu'), findsOneWidget);
      expect(find.text('ha:la:'), findsOneWidget);
      expect(
        find.text('Uzun ünlüyü biraz daha belirgin söyle.'),
        findsOneWidget,
      );

      // Tap TTS button in bottom sheet.
      await tester.tap(find.text('Doğru telaffuzu dinle'));
      await tester.pump();
      expect(tts.lastSpokenText, 'hala');

      // Close bottom sheet.
      Navigator.of(tester.element(find.text('Doğrusu'))).pop();
      await tester.pumpAndSettle();

      // Scroll to bottom actions and test playback.
      await tester.scrollUntilVisible(
        find.text('Devam'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Kaydımı dinle'), findsOneWidget);
      expect(find.text('Tekrar dene'), findsOneWidget);
      expect(find.text('Devam'), findsOneWidget);

      await tester.tap(find.text('Kaydımı dinle'));
      await tester.pump();
      expect(player.lastPlayedPath, '/tmp/rec.wav');
    },
  );
}
