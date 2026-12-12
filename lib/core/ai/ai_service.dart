import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/speech_metrics.dart';
import '../data/models/correction_result.dart';
import '../data/models/curriculum.dart';
import '../data/models/diagnosis_report.dart';
import '../data/models/evaluation_result.dart';
import '../data/models/news_script.dart';
import '../data/models/training_plan.dart';
import '../data/user_repository.dart';
import 'ai_config.dart';
import 'prompts.dart';

class AiException implements Exception {
  const AiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DailyLimitReachedException extends AiException {
  const DailyLimitReachedException()
    : super('Bugünlük yapay zekâ hakkın doldu, yarın devam!');
}

class AudioTooLongException extends AiException {
  const AudioTooLongException()
    : super(
        'Ses kaydı 90 saniyeden uzun olamaz. Lütfen daha kısa bir kayıt yap.',
      );
}

typedef ConsumeQuotaFn = Future<bool> Function(
  String uid, {
  required int limit,
});
typedef GenerateJsonFn = Future<String?> Function(
  List<Content> content,
  Schema responseSchema,
);

/// Structured JSON schema matching `EvaluationResult` (ARCHITECTURE §5).
Schema buildEvaluationResultSchema() {
  return Schema.object(
    properties: {
      'transcript': Schema.string(),
      'overall': Schema.integer(minimum: 0, maximum: 100),
      'scores': Schema.object(
        properties: {
          'telaffuz': Schema.integer(minimum: 0, maximum: 100),
          'vurgu': Schema.integer(minimum: 0, maximum: 100),
          'tonlama': Schema.integer(minimum: 0, maximum: 100),
          'durak': Schema.integer(minimum: 0, maximum: 100),
          'hiz': Schema.integer(minimum: 0, maximum: 100),
          'netlik': Schema.integer(minimum: 0, maximum: 100),
          'akicilik': Schema.integer(minimum: 0, maximum: 100),
        },
      ),
      'wpm': Schema.integer(minimum: 0),
      'issues': Schema.array(
        items: Schema.object(
          properties: {
            'word': Schema.string(),
            'said': Schema.string(),
            'correct': Schema.string(),
            'type': Schema.string(),
            'tip': Schema.string(),
          },
        ),
        maxItems: 8,
      ),
      'strengths': Schema.array(items: Schema.string(), maxItems: 3),
      'nextSteps': Schema.array(items: Schema.string(), maxItems: 3),
      'summary': Schema.string(),
    },
  );
}

/// Structured JSON schema matching `DiagnosisReport` (ARCHITECTURE §5).
Schema buildDiagnosisReportSchema() {
  return Schema.object(
    properties: {
      'headline': Schema.string(),
      'summary': Schema.string(),
      'defects': Schema.array(
        items: Schema.object(
          properties: {
            'category': Schema.enumString(
              enumValues: [
                'telaffuz',
                'vurgu',
                'tonlama',
                'durak',
                'hiz',
                'netlik',
                'akicilik',
                'ifade',
              ],
            ),
            'title': Schema.string(),
            'severity': Schema.enumString(
              enumValues: ['yuksek', 'orta', 'dusuk'],
            ),
            'examples': Schema.array(items: Schema.string(), maxItems: 4),
            'explanation': Schema.string(),
            'drill': Schema.string(),
          },
        ),
        maxItems: 8,
      ),
      'strengths': Schema.array(items: Schema.string(), maxItems: 3),
      'gaps': Schema.array(items: Schema.string(), maxItems: 5),
      'focusTags': Schema.array(items: Schema.string(), maxItems: 3),
      'recommendedModuleIds': Schema.array(items: Schema.string(), maxItems: 6),
    },
  );
}

/// Shown when the phone hears no speech in a recording; no AI call is made.
abstract final class SilentRecordingMessage {
  static const String text =
      'Kayıtta konuşma duyulmadı. Mikrofonu kapatmadığından emin olup '
      'tekrar kaydet.';
}

/// One Diksiyon Analizi text and its recording (null when skipped).
class PlacementRecording {
  const PlacementRecording({required this.exercise, this.audio});

