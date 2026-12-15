import 'dart:async';
import 'dart:typed_data';

import 'package:diksiyon_kocu/core/ai/ai_service.dart';
import 'package:diksiyon_kocu/core/audio/player_service.dart';
import 'package:diksiyon_kocu/core/audio/recorder_service.dart';
import 'package:diksiyon_kocu/core/audio/tts_service.dart';
import 'package:diksiyon_kocu/core/data/models/curriculum.dart';
import 'package:diksiyon_kocu/core/data/models/evaluation_result.dart';
import 'package:diksiyon_kocu/core/data/models/user_profile.dart';
import 'package:diksiyon_kocu/core/data/user_repository.dart';
import 'package:diksiyon_kocu/features/auth/auth_service.dart';
import 'package:diksiyon_kocu/features/practice/feedback_screen.dart';
import 'package:diksiyon_kocu/features/practice/practice_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class FakeRecorderService implements RecorderService {
  final _elapsedCtrl = StreamController<int>.broadcast();
  final _ampCtrl = StreamController<double>.broadcast();
  final _autoStopCtrl = StreamController<String?>.broadcast();

  bool _isRecording = false;
  int _elapsed = 0;
  int startCalls = 0;
  int stopCalls = 0;
  String nextPath = '/tmp/recordings/rec_test.wav';

  @override
  bool get isRecording => _isRecording;

  @override
  int get elapsedSeconds => _elapsed;

  @override
  Stream<int> get elapsedSecondsStream => _elapsedCtrl.stream;

  @override
  Stream<double> get amplitudeStream => _ampCtrl.stream;

  @override
  Stream<String?> get autoStoppedPathStream => _autoStopCtrl.stream;

  void emitElapsed(int seconds) {
    _elapsed = seconds;
    _elapsedCtrl.add(seconds);
  }

  void emitAmplitude(double amp) => _ampCtrl.add(amp);

  @override
  Future<void> start() async {
    startCalls++;
    _isRecording = true;
    _elapsed = 0;
    _elapsedCtrl.add(0);
  }

  @override
  Future<String?> stop() async {
    stopCalls++;
    _isRecording = false;
    return nextPath;
  }

  @override
  Future<void> dispose() async {
    await _elapsedCtrl.close();
    await _ampCtrl.close();
    await _autoStopCtrl.close();
  }
}

class FakePlayerService implements PlayerService {
  final _playingCtrl = StreamController<bool>.broadcast();
  bool _isPlaying = false;
  String? lastPlayedPath;
  int stopCalls = 0;

  @override
  bool get isPlaying => _isPlaying;

  @override
  Stream<bool> get isPlayingStream => _playingCtrl.stream;

  @override
  Future<void> play(String filePath) async {
    lastPlayedPath = filePath;
    _isPlaying = true;
    _playingCtrl.add(true);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _isPlaying = false;
    _playingCtrl.add(false);
  }

  @override
  Future<void> dispose() async {
    await _playingCtrl.close();
  }
}

class FakeTtsService implements TtsService {
  final _speakingCtrl = StreamController<bool>.broadcast();
  bool _isSpeaking = false;
  String? lastSpokenText;

  @override
  bool get isSpeaking => _isSpeaking;

  @override
  Stream<bool> get isSpeakingStream => _speakingCtrl.stream;

  @override
  Future<void> speak(String text) async {
    lastSpokenText = text;
    _isSpeaking = true;
    _speakingCtrl.add(true);
  }

  @override
  Future<void> stop() async {
    _isSpeaking = false;
    _speakingCtrl.add(false);
  }

  @override
  Future<void> dispose() async {
    await _speakingCtrl.close();
  }
}

class FakePermissionService implements MicrophonePermissionService {
  FakePermissionService(this.state);

  MicrophonePermissionState state;
  bool openedSettings = false;

  @override
  Future<MicrophonePermissionState> requestPermission() async => state;

  @override
  Future<bool> openSettings() async {
    openedSettings = true;
    return true;
  }
}

class _SignedInAuth implements AuthService {
  const _SignedInAuth();

  @override
  Stream<AuthUser?> authStateChanges() =>
      Stream.value(const AuthUser(uid: 'u1', displayName: 'Spiker'));

  @override
  Future<AuthUser?> signInWithGoogle() async => null;

  @override
  Future<void> signOut() async {}
}

class _FakeAiService implements AiService {
  _FakeAiService({this.error, this.completer});

  final Object? error;
  final Completer<EvaluationResult>? completer;

  @override
  Future<EvaluationResult> evaluate({
    required String uid,
    required Uint8List audioBytes,
    required Exercise exercise,
    required int userLevel,
    int? audioDurationSeconds,
  }) async {
    if (completer != null) return completer!.future;
    throw error!;
  }
}

