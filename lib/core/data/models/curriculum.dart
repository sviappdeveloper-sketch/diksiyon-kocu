enum ExerciseType {
  breath,
  warmup,
  read,
  repeat,
  free,
  news;

  static ExerciseType fromJson(String value) {
    return switch (value) {
      'breath' => ExerciseType.breath,
      'warmup' => ExerciseType.warmup,
      'read' => ExerciseType.read,
      'repeat' => ExerciseType.repeat,
      'free' => ExerciseType.free,
      'news' => ExerciseType.news,
      _ => throw FormatException('Unknown exercise type: $value'),
    };
  }

  String get labelTr => switch (this) {
        ExerciseType.breath => 'Nefes',
        ExerciseType.warmup => 'Isınma',
        ExerciseType.read => 'Oku',
        ExerciseType.repeat => 'Dinle-tekrarla',
        ExerciseType.free => 'Serbest konuşma',
        ExerciseType.news => 'Haber',
      };
}

class Level {
  const Level({
    required this.id,
    required this.name,
    required this.minScore,
    required this.description,
  });

  final int id;
  final String name;
  final int minScore;
  final String description;

  factory Level.fromJson(Map<String, dynamic> json) {
    return Level(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
      minScore: (json['minScore'] as num).toInt(),
      description: json['description'] as String,
    );
  }
}

class Exercise {
  const Exercise({
    required this.id,
    required this.type,
    required this.instruction,
    this.text,
    this.durationSec,
    required this.focus,
    this.targetWpm,
    this.title,
    this.format,
  });

  final String id;

  /// Only set for Diksiyon Analizi items (e.g. "1. Anlatı metni").
  final String? title;

  /// Only set for Diksiyon Analizi items: anlati | haber | tekerleme.
  final String? format;
  final ExerciseType type;
  final String instruction;
  final String? text;
  final int? durationSec;
  final List<String> focus;
  final int? targetWpm;

  factory Exercise.fromJson(Map<String, dynamic> json) {
    final rawFocus = json['focus'];
    final focus = rawFocus is List
        ? rawFocus.whereType<String>().toList(growable: false)
        : const <String>[];

    return Exercise(
      id: json['id'] as String,
      type: ExerciseType.fromJson(json['type'] as String),
      instruction: json['instruction'] as String,
      text: json['text'] as String?,
      durationSec: (json['durationSec'] as num?)?.toInt(),
      focus: focus,
      targetWpm: (json['targetWpm'] as num?)?.toInt(),
      title: json['title'] as String?,
      format: json['format'] as String?,
    );
  }
}

class Lesson {
  const Lesson({
    required this.id,
    required this.title,
    required this.theory,
    required this.tips,
    required this.exercises,
  });

  final String id;
  final String title;
  final String theory;
  final List<String> tips;
  final List<Exercise> exercises;

  List<String> get theoryParagraphs => theory
      .split('\n')
      .map((paragraph) => paragraph.trim())
      .where((paragraph) => paragraph.isNotEmpty)
      .toList(growable: false);

  factory Lesson.fromJson(Map<String, dynamic> json) {
    final rawTips = json['tips'];
    final tips = rawTips is List
        ? rawTips.whereType<String>().toList(growable: false)
        : const <String>[];

    final rawExercises = json['exercises'] as List<dynamic>? ?? const [];
    final exercises = rawExercises
        .map((item) => Exercise.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);

    return Lesson(
      id: json['id'] as String,
      title: json['title'] as String,
      theory: json['theory'] as String,
      tips: tips,
      exercises: exercises,
    );
  }
}

class CurriculumModule {
  const CurriculumModule({
    required this.id,
    required this.title,
    required this.summary,
    required this.icon,
    required this.minLevel,
    required this.lessons,
  });

  final String id;
  final String title;
  final String summary;
  final String icon;
  final int minLevel;
  final List<Lesson> lessons;

  factory CurriculumModule.fromJson(Map<String, dynamic> json) {
    final rawLessons = json['lessons'] as List<dynamic>? ?? const [];
    final lessons = rawLessons
        .map((item) => Lesson.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);

    return CurriculumModule(
      id: json['id'] as String,
      title: json['title'] as String,
      summary: json['summary'] as String,
      icon: json['icon'] as String,
      minLevel: (json['minLevel'] as num).toInt(),
      lessons: lessons,
    );
  }
}

class Curriculum {
  const Curriculum({
    required this.version,
    required this.levels,
    required this.modules,
    required this.placementTest,
  });

  final int version;
  final List<Level> levels;
  final List<CurriculumModule> modules;
  final List<Exercise> placementTest;

  factory Curriculum.fromJson(Map<String, dynamic> json) {
    final rawLevels = json['levels'] as List<dynamic>? ?? const [];
    final rawModules = json['modules'] as List<dynamic>? ?? const [];
    final rawPlacement = json['placementTest'] as List<dynamic>? ?? const [];

    return Curriculum(
      version: (json['version'] as num).toInt(),
      levels: rawLevels
          .map((item) => Level.fromJson(item as Map<String, dynamic>))
          .toList(growable: false),
      modules: rawModules
          .map(
            (item) => CurriculumModule.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
      placementTest: rawPlacement
          .map((item) => Exercise.fromJson(item as Map<String, dynamic>))
          .toList(growable: false),
    );
  }

  CurriculumModule? moduleById(String id) {
    for (final module in modules) {
      if (module.id == id) return module;
    }
    return null;
  }

  Lesson? lessonById(String id) {
    for (final module in modules) {
      for (final lesson in module.lessons) {
        if (lesson.id == id) return lesson;
      }
    }
    return null;
  }

  Exercise? exerciseById(String id) {
    for (final module in modules) {
      for (final lesson in module.lessons) {
        for (final exercise in lesson.exercises) {
          if (exercise.id == id) return exercise;
        }
      }
    }
    for (final exercise in placementTest) {
      if (exercise.id == id) return exercise;
    }
    return null;
  }

  Lesson? lessonOfExercise(String exerciseId) {
    for (final module in modules) {
      for (final lesson in module.lessons) {
        for (final exercise in lesson.exercises) {
          if (exercise.id == exerciseId) return lesson;
        }
      }
    }
    return null;
  }

  /// Compact text catalog of modules, lessons, and exercises for AI plan prompts.
  String catalogForPrompt() {
    final buffer = StringBuffer();
    for (final module in modules) {
      buffer.writeln(
        '[${module.id}] ${module.title} (minLevel: ${module.minLevel})',
      );
      for (final lesson in module.lessons) {
        final exerciseList = lesson.exercises
            .map((e) => '${e.id}:${e.type.name}')
            .join(', ');
        buffer.writeln('  - ${lesson.id}: ${lesson.title} [$exerciseList]');
      }
    }
    return buffer.toString().trimRight();
  }
}
