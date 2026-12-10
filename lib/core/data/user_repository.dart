import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_service.dart';
import 'models/evaluation_result.dart';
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
    final diffDays = DateTime.utc(todayDate.year, todayDate.month, todayDate.day)
        .difference(DateTime.utc(lastDate.year, lastDate.month, lastDate.day))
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

class UserRepository {
  UserRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) {
    return _firestore.collection('users').doc(uid);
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
      final currentDate =
          rawDailyAi is Map ? (rawDailyAi['date'] as String? ?? '') : '';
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
  /// updates `streak` and `lastPracticeDate` on `users/{uid}`.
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

      transaction.set(sessionRef, sessionPayload);

      if (snapshot.exists) {
        transaction.update(userRef, {
          'streak': nextStreak,
          'lastPracticeDate': today,
        });
      } else {
        final initial = buildInitialUserData(uid: uid);
        initial['streak'] = nextStreak;
        initial['lastPracticeDate'] = today;
        transaction.set(userRef, initial);
      }
    });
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
