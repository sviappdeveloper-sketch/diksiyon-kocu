import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_service.dart';
import '../../features/onboarding/level_quiz.dart';
import 'level_calculator.dart';
import 'models/curriculum.dart';
import 'models/evaluation_result.dart';
import 'models/diagnosis_report.dart';
import 'models/training_plan.dart';
import 'models/user_profile.dart';

/// Returns the current date in `Europe/Istanbul` (UTC+3, no DST) as `YYYY-MM-DD`.
String istanbulDateString([DateTime? now]) {
  final utc = (now ?? DateTime.now()).toUtc();
  final istanbul = utc.add(const Duration(hours: 3));
  final y = istanbul.year.toString().padLeft(4, '0');
  final m = istanbul.month.toString().padLeft(2, '0');
  final d = istanbul.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Computes the next `{date, count}` for `dailyAi`, or returns `null` if the
/// daily limit has already been reached for [today].
({String date, int count})? computeNextDailyAi({
  required String currentDate,
  required int currentCount,
  required String today,
  required int limit,
}) {
  if (currentDate == today) {
    if (currentCount >= limit) return null;
    return (date: today, count: currentCount + 1);
  }
  if (limit <= 0) return null;
  return (date: today, count: 1);
}

/// Updates the user's daily practice streak at most once per calendar day.
int computeNextStreak({
  required int currentStreak,
  required String lastPracticeDate,
  required String today,
}) {
  if (lastPracticeDate == today) {
    return currentStreak > 0 ? currentStreak : 1;
  }

  final todayDate = DateTime.tryParse(today);
  final lastDate = DateTime.tryParse(lastPracticeDate);
  if (todayDate != null && lastDate != null) {
    final diffDays =
        DateTime.utc(todayDate.year, todayDate.month, todayDate.day)
            .difference(
              DateTime.utc(lastDate.year, lastDate.month, lastDate.day),
            )
            .inDays;
    if (diffDays == 1) {
      return currentStreak + 1;
    }
  }
  return 1;
}

final userRepositoryProvider = Provider<UserRepository>((ref) {
  return UserRepository(FirebaseFirestore.instance);
});

final currentUserProfileProvider = StreamProvider<UserProfile?>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) {
    return Stream<UserProfile?>.value(null);
  }
  return ref.watch(userRepositoryProvider).watchUser(user.uid);
});

/// A saved Diksiyon Analizi report of the signed-in user.
/// The signed-in user's current ders programı.
final planProvider = StreamProvider<TrainingPlan?>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream<TrainingPlan?>.value(null);
  return ref.watch(userRepositoryProvider).watchPlan(user.uid);
});

final reportProvider = StreamProvider.family<SavedReport?, String>((
  ref,
  reportId,
) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream<SavedReport?>.value(null);
  return ref.watch(userRepositoryProvider).watchReport(user.uid, reportId);
});

/// Last 60 evaluated sessions (newest first) for the İlerleme tab.
final recentSessionsProvider = StreamProvider<List<SessionSummary>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(const <SessionSummary>[]);
  return ref.watch(userRepositoryProvider).watchRecentSessions(user.uid);
});

/// A compact view of `users/{uid}/sessions/{id}` for progress charts.
class SessionSummary {
  const SessionSummary({
    required this.createdAt,
    required this.exerciseId,
    required this.lessonId,
    required this.overall,
    required this.scores,
    required this.issueWords,
  });

  final DateTime? createdAt;
  final String exerciseId;
  final String? lessonId;
  final int overall;
  final Map<String, int> scores;
  final List<String> issueWords;

  bool get isPlacement => lessonId == 'placement';

  factory SessionSummary.fromFirestore(Map<String, dynamic> d) {
    final created = d['createdAt'];
    final rawScores = d['scores'];
    final rawWords = d['issueWords'];
    return SessionSummary(
      createdAt: created is Timestamp
          ? created.toDate()
          : created is DateTime
          ? created
          : null,
      exerciseId: d['exerciseId'] as String? ?? '',
      lessonId: d['lessonId'] as String?,
      overall: (d['overall'] as num?)?.round() ?? 0,
      scores: rawScores is Map
          ? {
              for (final e in rawScores.entries)
                if (e.value is num) e.key.toString(): (e.value as num).round(),
            }
          : const {},
      issueWords: rawWords is List
          ? rawWords.whereType<String>().toList(growable: false)
          : const [],
    );
  }
}

