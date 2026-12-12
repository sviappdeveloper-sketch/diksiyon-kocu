/// İfade Düzeltici result (ARCHITECTURE §5, CorrectionResult).
class CorrectionChange {
  const CorrectionChange({
    required this.from,
    required this.to,
    required this.reason,
  });

  final String from;
  final String to;
  final String reason;

  factory CorrectionChange.fromJson(Map<String, dynamic> json) =>
      CorrectionChange(
        from: (json['from'] as String? ?? '').trim(),
        to: (json['to'] as String? ?? '').trim(),
        reason: (json['reason'] as String? ?? '').trim(),
      );

  Map<String, dynamic> toJson() => {'from': from, 'to': to, 'reason': reason};
}

class CorrectionResult {
  const CorrectionResult({
    required this.original,
    required this.corrected,
    required this.changes,
    required this.anchorVersion,
    required this.note,
    this.createdAt,
    this.spoken = false,
  });

  final String original;
  final String corrected;
  final List<CorrectionChange> changes;
  final String anchorVersion;
  final String note;

  /// Set when saved to the local history.
  final DateTime? createdAt;

  /// True when the input was a voice recording.
  final bool spoken;

  bool get hasChanges =>
      changes.isNotEmpty || original.trim() != corrected.trim();

  CorrectionResult copyWith({DateTime? createdAt, bool? spoken}) =>
      CorrectionResult(
        original: original,
        corrected: corrected,
        changes: changes,
        anchorVersion: anchorVersion,
        note: note,
        createdAt: createdAt ?? this.createdAt,
        spoken: spoken ?? this.spoken,
      );

  /// Throws [FormatException] when the model output is unusable.
  factory CorrectionResult.fromJson(Map<String, dynamic> json) {
    final original = json['original'];
    final corrected = json['corrected'];
    if (original is! String || corrected is! String) {
      throw const FormatException('CorrectionResult: original/corrected missing');
    }
    if (original.trim().isEmpty && corrected.trim().isEmpty) {
      throw const FormatException('CorrectionResult: empty');
    }
    final rawChanges = json['changes'];
    final changes = rawChanges is List
        ? rawChanges
            .whereType<Map>()
            .map((m) => CorrectionChange.fromJson(Map<String, dynamic>.from(m)))
            .where((c) => c.from.isNotEmpty || c.to.isNotEmpty)
            .toList(growable: false)
        : const <CorrectionChange>[];
    final anchor = (json['anchorVersion'] as String? ?? '').trim();
    final created = json['createdAt'];
    return CorrectionResult(
      original: original.trim(),
      corrected: corrected.trim(),
      changes: changes,
      anchorVersion: anchor.isEmpty ? corrected.trim() : anchor,
      note: (json['note'] as String? ?? '').trim(),
      createdAt: created is String ? DateTime.tryParse(created) : null,
      spoken: json['spoken'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'original': original,
        'corrected': corrected,
        'changes': changes.map((c) => c.toJson()).toList(),
        'anchorVersion': anchorVersion,
        'note': note,
        if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
        'spoken': spoken,
      };
}

/// One piece of a word-level diff.
enum DiffKind { same, removed, added }

class DiffToken {
  const DiffToken(this.text, this.kind);

  final String text;
  final DiffKind kind;

  @override
  bool operator ==(Object other) =>
      other is DiffToken && other.text == text && other.kind == kind;

  @override
  int get hashCode => Object.hash(text, kind);

  @override
  String toString() => '${kind.name}:$text';
}

/// Word-level diff (LCS) of [before] → [after], used to highlight the
/// changed parts. Words are compared case- and punctuation-sensitive.
List<DiffToken> wordDiff(String before, String after) {
  List<String> split(String s) =>
      s.trim().isEmpty ? const [] : s.trim().split(RegExp(r'\s+'));
  final a = split(before);
  final b = split(after);
  final n = a.length;
  final m = b.length;
  final lcs = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      lcs[i][j] = a[i] == b[j]
          ? lcs[i + 1][j + 1] + 1
          : (lcs[i + 1][j] >= lcs[i][j + 1] ? lcs[i + 1][j] : lcs[i][j + 1]);
    }
  }
  final out = <DiffToken>[];
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (a[i] == b[j]) {
      out.add(DiffToken(a[i], DiffKind.same));
      i++;
      j++;
    } else if (lcs[i + 1][j] >= lcs[i][j + 1]) {
      out.add(DiffToken(a[i], DiffKind.removed));
      i++;
    } else {
      out.add(DiffToken(b[j], DiffKind.added));
      j++;
    }
  }
  while (i < n) {
    out.add(DiffToken(a[i++], DiffKind.removed));
  }
  while (j < m) {
    out.add(DiffToken(b[j++], DiffKind.added));
  }
  return out;
}