const _sampleResult = EvaluationResult(
  transcript: 'Sabah başlayan yağmur öğleden sonra dindi.',
  overall: 88,
  scores: EvaluationScores(
    telaffuz: 90,
    vurgu: 86,
    tonlama: 88,
    durak: 85,
    hiz: 87,
    netlik: 91,
    akicilik: 89,
  ),
  wpm: 145,
  issues: [],
  strengths: ['Net telaffuz.'],
  nextSteps: ['Aynı tempoyu koru.'],
  summary: 'Çok iyi bir okuma!',
);

Widget _wrapPractice({
  required Exercise exercise,
  required FakeRecorderService recorder,
  required FakePlayerService player,
  required FakeTtsService tts,
  required FakePermissionService permission,
  AiService? aiService,
  SaveSessionFn? saveSession,
}) {
  final router = GoRouter(
    initialLocation: '/practice',
    routes: [
      GoRoute(
        path: '/practice',
        builder: (context, state) => PracticeScreen(
          title: 'Test Dersi',
          exercise: exercise,
          lessonId: 'lesson-1',
        ),
      ),
      GoRoute(
        path: '/feedback',
        builder: (context, state) =>
            FeedbackScreen(args: state.extra! as FeedbackScreenArgs),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      authServiceProvider.overrideWithValue(const _SignedInAuth()),
      currentUserProfileProvider.overrideWith(
        (ref) => Stream.value(UserProfile.initial(uid: 'u1')),
      ),
      recorderServiceProvider.overrideWithValue(recorder),
      playerServiceProvider.overrideWithValue(player),
      ttsServiceProvider.overrideWithValue(tts),
      microphonePermissionProvider.overrideWithValue(permission),
      readAudioBytesProvider.overrideWithValue(
        (_) async => Uint8List.fromList([1, 2, 3, 4]),
      ),
      saveSessionProvider.overrideWithValue(
        saveSession ??
            ({
              required String uid,
              required String exerciseId,
              String? lessonId,
              required String type,
              required EvaluationResult result,
            }) async {},
      ),
      if (aiService != null) aiServiceProvider.overrideWithValue(aiService),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets(
    'Read exercise records, plays back, evaluates with loading state, and opens feedback',
    (WidgetTester tester) async {
      final recorder = FakeRecorderService();
      final player = FakePlayerService();
      final tts = FakeTtsService();
      final permission = FakePermissionService(
        MicrophonePermissionState.granted,
      );
      final evalCompleter = Completer<EvaluationResult>();
      var savedSessions = 0;

      const exercise = Exercise(
        id: 'read-1',
        type: ExerciseType.read,
        instruction: 'Acele etmeden oku.',
        text: 'Sabah başlayan yağmur öğleden sonra dindi.',
        focus: ['netlik'],
      );

      await tester.pumpWidget(
        _wrapPractice(
          exercise: exercise,
          recorder: recorder,
          player: player,
          tts: tts,
          permission: permission,
          aiService: _FakeAiService(completer: evalCompleter),
          saveSession:
              ({
                required String uid,
                required String exerciseId,
                String? lessonId,
                required String type,
                required EvaluationResult result,
              }) async {
                savedSessions++;
              },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Acele etmeden oku.'), findsOneWidget);
      expect(
        find.text('Sabah başlayan yağmur öğleden sonra dindi.'),
        findsOneWidget,
      );

      // Start recording.
      await tester.tap(find.byIcon(Icons.mic));
      await tester.pump();
      expect(recorder.startCalls, 1);

      recorder.emitElapsed(4);
      recorder.emitAmplitude(0.7);
      await tester.pump();
      expect(find.text('00:04 / 01:30'), findsOneWidget);

      // Stop recording.
      await tester.tap(find.byIcon(Icons.stop));
      await tester.pumpAndSettle();
      expect(recorder.stopCalls, 1);

      expect(find.text('Kaydımı dinle'), findsOneWidget);
      expect(find.text('Tekrar kaydet'), findsOneWidget);
      expect(find.text('Değerlendir'), findsOneWidget);

      // Listen back.
      await tester.tap(find.text('Kaydımı dinle'));
      await tester.pump();
      expect(player.lastPlayedPath, '/tmp/recordings/rec_test.wav');
      expect(find.text('Durdur'), findsOneWidget);

      // Evaluate shows loading state ("Kaydın ölçülüyor…") then navigates to feedback.
      await tester.tap(find.text('Değerlendir'));
      await tester.pump();
      expect(find.text('Kaydın ölçülüyor…'), findsOneWidget);

      evalCompleter.complete(_sampleResult);
      await tester.pumpAndSettle();

      expect(savedSessions, 1);
      expect(find.text('Çok iyi bir okuma!'), findsOneWidget);
      expect(find.text('88'), findsAtLeastNWidgets(1));

      // Tapping Tekrar dene returns to PracticeScreen ready to record again.
      await tester.scrollUntilVisible(
        find.text('Tekrar dene'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Tekrar dene'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tekrar dene'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.mic), findsOneWidget);
    },
  );

  testWidgets(
    'Daily limit error shows friendly Turkish message without crash',
    (WidgetTester tester) async {
      final recorder = FakeRecorderService();
      final player = FakePlayerService();
      final tts = FakeTtsService();
      final permission = FakePermissionService(
        MicrophonePermissionState.granted,
      );

      const exercise = Exercise(
        id: 'read-2',
        type: ExerciseType.read,
        instruction: 'Oku.',
        text: 'Deneme metni.',
        focus: ['netlik'],
      );

      await tester.pumpWidget(
        _wrapPractice(
          exercise: exercise,
          recorder: recorder,
          player: player,
          tts: tts,
          permission: permission,
          aiService: _FakeAiService(error: const DailyLimitReachedException()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.mic));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.stop));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Değerlendir'));
      await tester.pumpAndSettle();

      expect(
        find.text('Bugünlük yapay zekâ hakkın doldu, yarın devam!'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Repeat exercise requires pressing Dinle before recording', (
    WidgetTester tester,
  ) async {
    final recorder = FakeRecorderService();
    final player = FakePlayerService();
    final tts = FakeTtsService();
    final permission = FakePermissionService(MicrophonePermissionState.granted);

    const exercise = Exercise(
      id: 'repeat-1',
      type: ExerciseType.repeat,
      instruction: 'Önce dinle, sonra tekrar et.',
      text: 'Hala – hâlâ.',
      focus: ['telaffuz'],
    );

    await tester.pumpWidget(
      _wrapPractice(
        exercise: exercise,
        recorder: recorder,
        player: player,
        tts: tts,
        permission: permission,
      ),
    );
    await tester.pumpAndSettle();

    // Record button is disabled before listening.
    final micButtonBefore = tester.widget<ElevatedButton>(
      find.byType(ElevatedButton),
    );
    expect(micButtonBefore.onPressed, isNull);
    expect(find.text('Dinle'), findsOneWidget);

    // Tap Dinle -> TTS speaks and record button becomes enabled.
    await tester.tap(find.text('Dinle'));
    await tester.pump();
    expect(tts.lastSpokenText, 'Hala – hâlâ.');

    final micButtonAfter = tester.widget<ElevatedButton>(
      find.byType(ElevatedButton),
    );
    expect(micButtonAfter.onPressed, isNotNull);
  });

  testWidgets('Free exercise shows topic and countdown of durationSec', (
    WidgetTester tester,
  ) async {
    final recorder = FakeRecorderService();
    final player = FakePlayerService();
    final tts = FakeTtsService();
    final permission = FakePermissionService(MicrophonePermissionState.granted);

    const exercise = Exercise(
      id: 'free-1',
      type: ExerciseType.free,
      instruction: '30 saniye boyunca anlat.',
      text: 'Yarın neler yapacaksın?',
      durationSec: 30,
      focus: ['akicilik'],
    );

    await tester.pumpWidget(
      _wrapPractice(
        exercise: exercise,
        recorder: recorder,
        player: player,
        tts: tts,
        permission: permission,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Yarın neler yapacaksın?'), findsOneWidget);
    expect(find.text('Kalan süre: 00:30'), findsOneWidget);

    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();
    recorder.emitElapsed(5);
    await tester.pump();
    expect(find.text('Kalan süre: 00:25'), findsOneWidget);
  });

  testWidgets(
    'Denied microphone permission shows explanation screen and opens settings',
    (WidgetTester tester) async {
      final recorder = FakeRecorderService();
      final player = FakePlayerService();
      final tts = FakeTtsService();
      final permission = FakePermissionService(
        MicrophonePermissionState.permanentlyDenied,
      );

      // The news teleprompter is tall; use a phone-like tall surface.
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const exercise = Exercise(
        id: 'news-1',
        type: ExerciseType.news,
        instruction: 'Bir spiker gibi oku.',
        text: 'Kentte yeni bisiklet yolları açılıyor.',
        targetWpm: 150,
        focus: ['tonlama'],
      );

      await tester.pumpWidget(
        _wrapPractice(
          exercise: exercise,
          recorder: recorder,
          player: player,
          tts: tts,
          permission: permission,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.mic));
      await tester.pumpAndSettle();

      expect(find.text('Mikrofon izni gerekli'), findsOneWidget);
      expect(find.text('Ayarları aç'), findsOneWidget);

      await tester.tap(find.text('Ayarları aç'));
      await tester.pump();
      expect(permission.openedSettings, isTrue);
    },
  );
}
