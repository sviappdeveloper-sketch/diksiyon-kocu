import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Replaces `{{key}}` placeholders in [template] with values from [values].
/// Missing, null, or blank values are replaced with `"-"`.
String fillPromptPlaceholders(
  String template,
  Map<String, String?> values,
) {
  return template.replaceAllMapped(RegExp(r'\{\{(\w+)\}\}'), (match) {
    final key = match.group(1)!;
    final raw = values[key]?.trim();
    if (raw == null || raw.isEmpty) {
      return '-';
    }
    return raw;
  });
}

class PromptLoader {
  PromptLoader({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  final Map<String, String> _cache = {};

  Future<String> loadRaw(String name) async {
    final cached = _cache[name];
    if (cached != null) return cached;

    final text = await _bundle.loadString('assets/prompts/$name.md');
    _cache[name] = text;
    return text;
  }

  Future<String> load(
    String name, [
    Map<String, String?> values = const {},
  ]) async {
    final template = await loadRaw(name);
    return fillPromptPlaceholders(template, values);
  }
}

final promptLoaderProvider = Provider<PromptLoader>((ref) {
  return PromptLoader();
});