  final Exercise exercise;
  final Uint8List? audio;
}

/// Scores per text and the report, from a single model call.
class PlacementAnalysis {
  const PlacementAnalysis({required this.results, required this.report});

  /// Keyed by exercise id. Skipped or silent texts are missing.
  final Map<String, EvaluationResult> results;
  final DiagnosisReport report;

  factory PlacementAnalysis.fromJson(
    Map<String, dynamic> json, {
    required Set<String> exerciseIds,
    Map<String, int> measuredWpm = const {},
  }) {
    final rawEvaluations = json['evaluations'];
    final rawReport = json['report'];
    if (rawEvaluations is! List) {
      throw const FormatException('Missing "evaluations"');
    }
    if (rawReport is! Map) {
      throw const FormatException('Missing "report"');
    }
    final results = <String, EvaluationResult>{};
    for (final item in rawEvaluations) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final id = map['id'];
      if (id is! String || !exerciseIds.contains(id)) continue;
      final result = EvaluationResult.fromJson({
        'transcript': '',
        'strengths': const <String>[],
        'nextSteps': const <String>[],
        'wpm': 0,
        ...map,
      });
      results[id] = measuredWpm[id] == null
          ? result
          : result.copyWith(wpm: measuredWpm[id]);
    }
    if (results.isEmpty) {
      throw const FormatException('No evaluation matched the recordings');
    }
    return PlacementAnalysis(
      results: results,
      report: DiagnosisReport.fromJson(Map<String, dynamic>.from(rawReport)),
    );
  }
}

Schema buildPlacementAnalysisSchema() {
  final report = buildDiagnosisReportSchema();
  return Schema.object(
    properties: {
      'evaluations': Schema.array(
        items: Schema.object(
          properties: {
            'id': Schema.string(),
            'overall': Schema.integer(minimum: 0, maximum: 100),
            'scores': Schema.object(
              properties: {
                for (final key in const [
                  'telaffuz',
                  'vurgu',
                  'tonlama',
                  'durak',
                  'hiz',
                  'netlik',
                  'akicilik',
                ])
                  key: Schema.integer(minimum: 0, maximum: 100),
              },
            ),
            'issues': Schema.array(
              items: Schema.object(
                properties: {
                  'word': Schema.string(),
                  'said': Schema.string(),
                  'correct': Schema.string(),
                  'type': Schema.string(),
                  'tip': Schema.string(),
                },
              ),
              maxItems: 3,
            ),
            'summary': Schema.string(),
          },
        ),
        maxItems: 3,
      ),
      'report': report,
    },
  );
}

/// Produces the Diksiyon Analizi report from the per-text evaluations.
abstract class DiagnosisService {
  /// Listens to all Diksiyon Analizi recordings and writes the scores and
  /// the report in one model call (was: one call per text + one report).
  Future<PlacementAnalysis> analyzePlacement({
    required String uid,
    required List<PlacementRecording> recordings,
    required int level,
    required List<CurriculumModule> modules,
  });

  Future<DiagnosisReport> diagnose({
    required String uid,
    required Map<String, EvaluationResult?> resultsByFormat,
    required double average,
    required String levelName,
    required List<CurriculumModule> modules,
  });
}

Schema buildTrainingPlanSchema() {
  return Schema.object(
    properties: {
      'weeks': Schema.array(
        items: Schema.object(
          properties: {
            'week': Schema.integer(minimum: 1, maximum: 4),
            'theme': Schema.string(),
            'goal': Schema.string(),
            'moduleIds': Schema.array(items: Schema.string()),
          },
        ),
        maxItems: 4,
      ),
      'weekGoal': Schema.string(),
      'days': Schema.array(
        items: Schema.object(
          properties: {
            'day': Schema.integer(minimum: 1, maximum: 7),
            'title': Schema.string(),
            'lessonIds': Schema.array(items: Schema.string()),
            'exerciseIds': Schema.array(items: Schema.string()),
            'minutes': Schema.integer(minimum: 5, maximum: 60),
            'note': Schema.string(),
          },
        ),
        maxItems: 7,
      ),
    },
  );
}

