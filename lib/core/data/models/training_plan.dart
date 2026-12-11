/// Personal ders programı (ARCHITECTURE §5 TrainingPlan, §7 plans/current).
class ProgramWeek {
  const ProgramWeek({
    required this.week,
    required this.theme,
    required this.goal,
    required this.moduleIds,
  });

  final int week;
  final String theme;
  final String goal;
  final List<String> moduleIds;

  factory ProgramWeek.fromJson(Map<String, dynamic> json) => ProgramWeek(
        week: (json['week'] as num?)?.toInt() ?? 1,
        theme: json['theme'] as String? ?? '',
        goal: json['goal'] as String? ?? '',
        moduleIds: _strings(json['moduleIds']),
      );

  Map<String, dynamic> toJson() => {
        'week': week,
        'theme': theme,
        'goal': goal,
        'moduleIds': moduleIds,
      };
}

class PlanDay {
  const PlanDay({
    required this.day,
    required this.title,
    required this.lessonIds,
    required this.exerciseIds,
    required this.minutes,
    required this.note,
  });

  final int day;
  final String title;
  final List<String> lessonIds;
  final List<String> exerciseIds;
  final int minutes;
  final String note;

  factory PlanDay.fromJson(Map<String, dynamic> json) => PlanDay(
        day: (json['day'] as num?)?.toInt() ?? 1,
        title: json['title'] as String? ?? '',
        lessonIds: _strings(json['lessonIds']),
        exerciseIds: _strings(json['exerciseIds']),
        minutes: (json['minutes'] as num?)?.toInt() ?? 10,
        note: json['note'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'day': day,
        'title': title,
        'lessonIds': lessonIds,
        'exerciseIds': exerciseIds,
        'minutes': minutes,
        'note': note,
      };
}

class TrainingPlan {
  const TrainingPlan({
    required this.weeks,
    required this.weekGoal,
    required this.days,
    this.weekNumber = 1,
    this.weekStartDate = '',
    this.reportId,
    this.done = const {},
  });

  final List<ProgramWeek> weeks;
  final String weekGoal;
  final List<PlanDay> days;
  final int weekNumber;

  /// 'YYYY-MM-DD' (Europe/Istanbul) of day 1 of the current week.
  final String weekStartDate;
  final String? reportId;

  /// 'YYYY-MM-DD' → exercise ids completed that day.
  final Map<String, List<String>> done;

  /// Parses the model output and drops ids that are not in the curriculum.
  factory TrainingPlan.fromAiJson(
    Map<String, dynamic> json, {
    required Set<String> knownModuleIds,
    required Set<String> knownLessonIds,
    required Set<String> knownExerciseIds,
  }) {
    final rawDays = json['days'];
    if (rawDays is! List || rawDays.isEmpty) {
      throw const FormatException('Plan has no days');
    }
    final weeks = (json['weeks'] is List ? json['weeks'] as List : const [])
        .whereType<Map>()
        .map((w) => ProgramWeek.fromJson(Map<String, dynamic>.from(w)))
        .map((w) => ProgramWeek(
              week: w.week,
              theme: w.theme,
              goal: w.goal,
              moduleIds:
                  w.moduleIds.where(knownModuleIds.contains).toList(),
            ))
        .toList()
      ..sort((a, b) => a.week.compareTo(b.week));
    final days = rawDays
        .whereType<Map>()
        .map((d) => PlanDay.fromJson(Map<String, dynamic>.from(d)))
        .map((d) => PlanDay(
              day: d.day.clamp(1, 7),
              title: d.title,
              lessonIds: d.lessonIds.where(knownLessonIds.contains).toList(),
              exerciseIds:
                  d.exerciseIds.where(knownExerciseIds.contains).toList(),
              minutes: d.minutes,
              note: d.note,
            ))
        .toList()
      ..sort((a, b) => a.day.compareTo(b.day));
    return TrainingPlan(
      weeks: weeks.take(4).toList(growable: false),
      weekGoal: json['weekGoal'] as String? ?? '',
      days: days.take(7).toList(growable: false),
    );
  }

  factory TrainingPlan.fromFirestore(Map<String, dynamic> json) {
    final rawDone = json['done'];
    final done = <String, List<String>>{};
    if (rawDone is Map) {
      rawDone.forEach((k, v) {
        if (k is String) done[k] = _strings(v);
      });
    }
    return TrainingPlan(
      weeks: (json['weeks'] is List ? json['weeks'] as List : const [])
          .whereType<Map>()
          .map((w) => ProgramWeek.fromJson(Map<String, dynamic>.from(w)))
          .toList(growable: false),
      weekGoal: json['weekGoal'] as String? ?? '',
      days: (json['days'] is List ? json['days'] as List : const [])
          .whereType<Map>()
          .map((d) => PlanDay.fromJson(Map<String, dynamic>.from(d)))
          .toList(growable: false),
      weekNumber: (json['weekNumber'] as num?)?.toInt() ?? 1,
      weekStartDate: json['weekStartDate'] as String? ?? '',
      reportId: json['reportId'] as String?,
      done: done,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'weeks': weeks.map((w) => w.toJson()).toList(),
        'weekGoal': weekGoal,
        'days': days.map((d) => d.toJson()).toList(),
        'weekNumber': weekNumber,
        'weekStartDate': weekStartDate,
        if (reportId != null) 'reportId': reportId,
        'done': done,
      };

  TrainingPlan copyWith({
    int? weekNumber,
    String? weekStartDate,
    String? reportId,
  }) =>
      TrainingPlan(
        weeks: weeks,
        weekGoal: weekGoal,
        days: days,
        weekNumber: weekNumber ?? this.weekNumber,
        weekStartDate: weekStartDate ?? this.weekStartDate,
        reportId: reportId ?? this.reportId,
        done: done,
      );

  /// 1..7 for the current week, or 8+ when the week is over.
  int dayIndexFor(String today) {
    final start = DateTime.tryParse(weekStartDate);
    final now = DateTime.tryParse(today);
    if (start == null || now == null) return 1;
    final diff = DateTime.utc(now.year, now.month, now.day)
        .difference(DateTime.utc(start.year, start.month, start.day))
        .inDays;
    return diff < 0 ? 1 : diff + 1;
  }

  PlanDay? dayFor(int index) =>
      days.where((d) => d.day == index).firstOrNull;
}

List<String> _strings(Object? raw) => raw is List
    ? raw.whereType<String>().toList(growable: false)
    : const <String>[];
