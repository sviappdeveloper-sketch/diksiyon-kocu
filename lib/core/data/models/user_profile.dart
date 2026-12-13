import '../../../features/onboarding/level_quiz.dart';

class DailyAiUsage {
  const DailyAiUsage({required this.date, required this.count});

  const DailyAiUsage.empty() : date = '', count = 0;

  final String date;
  final int count;

  factory DailyAiUsage.fromJson(Map<String, dynamic> json) {
    return DailyAiUsage(
      date: (json['date'] as String?) ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {'date': date, 'count': count};
}

class UserProfile {
  const UserProfile({
    required this.uid,
    this.displayName,
    this.photoUrl,
    this.createdAt,
    required this.level,
    required this.levelScore,
    required this.weaknesses,
    required this.streak,
    required this.lastPracticeDate,
    this.lastLevelUpDate,
    required this.placementDone,
    this.lastReportId,
    required this.minutesPerDay,
    required this.dailyAi,
    this.levelQuiz,
    this.completedLessons = const {},
  });

  factory UserProfile.initial({
    required String uid,
    String? displayName,
    String? photoUrl,
    DateTime? createdAt,
    bool placementDone = false,
  }) {
    return UserProfile(
      uid: uid,
      displayName: displayName,
      photoUrl: photoUrl,
      createdAt: createdAt,
      level: 1,
      levelScore: 0,
      weaknesses: const [],
      streak: 0,
      lastPracticeDate: '',
      lastLevelUpDate: null,
      placementDone: placementDone,
      minutesPerDay: 15,
      dailyAi: const DailyAiUsage.empty(),
    );
  }

  final String uid;
  final String? displayName;
  final String? photoUrl;
  final DateTime? createdAt;
  final int level;
  final double levelScore;
  final List<String> weaknesses;
  final int streak;
  final String lastPracticeDate;
  final String? lastLevelUpDate;
  final bool placementDone;
  final String? lastReportId;
  final int minutesPerDay;
  final DailyAiUsage dailyAi;

  /// Seviye Belirleme (multiple-choice + listening) result, if taken.
  final LevelQuizResult? levelQuiz;

  /// lessonId → 'YYYY-MM-DD' the user pressed "Dersi tamamla".
  final Map<String, String> completedLessons;

  factory UserProfile.fromJson(String uid, Map<String, dynamic> json) {
    final rawCreatedAt = json['createdAt'];
    DateTime? createdAt;
    if (rawCreatedAt is DateTime) {
      createdAt = rawCreatedAt;
    } else if (rawCreatedAt is String) {
      createdAt = DateTime.tryParse(rawCreatedAt);
    }

    final rawWeaknesses = json['weaknesses'];
    final weaknesses = rawWeaknesses is List
        ? rawWeaknesses.whereType<String>().toList(growable: false)
        : const <String>[];

    final rawDailyAi = json['dailyAi'];
    final dailyAi = rawDailyAi is Map<String, dynamic>
        ? DailyAiUsage.fromJson(rawDailyAi)
        : rawDailyAi is Map
        ? DailyAiUsage.fromJson(Map<String, dynamic>.from(rawDailyAi))
        : const DailyAiUsage.empty();

    return UserProfile(
      uid: uid,
      displayName: json['displayName'] as String?,
      photoUrl: json['photoUrl'] as String?,
      createdAt: createdAt,
      level: (json['level'] as num?)?.toInt() ?? 1,
      levelScore: (json['levelScore'] as num?)?.toDouble() ?? 0,
      weaknesses: weaknesses,
      streak: (json['streak'] as num?)?.toInt() ?? 0,
      lastPracticeDate: (json['lastPracticeDate'] as String?) ?? '',
      lastLevelUpDate: json['lastLevelUpDate'] as String?,
      placementDone: (json['placementDone'] as bool?) ?? false,
      lastReportId: json['lastReportId'] as String?,
      minutesPerDay: (json['minutesPerDay'] as num?)?.toInt() ?? 15,
      dailyAi: dailyAi,
      levelQuiz: LevelQuizResult.fromJson(json['levelQuiz']),
      completedLessons: json['completedLessons'] is Map
          ? {
              for (final e in (json['completedLessons'] as Map).entries)
                if (e.value is String) e.key.toString(): e.value as String,
            }
          : const {},
    );
  }

  Map<String, dynamic> toJson({Object? createdAtValue}) {
    return {
      'displayName': displayName,
      'photoUrl': photoUrl,
      'createdAt': createdAtValue ?? createdAt?.toIso8601String(),
      'level': level,
      'levelScore': levelScore,
      'weaknesses': weaknesses,
      'streak': streak,
      'lastPracticeDate': lastPracticeDate,
      if (lastLevelUpDate != null) 'lastLevelUpDate': lastLevelUpDate,
      'placementDone': placementDone,
      if (lastReportId != null) 'lastReportId': lastReportId,
      'minutesPerDay': minutesPerDay,
      'dailyAi': dailyAi.toJson(),
      if (levelQuiz != null) 'levelQuiz': levelQuiz!.toJson(),
    };
  }
}
