/// AI-generated fictional news text for teleprompter practice (§5).
class PronunciationNote {
  const PronunciationNote({required this.word, required this.note});

  final String word;
  final String note;

  factory PronunciationNote.fromJson(Map<String, dynamic> json) =>
      PronunciationNote(
        word: json['word'] as String? ?? '',
        note: json['note'] as String? ?? '',
      );
}

class NewsScript {
  const NewsScript({
    required this.title,
    required this.category,
    required this.spot,
    required this.body,
    required this.wordCount,
    required this.estimatedSeconds,
    required this.pronunciationNotes,
  });

  final String title;
  final String category;
  final String spot;
  final List<String> body;
  final int wordCount;
  final int estimatedSeconds;
  final List<PronunciationNote> pronunciationNotes;

  /// Text read on the teleprompter: spot, then body paragraphs.
  String get fullText => [spot, ...body].where((p) => p.trim().isNotEmpty).join('\n');

  factory NewsScript.fromJson(Map<String, dynamic> json) {
    final spot = json['spot'];
    final rawBody = json['body'];
    if (spot is! String || rawBody is! List || rawBody.isEmpty) {
      throw const FormatException('News script missing spot or body');
    }
    final body = rawBody.whereType<String>().toList(growable: false);
    final words = [spot, ...body]
        .join(' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    final rawNotes = json['pronunciationNotes'];
    return NewsScript(
      title: json['title'] as String? ?? 'Haber',
      category: json['category'] as String? ?? '',
      spot: spot,
      body: body,
      wordCount: words,
      estimatedSeconds: (words / 150 * 60).round(),
      pronunciationNotes: rawNotes is List
          ? rawNotes
              .whereType<Map>()
              .map((n) => PronunciationNote.fromJson(Map<String, dynamic>.from(n)))
              .where((n) => n.word.isNotEmpty)
              .take(6)
              .toList(growable: false)
          : const [],
    );
  }
}