/// Builds the personal ders programı from the latest report (issue #7).
abstract class PlanService {
  Future<TrainingPlan> buildPlan({
    required String uid,
    required int level,
    required String levelName,
    required DiagnosisReport? report,
    required String recentSessions,
    required int minutesPerDay,
    required int weekNumber,
    required List<ProgramWeek> existingWeeks,
    required Curriculum curriculum,
  });
}

Schema buildNewsScriptSchema() {
  return Schema.object(
    properties: {
      'title': Schema.string(),
      'category': Schema.string(),
      'spot': Schema.string(),
      'body': Schema.array(items: Schema.string(), maxItems: 4),
      'wordCount': Schema.integer(),
      'estimatedSeconds': Schema.integer(),
      'pronunciationNotes': Schema.array(
        items: Schema.object(
          properties: {'word': Schema.string(), 'note': Schema.string()},
        ),
        maxItems: 6,
      ),
    },
  );
}

/// Writes fictional news texts for the Stüdyo teleprompter (issue #9).
abstract class NewsService {
  Future<NewsScript> newsScript({
    required String uid,
    required String category,
    required String length,
    required int level,
    String? focus,
  });
}

Schema buildCorrectionResultSchema() {
  return Schema.object(
    properties: {
      'original': Schema.string(),
      'corrected': Schema.string(),
      'changes': Schema.array(
        items: Schema.object(
          properties: {
            'from': Schema.string(),
            'to': Schema.string(),
            'reason': Schema.string(),
          },
        ),
        maxItems: 10,
      ),
      'anchorVersion': Schema.string(),
      'note': Schema.string(),
    },
  );
}

/// İfade Düzeltici (issue #10): typed text or a voice recording.
abstract class CorrectionService {
  Future<CorrectionResult> correctExpression({
    required String uid,
    String? text,
    Uint8List? audioBytes,
    int? audioDurationSeconds,
  });
}

abstract class AiService {
  Future<EvaluationResult> evaluate({
    required String uid,
    required Uint8List audioBytes,
    required Exercise exercise,
    required int userLevel,
    int? audioDurationSeconds,
  });
}