class UserRepository {
  UserRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) {
    return _firestore.collection('users').doc(uid);
  }

  CollectionReference<Map<String, dynamic>> _reportsCol(String uid) {
    return _userDoc(uid).collection('reports');
  }

  Stream<SavedReport?> watchReport(String uid, String reportId) {
    return _reportsCol(uid).doc(reportId).snapshots().map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return null;
      final normalized = Map<String, dynamic>.from(data);
      final created = normalized['createdAt'];
      if (created is Timestamp) normalized['createdAt'] = created.toDate();
      return SavedReport.fromJson(snapshot.id, normalized);
    });
  }

  DocumentReference<Map<String, dynamic>> _planDoc(String uid) {
    return _userDoc(uid).collection('plans').doc('current');
  }

  Stream<TrainingPlan?> watchPlan(String uid) {
    return _planDoc(uid).snapshots().map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return null;
      return TrainingPlan.fromFirestore(data);
    });
  }

  Future<TrainingPlan?> getPlan(String uid) async {
    final snapshot = await _planDoc(uid).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return TrainingPlan.fromFirestore(data);
  }

  Future<void> savePlan(String uid, TrainingPlan plan) {
    return _planDoc(
      uid,
    ).set({...plan.toFirestore(), 'createdAt': FieldValue.serverTimestamp()});
  }

  /// Ticks an exercise as done today in the current program (no-op if the
  /// user has no program yet).
  Future<void> markExerciseDone(
    String uid,
    String exerciseId, {
    DateTime? now,
  }) async {
    final today = istanbulDateString(now);
    try {
      await _planDoc(uid).update({
        'done.$today': FieldValue.arrayUnion([exerciseId]),
      });
    } on FirebaseException catch (e) {
      if (e.code != 'not-found') rethrow;
    }
  }

  /// Marks a whole lesson as finished: records it on
  /// `users/{uid}.completedLessons` and ticks its exercises in the program.
  Future<void> completeLesson(
    String uid,
    String lessonId, {
    List<String> exerciseIds = const [],
    DateTime? now,
  }) async {
    final today = istanbulDateString(now);
    await _userDoc(uid).set({
      'completedLessons': {lessonId: today},
    }, SetOptions(merge: true));
    if (exerciseIds.isEmpty) return;
    try {
      await _planDoc(uid).update({
        'done.$today': FieldValue.arrayUnion(exerciseIds),
      });
    } on FirebaseException catch (e) {
      if (e.code != 'not-found') rethrow;
    }
  }

  Stream<List<SessionSummary>> watchRecentSessions(String uid) {
    return _sessionsCol(uid)
        .orderBy('createdAt', descending: true)
        .limit(60)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => SessionSummary.fromFirestore(doc.data()))
              .toList(growable: false),
        );
  }

  /// Compact text of the last 10 sessions for the plan prompt.
  Future<String> recentSessionsSummary(String uid) async {
    final snap = await _sessionsCol(uid)
        .orderBy('createdAt', descending: true)
        .limit(10)
        .get();
    if (snap.docs.isEmpty) return '-';
    return snap.docs
        .map((doc) {
          final d = doc.data();
          final scores = d['scores'];
          var weakest = '';
          if (scores is Map) {
            final entries =
                scores.entries
                    .where((e) => e.value is num)
                    .map(
                      (e) =>
                          MapEntry(e.key.toString(), (e.value as num).toInt()),
                    )
                    .toList()
                  ..sort((a, b) => a.value.compareTo(b.value));
            weakest = entries
                .take(2)
                .map((e) => '${e.key}=${e.value}')
                .join(', ');
          }
          return '${d['exerciseId']}: ${d['overall']} ($weakest)';
        })
        .join('\n');
  }

  CollectionReference<Map<String, dynamic>> _sessionsCol(String uid) {
    return _userDoc(uid).collection('sessions');
  }

  /// Builds the initial `users/{uid}` document payload per ARCHITECTURE §7.
  static Map<String, dynamic> buildInitialUserData({
    required String uid,
    String? displayName,
    String? photoUrl,
    Object? createdAt,
  }) {
    final profile = UserProfile.initial(
      uid: uid,
      displayName: displayName,
      photoUrl: photoUrl,
    );
    return profile.toJson(
      createdAtValue: createdAt ?? FieldValue.serverTimestamp(),
    );
  }

  /// Builds a `users/{uid}/sessions/{autoId}` document payload per ARCHITECTURE §7.
  static Map<String, dynamic> buildSessionData({
    required String exerciseId,
    String? lessonId,
    required String type,
    required EvaluationResult result,
    Object? createdAt,
  }) {
    final issueWords = result.issues
        .map((issue) => issue.word.trim())
        .where((word) => word.isNotEmpty)
        .take(10)
        .toList(growable: false);

    return {
      'createdAt': createdAt ?? FieldValue.serverTimestamp(),
      'exerciseId': exerciseId,
      'lessonId': lessonId,
      'type': type,
      'overall': result.overall,
      'scores': result.scores.toJson(),
      'wpm': result.wpm,
      'issueWords': issueWords,
      'summary': result.summary,
    };
  }

  /// Creates `users/{uid}` if it does not exist yet. Existing user documents
  /// are left untouched so progress is preserved across sign-ins.
  Future<void> ensureUserDocument({
    required String uid,
    String? displayName,
    String? photoUrl,
  }) async {
    final docRef = _userDoc(uid);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) {
        transaction.set(
          docRef,
          buildInitialUserData(
            uid: uid,
            displayName: displayName,
            photoUrl: photoUrl,
          ),
        );
      }
    });
  }

  /// Atomically checks and increments `users/{uid}.dailyAi` for the current
  /// Europe/Istanbul date. Returns `true` if the call is allowed, or `false`
  /// if [limit] has already been reached today.
  Future<bool> consumeDailyAiQuota(
    String uid, {
    required int limit,
    DateTime? now,
  }) async {
    final today = istanbulDateString(now);
    final docRef = _userDoc(uid);

    return _firestore.runTransaction<bool>((transaction) async {
      final snapshot = await transaction.get(docRef);
      final data = snapshot.data();
      final rawDailyAi = data?['dailyAi'];
      final currentDate = rawDailyAi is Map
          ? (rawDailyAi['date'] as String? ?? '')
          : '';
      final currentCount = rawDailyAi is Map
          ? ((rawDailyAi['count'] as num?)?.toInt() ?? 0)
          : 0;

      final next = computeNextDailyAi(
        currentDate: currentDate,
        currentCount: currentCount,
        today: today,
        limit: limit,
      );
      if (next == null) {
        return false;
      }

      if (snapshot.exists) {
        transaction.update(docRef, {
          'dailyAi': {'date': next.date, 'count': next.count},
        });
      } else {
        final initial = buildInitialUserData(uid: uid);
        initial['dailyAi'] = {'date': next.date, 'count': next.count};
        transaction.set(docRef, initial);
      }
      return true;
    });
  }

  /// Saves an evaluated session under `users/{uid}/sessions/{autoId}` and
  /// updates `streak`, `lastPracticeDate`, `level`, and `levelScore` on
  /// `users/{uid}` using [LevelCalculator].
  Future<void> saveSession({
    required String uid,
    required String exerciseId,
    String? lessonId,
    required String type,
    required EvaluationResult result,
    DateTime? now,
  }) async {
    final today = istanbulDateString(now);
    final userRef = _userDoc(uid);
    final sessionRef = _sessionsCol(uid).doc();
    final sessionPayload = buildSessionData(
      exerciseId: exerciseId,
      lessonId: lessonId,
      type: type,
      result: result,
    );

    final priorSnap = await _sessionsCol(uid)
        .orderBy('createdAt', descending: true)
        .limit(LevelCalculator.rollingWindowSize - 1)
        .get();
    final recentScores = <int>[
      result.overall,
      for (final doc in priorSnap.docs)
        ((doc.data()['overall'] as num?)?.round() ?? 0),
    ];

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(userRef);
      final data = snapshot.data();
      final currentStreak = (data?['streak'] as num?)?.toInt() ?? 0;
      final lastPracticeDate = (data?['lastPracticeDate'] as String?) ?? '';
      final currentLevel = (data?['level'] as num?)?.toInt() ?? 1;
      final lastLevelUpDate = data?['lastLevelUpDate'] as String?;

      final nextStreak = computeNextStreak(
        currentStreak: currentStreak,
        lastPracticeDate: lastPracticeDate,
        today: today,
      );
      final levelUpdate = LevelCalculator.updateAfterSession(
        currentLevel: currentLevel,
        lastLevelUpDate: lastLevelUpDate,
        recentOverallScores: recentScores,
        today: today,
      );

      transaction.set(sessionRef, sessionPayload);

      final userUpdate = <String, dynamic>{
        'streak': nextStreak,
        'lastPracticeDate': today,
        'level': levelUpdate.level,
        'levelScore': levelUpdate.levelScore,
        if (levelUpdate.lastLevelUpDate != null)
          'lastLevelUpDate': levelUpdate.lastLevelUpDate,
      };

      if (snapshot.exists) {
        transaction.update(userRef, userUpdate);
      } else {
        final initial = buildInitialUserData(uid: uid);
        initial.addAll(userUpdate);
        transaction.set(userRef, initial);
      }
    });

    try {
      await markExerciseDone(uid, exerciseId, now: now);
    } catch (_) {
      // Ticking the program must never fail the saved session.
    }
  }

  /// Updates the user's daily practice target (`10 | 15 | 20 | 30`).
  Future<void> saveMinutesPerDay(String uid, int minutesPerDay) async {
    final userRef = _userDoc(uid);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(userRef);
      if (snapshot.exists) {
        transaction.update(userRef, {'minutesPerDay': minutesPerDay});
      } else {
        final initial = buildInitialUserData(uid: uid);
        initial['minutesPerDay'] = minutesPerDay;
        transaction.set(userRef, initial);
      }
    });
  }

  /// Saves all placement test items as sessions and updates `level`,
  /// `levelScore`, `weaknesses`, `placementDone`, `streak`, and
  /// `lastPracticeDate` on `users/{uid}`.
  /// Saves the Diksiyon Analizi: sessions, report document and user level.
  /// Returns the new report id.
  Future<String> completePlacement({
    required String uid,
    required List<({Exercise exercise, EvaluationResult? result})> items,
    required PlacementSummary summary,
    DiagnosisReport? report,
    DateTime? now,
  }) async {
    final today = istanbulDateString(now);
    final userRef = _userDoc(uid);
    final reportRef = _reportsCol(uid).doc();

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(userRef);
      final data = snapshot.data();
      final currentStreak = (data?['streak'] as num?)?.toInt() ?? 0;
      final lastPracticeDate = (data?['lastPracticeDate'] as String?) ?? '';
      final nextStreak = computeNextStreak(
        currentStreak: currentStreak,
        lastPracticeDate: lastPracticeDate,
        today: today,
      );

      for (final item in items) {
        final effectiveResult =
            item.result ?? LevelCalculator.skippedPlacementResult();
        final sessionRef = _sessionsCol(uid).doc();
        transaction.set(
          sessionRef,
          buildSessionData(
            exerciseId: item.exercise.id,
            lessonId: 'placement',
            type: item.exercise.type.name,
            result: effectiveResult,
          ),
        );
      }

      transaction.set(reportRef, {
        'createdAt': FieldValue.serverTimestamp(),
        'average': summary.levelScore,
        'level': summary.level,
        'scoreAverages': summary.scoreAverages,
        if (report != null) 'report': report.toJson(),
        'evaluations': [
          for (final item in items)
            {
              'exerciseId': item.exercise.id,
              'format': item.exercise.format,
              'overall': item.result?.overall,
              'summary': item.result?.summary,
            },
        ],
      });

      final placementUpdate = <String, dynamic>{
        'level': summary.level,
        'levelScore': summary.levelScore,
        'weaknesses': (report != null && report.focusTags.isNotEmpty)
            ? report.focusTags
            : summary.weaknesses,
        'placementDone': true,
        'lastReportId': reportRef.id,
        'streak': nextStreak,
        'lastPracticeDate': today,
        'lastLevelUpDate': today,
      };

      if (snapshot.exists) {
        transaction.update(userRef, placementUpdate);
      } else {
        final initial = buildInitialUserData(uid: uid);
        initial.addAll(placementUpdate);
        transaction.set(userRef, initial);
      }
    });
    return reportRef.id;
  }

  /// Stores the Seviye Belirleme result on `users/{uid}.levelQuiz`.
  Future<void> saveLevelQuiz(String uid, LevelQuizResult result) async {
    await _userDoc(uid).set({
      'levelQuiz': {
        ...result.toJson(),
        'completedAt': FieldValue.serverTimestamp(),
      },
      if (result.goal != null) 'goal': result.goal,
    }, SetOptions(merge: true));
  }

  /// Records that the user accepted sending recordings to the AI coach.
  Future<void> saveAiConsent(String uid) async {
    await _userDoc(uid).set({
      'aiConsentAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Subcollections under `users/{uid}`; all are removed on account
  /// deletion.
  static const List<String> userSubcollections = [
    'sessions',
    'reports',
    'plans',
  ];

  /// Permanently deletes every document of the user (account deletion,
  /// App Store 5.1.1(v) / Google Play account deletion policy).
  Future<void> deleteAllUserData(String uid) async {
    for (final name in userSubcollections) {
      final col = _userDoc(uid).collection(name);
      while (true) {
        final page = await col.limit(300).get();
        if (page.docs.isEmpty) break;
        final batch = _firestore.batch();
        for (final doc in page.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
        if (page.docs.length < 300) break;
      }
    }
    await _userDoc(uid).delete();
  }

  Future<UserProfile?> getUser(String uid) async {
    final snapshot = await _userDoc(uid).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) {
      return null;
    }
    return _fromFirestore(uid, data);
  }

  Stream<UserProfile?> watchUser(String uid) {
    return _userDoc(uid).snapshots().map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        return null;
      }
      return _fromFirestore(uid, data);
    });
  }

  UserProfile _fromFirestore(String uid, Map<String, dynamic> data) {
    final normalized = Map<String, dynamic>.from(data);
    final rawCreatedAt = normalized['createdAt'];
    if (rawCreatedAt is Timestamp) {
      normalized['createdAt'] = rawCreatedAt.toDate();
    }
    return UserProfile.fromJson(uid, normalized);
  }
}
