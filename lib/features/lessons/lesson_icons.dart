import 'package:material_ui/material_ui.dart';

import '../../core/data/models/curriculum.dart';

IconData moduleIconFromName(String iconName) {
  return switch (iconName) {
    'air' => Icons.air,
    'record_voice_over' => Icons.record_voice_over,
    'graphic_eq' => Icons.graphic_eq,
    'spellcheck' => Icons.spellcheck,
    'campaign' => Icons.campaign,
    'multiline_chart' => Icons.multiline_chart,
    'speed' => Icons.speed,
    'bolt' => Icons.bolt,
    'edit_note' => Icons.edit_note,
    'live_tv' => Icons.live_tv,
    'mic' => Icons.mic,
    _ => Icons.menu_book,
  };
}

IconData exerciseTypeIcon(ExerciseType type) {
  return switch (type) {
    ExerciseType.breath => Icons.air,
    ExerciseType.warmup => Icons.record_voice_over,
    ExerciseType.read => Icons.menu_book,
    ExerciseType.repeat => Icons.hearing,
    ExerciseType.free => Icons.mic,
    ExerciseType.news => Icons.live_tv,
  };
}