class FirebaseAiService
    implements
        AiService,
        DiagnosisService,
        PlanService,
        NewsService,
        CorrectionService {
  FirebaseAiService({
    required this.promptLoader,
    required this.consumeQuota,
    GenerateJsonFn? generateJson,
  }) : _generateJson = generateJson ?? _defaultGenerateJson;

  final PromptLoader promptLoader;
  final ConsumeQuotaFn consumeQuota;
  final GenerateJsonFn _generateJson;

  static Future<String?> _defaultGenerateJson(
    List<Content> content,
    Schema responseSchema,
  ) async {
    Object? lastError;
    for (final modelName in AiConfig.modelFallbacks) {
      final model = FirebaseAI.googleAI().generativeModel(
        model: modelName,
        generationConfig: GenerationConfig(
          responseMimeType: 'application/json',
          responseSchema: responseSchema,
          thinkingConfig: AiConfig.fastThinkingFor(modelName),
        ),
      );
      try {
        final response = await _withNetworkRetry(
          () => model.generateContent(content).timeout(AiConfig.requestTimeout),
        );
        return response.text;
      } on FirebaseAIException catch (e) {
        lastError = e;
        developer.log(
          'Model $modelName failed: ${e.message}',
          name: 'FirebaseAiService',
        );
        if (!AiConfig.shouldTryNextModel(e.message)) rethrow;
      } on TimeoutException catch (e) {
        lastError = e;
        developer.log('Model $modelName timed out', name: 'FirebaseAiService');
      }
    }
    throw lastError ?? const AiException('Model bulunamadı.');
  }

  /// Mobil ağda bağlantı kopması (ör. "Software caused connection abort")
  /// geçicidir; isteği kısa bir beklemeyle en fazla iki kez yeniler.
  static Future<T> _withNetworkRetry<T>(Future<T> Function() run) async {
    const delays = [Duration(milliseconds: 800), Duration(seconds: 2)];
    for (var attempt = 0; ; attempt++) {
      try {
        return await run();
      } catch (e) {
        if (attempt >= delays.length || !isTransientNetworkError(e)) rethrow;
        developer.log(
          'Ağ hatası, yeniden deneniyor (${attempt + 1}): $e',
          name: 'FirebaseAiService',
        );
        await Future<void>.delayed(delays[attempt]);
      }
    }
  }

  @visibleForTesting
  static bool isTransientNetworkError(Object e) {
    if (e is SocketException || e is HttpException) return true;
    final text = '${e.runtimeType} $e'.toLowerCase();
    return text.contains('clientexception') &&
            (text.contains('connection abort') ||
                text.contains('connection reset') ||
                text.contains('connection closed') ||
                text.contains('failed host lookup') ||
                text.contains('timed out')) ||
        text.contains('connection abort') ||
        text.contains('connection reset');
  }

  static String _technical(Object e) {
    if (!kDebugMode) return '';
    final text = e is FirebaseAIException ? e.message : e.toString();
    final short = text.length > 300 ? '${text.substring(0, 300)}…' : text;
    return '\n[Teknik ayrıntı: $short]';
  }

  @override
  Future<EvaluationResult> evaluate({
    required String uid,
    required Uint8List audioBytes,
    required Exercise exercise,
    required int userLevel,
    int? audioDurationSeconds,
  }) async {
    if (audioBytes.isEmpty) {
      throw const AiException('Ses kaydı boş görünüyor. Lütfen tekrar kaydet.');
    }
    if (audioDurationSeconds != null &&
        audioDurationSeconds > AiConfig.maxAudioSeconds) {
      throw const AudioTooLongException();
    }

    // Measured on the phone; a silent recording never reaches the model.
    final prepared = SpeechAnalyzer.prepare(
      audioBytes,
      referenceText: _referenceText(exercise),
    );
    if (prepared != null && prepared.metrics.isSilent) {
      throw const AiException(SilentRecordingMessage.text);
    }

    final allowed = await _checkQuota(uid);
    if (!allowed) {
      throw const DailyLimitReachedException();
    }

    final prompt = await promptLoader.load('evaluate', {
      'type': exercise.type.name,
      'text': exercise.text,
      'focus': exercise.focus.isEmpty ? null : exercise.focus.join(', '),
      'level': userLevel.toString(),
      'targetWpm': exercise.targetWpm?.toString(),
      'measured': prepared?.metrics.toPromptText(),
    });

    final content = [
      Content.multi([
        TextPart(prompt),
        InlineDataPart('audio/wav', prepared?.audio ?? audioBytes),
      ]),
    ];
    final schema = buildEvaluationResultSchema();

    final result = await _generateAndParseWithRetry<EvaluationResult>(
      content: content,
      schema: schema,
      parse: EvaluationResult.fromJson,
    );
    final measuredWpm = prepared?.metrics.wpm;
    return measuredWpm == null ? result : result.copyWith(wpm: measuredWpm);
  }

  static String? _referenceText(Exercise exercise) =>
      exercise.type == ExerciseType.free ? null : exercise.text;

  @override
  Future<PlacementAnalysis> analyzePlacement({
    required String uid,
    required List<PlacementRecording> recordings,
    required int level,
    required List<CurriculumModule> modules,
  }) async {
    final prepared = <({PlacementRecording rec, PreparedSpeech? speech})>[];
    for (final rec in recordings) {
      final audio = rec.audio;
      if (audio == null || audio.isEmpty) continue;
      final speech = SpeechAnalyzer.prepare(
        audio,
        referenceText: _referenceText(rec.exercise),
      );
      if (speech != null && speech.metrics.isSilent) continue;
      prepared.add((rec: rec, speech: speech));
    }
    if (prepared.isEmpty) {
      throw const AiException(SilentRecordingMessage.text);
    }

    final allowed = await _checkQuota(uid);
    if (!allowed) {
      throw const DailyLimitReachedException();
    }

    final lines = <String>[];
    var n = 0;
    for (final rec in recordings) {
      final e = rec.exercise;
      final entry = prepared.where((p) => p.rec == rec).firstOrNull;
      final head = '${e.format ?? e.type.name} (id: ${e.id})';
      if (entry == null) {
        lines.add('- $head: kayıt yok (atlandı).');
        continue;
      }
      n++;
      lines.add(
        '- Ek ses $n → $head\n'
        '  Metin: ${(e.text ?? '').replaceAll('\n', ' ')}\n'
        '  Odak: ${e.focus.isEmpty ? '-' : e.focus.join(', ')}\n'
        '  Telefonun ölçümü: ${entry.speech?.metrics.toPromptText() ?? '-'}',
      );
    }

    final prompt = await promptLoader.load('placement_analysis', {
      'recordings': lines.join('\n'),
      'level': level.toString(),
      'modules': modules
          .map((m) => '- ${m.id}: ${m.title} — ${m.summary}')
          .join('\n'),
    });

    final content = [
      Content.multi([
        TextPart(prompt),
        for (final p in prepared)
          InlineDataPart('audio/wav', p.speech?.audio ?? p.rec.audio!),
      ]),
    ];

    final knownIds = modules.map((m) => m.id).toSet();
    return _generateAndParseWithRetry<PlacementAnalysis>(
      content: content,
      schema: buildPlacementAnalysisSchema(),
      parse: (json) {
        final analysis = PlacementAnalysis.fromJson(
          json,
          exerciseIds: prepared.map((p) => p.rec.exercise.id).toSet(),
          measuredWpm: {
            for (final p in prepared)
              if (p.speech?.metrics.wpm != null)
                p.rec.exercise.id: p.speech!.metrics.wpm!,
          },
        );
        return PlacementAnalysis(
          results: analysis.results,
          report: analysis.report.withKnownModules(knownIds),
        );
      },
    );
  }

  @override
  Future<DiagnosisReport> diagnose({
    required String uid,
    required Map<String, EvaluationResult?> resultsByFormat,
    required double average,
    required String levelName,
    required List<CurriculumModule> modules,
  }) async {
    final allowed = await _checkQuota(uid);
    if (!allowed) {
      throw const DailyLimitReachedException();
    }

    String compact(EvaluationResult? r) {
      if (r == null) return 'Kayıt yok (atlandı).';
      return jsonEncode({
        'overall': r.overall,
        'scores': r.scores.toJson(),
        'wpm': r.wpm,
        'transcript': r.transcript,
        'issues': r.issues.map((i) => i.toJson()).toList(),
        'summary': r.summary,
      });
    }

    final prompt = await promptLoader.load('diagnosis', {
      'anlati': compact(resultsByFormat['anlati']),
      'haber': compact(resultsByFormat['haber']),
      'tekerleme': compact(resultsByFormat['tekerleme']),
      'average': average.toStringAsFixed(0),
      'levelName': levelName,
      'modules': modules
          .map((m) => '- ${m.id}: ${m.title} — ${m.summary}')
          .join('\n'),
    });

    final report = await _generateAndParseWithRetry<DiagnosisReport>(
      content: [Content.text(prompt)],
      schema: buildDiagnosisReportSchema(),
      parse: DiagnosisReport.fromJson,
    );
    return report.withKnownModules(modules.map((m) => m.id).toSet());
  }

  @override
  Future<TrainingPlan> buildPlan({
    required String uid,
    required int level,
    required String levelName,
    required DiagnosisReport? report,
    required String recentSessions,
    required int minutesPerDay,
    required int weekNumber,
    required List<ProgramWeek> existingWeeks,
    required Curriculum curriculum,
  }) async {
    final allowed = await _checkQuota(uid);
    if (!allowed) {
      throw const DailyLimitReachedException();
    }
    final prompt = await promptLoader.load('plan', {
      'level': level.toString(),
      'levelName': levelName,
      'report': report == null ? null : jsonEncode(report.toJson()),
      'recentSessions': recentSessions,
      'minutesPerDay': minutesPerDay.toString(),
      'weekNumber': weekNumber.toString(),
      'existingWeeks': existingWeeks.isEmpty
          ? null
          : jsonEncode(existingWeeks.map((w) => w.toJson()).toList()),
      'catalog': curriculum.catalogForPrompt(),
    });
    final lessons = [for (final m in curriculum.modules) ...m.lessons];
    final plan = await _generateAndParseWithRetry<TrainingPlan>(
      content: [Content.text(prompt)],
      schema: buildTrainingPlanSchema(),
      parse: (json) => TrainingPlan.fromAiJson(
        json,
        knownModuleIds: curriculum.modules.map((m) => m.id).toSet(),
        knownLessonIds: lessons.map((l) => l.id).toSet(),
        knownExerciseIds: {
          for (final l in lessons) ...l.exercises.map((e) => e.id),
        },
      ),
    );
    // Keep the original 4-week skeleton when extending an existing program.
    if (existingWeeks.isNotEmpty) {
      return TrainingPlan(
        weeks: existingWeeks,
        weekGoal: plan.weekGoal,
        days: plan.days,
      );
    }
    return plan;
  }

  @override
  Future<NewsScript> newsScript({
    required String uid,
    required String category,
    required String length,
    required int level,
    String? focus,
  }) async {
    final allowed = await _checkQuota(uid);
    if (!allowed) {
      throw const DailyLimitReachedException();
    }
    final prompt = await promptLoader.load('news_script', {
      'category': category,
      'length': length,
      'level': level.toString(),
      'focus': focus,
    });
    return _generateAndParseWithRetry<NewsScript>(
      content: [Content.text(prompt)],
      schema: buildNewsScriptSchema(),
      parse: NewsScript.fromJson,
    );
  }

  @override
  Future<CorrectionResult> correctExpression({
    required String uid,
    String? text,
    Uint8List? audioBytes,
    int? audioDurationSeconds,
  }) async {
    final typed = text?.trim() ?? '';
    final hasAudio = audioBytes != null && audioBytes.isNotEmpty;
    if (typed.isEmpty && !hasAudio) {
      throw const AiException('Önce bir cümle yaz ya da söyle.');
    }
    if (hasAudio &&
        audioDurationSeconds != null &&
        audioDurationSeconds > AiConfig.maxAudioSeconds) {
      throw const AudioTooLongException();
    }
    final allowed = await _checkQuota(uid);
    if (!allowed) {
      throw const DailyLimitReachedException();
    }
    final prompt = await promptLoader.load('correct', {
      'text': hasAudio ? '(ekteki ses kaydı)' : typed,
    });
    final content = [
      hasAudio
          ? Content.multi([
              TextPart(prompt),
              InlineDataPart('audio/wav', audioBytes),
            ])
          : Content.text(prompt),
    ];
    final result = await _generateAndParseWithRetry<CorrectionResult>(
      content: content,
      schema: buildCorrectionResultSchema(),
      parse: CorrectionResult.fromJson,
    );
    return result.copyWith(spoken: hasAudio, createdAt: DateTime.now());
  }

  Future<bool> _checkQuota(String uid) async {
    try {
      return await consumeQuota(uid, limit: AiConfig.dailyLimit);
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable') {
        throw const AiException(
          'İnternet bağlantısı kurulamadı. Lütfen bağlantını kontrol edip tekrar dene.',
        );
      }
      throw const AiException(
        'Günlük kullanım hakkı kontrol edilemedi. Lütfen tekrar dene.',
      );
    } on SocketException {
      throw const AiException(
        'İnternet bağlantısı kurulamadı. Lütfen bağlantını kontrol edip tekrar dene.',
      );
    }
  }

  Future<T> _generateAndParseWithRetry<T>({
    required List<Content> content,
    required Schema schema,
    required T Function(Map<String, dynamic> json) parse,
  }) async {
    Object? lastParseError;

    for (var attempt = 0; attempt < 2; attempt++) {
      final rawText = await _callModel(content, schema);
      try {
        final decoded = _decodeJsonObject(rawText);
        return parse(decoded);
      } on FormatException catch (e) {
        lastParseError = e;
        // Retry once on invalid JSON or schema mismatch per ARCHITECTURE §9.
      }
    }

    assert(lastParseError != null);
    throw const AiException(
      'Değerlendirme yanıtı işlenemedi. Lütfen tekrar dene.',
    );
  }

  Future<String?> _callModel(List<Content> content, Schema schema) async {
    try {
      return await _generateJson(content, schema);
    } on QuotaExceeded catch (e) {
      throw AiException(
        'Yapay zekâ servisi şu an yoğun. Lütfen biraz sonra tekrar dene.'
        '${_technical(e)}',
      );
    } on FirebaseAIException catch (e) {
      developer.log('AI call failed: ${e.message}', name: 'FirebaseAiService');
      throw AiException(
        'Yapay zekâ değerlendirmesi alınamadı. İnternet bağlantını kontrol edip tekrar dene.'
        '${_technical(e)}',
      );
    } on SocketException {
      throw const AiException(
        'İnternet bağlantısı kurulamadı. Lütfen bağlantını kontrol edip tekrar dene.',
      );
    } on AiException {
      rethrow;
    } catch (e) {
      developer.log('AI call failed: $e', name: 'FirebaseAiService');
      throw AiException(
        'Değerlendirme sırasında beklenmeyen bir hata oluştu. Lütfen tekrar dene.'
        '${_technical(e)}',
      );
    }
  }

  Map<String, dynamic> _decodeJsonObject(String? rawText) {
    if (rawText == null || rawText.trim().isEmpty) {
      throw const FormatException('Empty response from model');
    }
    var cleaned = rawText.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }
    final decoded = jsonDecode(cleaned);
    if (decoded is! Map) {
      throw const FormatException('Model output is not a JSON object');
    }
    return Map<String, dynamic>.from(decoded);
  }
}

final _firebaseAiServiceProvider = Provider<FirebaseAiService>((ref) {
  final userRepository = ref.watch(userRepositoryProvider);
  return FirebaseAiService(
    promptLoader: ref.watch(promptLoaderProvider),
    consumeQuota: userRepository.consumeDailyAiQuota,
  );
});

final aiServiceProvider = Provider<AiService>((ref) {
  return ref.watch(_firebaseAiServiceProvider);
});

final diagnosisServiceProvider = Provider<DiagnosisService>((ref) {
  return ref.watch(_firebaseAiServiceProvider);
});

final planServiceProvider = Provider<PlanService>((ref) {
  return ref.watch(_firebaseAiServiceProvider);
});

final newsServiceProvider = Provider<NewsService>((ref) {
  return ref.watch(_firebaseAiServiceProvider);
});

final correctionServiceProvider = Provider<CorrectionService>((ref) {
  return ref.watch(_firebaseAiServiceProvider);
});
