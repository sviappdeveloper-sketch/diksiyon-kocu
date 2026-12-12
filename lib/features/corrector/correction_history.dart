import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/models/correction_result.dart';
import '../auth/auth_service.dart';

/// Pure list logic: newest first, at most [limit] items.
List<CorrectionResult> addToHistory(
  List<CorrectionResult> history,
  CorrectionResult item, {
  int limit = CorrectionHistoryNotifier.limit,
}) {
  return [item, ...history].take(limit).toList(growable: false);
}

/// Last 20 corrections, kept only on this device (issue #10 step 4).
class CorrectionHistoryNotifier extends Notifier<List<CorrectionResult>> {
  static const int limit = 20;

  String get _key {
    final uid = ref.read(authStateProvider).value?.uid ?? 'anon';
    return 'correction_history_$uid';
  }

  @override
  List<CorrectionResult> build() {
    ref.watch(authStateProvider.select((s) => s.value?.uid));
    _load();
    return const [];
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final items = <CorrectionResult>[];
      for (final e in decoded) {
        if (e is! Map) continue;
        try {
          items.add(CorrectionResult.fromJson(Map<String, dynamic>.from(e)));
        } on FormatException {
          // Skip a broken entry.
        }
      }
      // Keep anything added while loading in front.
      state = [...state, ...items].take(limit).toList(growable: false);
    } catch (_) {}
  }

  Future<void> add(CorrectionResult item) async {
    state = addToHistory(state, item);
    await _save();
  }

  Future<void> removeAt(int index) async {
    if (index < 0 || index >= state.length) return;
    state = [...state]..removeAt(index);
    await _save();
  }

  Future<void> clear() async {
    state = const [];
    await _save();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        jsonEncode(state.map((c) => c.toJson()).toList()),
      );
    } catch (_) {}
  }
}

final correctionHistoryProvider =
    NotifierProvider<CorrectionHistoryNotifier, List<CorrectionResult>>(
  CorrectionHistoryNotifier.new,
);
