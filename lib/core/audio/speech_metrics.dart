import 'dart:math' as math;
import 'dart:typed_data';

/// What the phone itself measures in a recording, before any AI call.
///
/// Duration, speaking time, pauses and speed are counted on the device from
/// the WAV samples. They are sent to the model as facts, so the model does
/// not have to estimate them, and the speed shown to the user does not
/// depend on the model.
class SpeechMetrics {
  const SpeechMetrics({
    required this.totalSeconds,
    required this.speakingSeconds,
    required this.voicedSeconds,
    required this.pauseCount,
    required this.longPauseCount,
    required this.longestPauseSeconds,
    required this.wpm,
    required this.sentSeconds,
  });

  /// Length of the whole recording.
  final double totalSeconds;

  /// From the first to the last spoken sound (leading/trailing silence cut).
  final double speakingSeconds;

  /// Time with an audible voice.
  final double voicedSeconds;

  /// Silences of 0.3 s or more between words.
  final int pauseCount;

  /// Silences of 1.2 s or more.
  final int longPauseCount;
  final double longestPauseSeconds;

  /// Words per minute, when the target text is known; otherwise null.
  final int? wpm;

  /// Length of the audio that is actually sent to the model.
  final double sentSeconds;

  /// No audible speech was found.
  bool get isSilent => voicedSeconds < 0.5;

  /// Gemini counts audio as 32 tokens per second.
  static const int tokensPerSecond = 32;

  int get savedAudioTokens =>
      ((totalSeconds - sentSeconds) * tokensPerSecond).round();

  String toPromptText() {
    String s(double v) => v.toStringAsFixed(1);
    return [
      'kayıt ${s(totalSeconds)} sn',
      'konuşma süresi ${s(speakingSeconds)} sn',
      'sesli kısım ${s(voicedSeconds)} sn',
      '$pauseCount durak (≥0,3 sn)',
      '$longPauseCount uzun durak (≥1,2 sn, en uzunu ${s(longestPauseSeconds)} sn)',
      if (wpm != null) 'hız $wpm kelime/dk',
    ].join(', ');
  }

  Map<String, dynamic> toJson() => {
    'totalSeconds': totalSeconds,
    'speakingSeconds': speakingSeconds,
    'voicedSeconds': voicedSeconds,
    'pauseCount': pauseCount,
    'longPauseCount': longPauseCount,
    'longestPauseSeconds': longestPauseSeconds,
    if (wpm != null) 'wpm': wpm,
  };
}

/// A recording prepared for the model: metrics plus the shortened audio.
class PreparedSpeech {
  const PreparedSpeech({
    required this.metrics,
    required this.audio,
    this.prosody,
  });

  final SpeechMetrics metrics;

  /// Voice measurements for on-device scoring; null for silent recordings.
  final Prosody? prosody;

  /// WAV with the leading/trailing silence removed and very long pauses
  /// shortened to [SpeechAnalyzer.maxKeptPauseMs]. Same format as the input.
  final Uint8List audio;
}

/// How the voice moves: pitch, loudness, syllable rhythm, hesitations.
class Prosody {
  const Prosody({
    required this.pitchFrames,
    required this.pitchStdSemitones,
    required this.meanVoicedDb,
    required this.noiseFloorDb,
    required this.phraseEndDropDb,
    required this.syllableCount,
    required this.shortBursts,
    required this.pauseSeconds,
  });

  /// Frames where a pitch could be measured.
  final int pitchFrames;

  /// Spread of the voice pitch; a flat, monotone voice is around 1–2.
  final double pitchStdSemitones;

  /// Average loudness while speaking (dBFS).
  final double meanVoicedDb;
  final double noiseFloorDb;

  /// How much quieter the end of each phrase is than its body (dB).
  final double phraseEndDropDb;

  /// Estimated syllables (loudness peaks).
  final int syllableCount;

  /// Very short sounds between pauses: "ee", false starts.
  final int shortBursts;

  /// Every pause of 0.3 s or more, in order.
  final List<double> pauseSeconds;
}

/// Counts words the way a listener would: numbers and words, not
/// punctuation.
int countWords(String text) => RegExp(
  r"[0-9A-Za-zÇĞİÖŞÜçğıöşüÂÎÛâîû'’]+",
).allMatches(text).length;

abstract final class SpeechAnalyzer {
  static const int frameMs = 20;
  static const int minPauseMs = 300;
  static const int longPauseMs = 1200;

  /// Longer pauses are cut to this length in the audio that is sent; the
  /// real lengths travel in [SpeechMetrics].
  static const int maxKeptPauseMs = 1200;

  /// Silence kept before the first and after the last word.
  static const int edgeMs = 200;

  /// Reads a 16-bit PCM WAV, measures it and returns a shortened copy.
  /// Returns null when the bytes are not a WAV file this code understands;
  /// the caller then sends the original audio.
  static PreparedSpeech? prepare(Uint8List wav, {String? referenceText}) {
    final pcm = _readPcm16(wav);
    if (pcm == null) return null;
    final (:samples, :sampleRate, :channels) = pcm;
    final frameLen = sampleRate * frameMs ~/ 1000 * channels;
    if (frameLen <= 0) return null;
    final frameCount = samples.length ~/ frameLen;
    final totalSeconds = samples.length / channels / sampleRate;
    if (frameCount == 0) {
      return PreparedSpeech(
        metrics: SpeechMetrics(
          totalSeconds: totalSeconds,
          speakingSeconds: 0,
          voicedSeconds: 0,
          pauseCount: 0,
          longPauseCount: 0,
          longestPauseSeconds: 0,
          wpm: null,
          sentSeconds: totalSeconds,
        ),
        audio: wav,
      );
    }

    // Loudness of each 20 ms frame in dBFS.
    final db = List<double>.filled(frameCount, -100);
    for (var f = 0; f < frameCount; f++) {
      var sum = 0.0;
      final start = f * frameLen;
      for (var i = start; i < start + frameLen; i++) {
        final v = samples[i] / 32768.0;
        sum += v * v;
      }
      final rms = math.sqrt(sum / frameLen);
      db[f] = rms <= 1e-6 ? -100 : 20 * math.log(rms) / math.ln10;
    }

    // Threshold adapts to the room: 12 dB over the quietest tenth of the
    // recording (or 20 dB under the loudest part when the speaker never
    // stops), but never below -50 dBFS. A recording whose loudest part stays
    // under -45 dBFS has no speech.
    final sorted = [...db]..sort();
    final floor = sorted[(sorted.length * 0.1).floor()];
    final peak =
        sorted[(sorted.length * 0.98).floor().clamp(0, sorted.length - 1)];
    final threshold = math.max(-50.0, math.min(floor + 12, peak - 20));
    final voiced = [
      for (final d in db) peak >= -45 && d >= threshold,
    ];

    // Smooth single-frame gaps and blips.
    for (var f = 1; f < frameCount - 1; f++) {
      if (!voiced[f] && voiced[f - 1] && voiced[f + 1]) voiced[f] = true;
    }

    final first = voiced.indexOf(true);
    final last = voiced.lastIndexOf(true);
    final voicedFrames = voiced.where((v) => v).length;
    if (first < 0 || voicedFrames * frameMs < 500) {
      return PreparedSpeech(
        metrics: SpeechMetrics(
          totalSeconds: totalSeconds,
          speakingSeconds: 0,
          voicedSeconds: voicedFrames * frameMs / 1000,
          pauseCount: 0,
          longPauseCount: 0,
          longestPauseSeconds: 0,
          wpm: null,
          sentSeconds: totalSeconds,
        ),
        audio: wav,
      );
    }

    // Pauses between the first and last voiced frame.
    final pauses = <({int start, int length})>[];
    var runStart = -1;
    for (var f = first; f <= last; f++) {
      if (!voiced[f]) {
        if (runStart < 0) runStart = f;
      } else if (runStart >= 0) {
        final len = f - runStart;
        if (len * frameMs >= minPauseMs) {
          pauses.add((start: runStart, length: len));
        }
        runStart = -1;
      }
    }
    final longPauses = pauses.where((p) => p.length * frameMs >= longPauseMs);
    final longest = pauses.isEmpty
        ? 0
        : pauses.map((p) => p.length).reduce(math.max);

    final speakingSeconds = (last - first + 1) * frameMs / 1000;
    int? wpm;
    final words = referenceText == null ? 0 : countWords(referenceText);
    if (words > 0 && speakingSeconds >= 1) {
      wpm = (words / speakingSeconds * 60).round();
    }

    final prosody = _prosody(
      samples: samples,
      sampleRate: sampleRate,
      channels: channels,
      frameLen: frameLen,
      db: db,
      voiced: voiced,
      first: first,
      last: last,
      floor: floor,
      pauses: pauses,
    );

    // Build the shortened audio: edges trimmed, long pauses capped.
    final edgeFrames = edgeMs ~/ frameMs;
    final keepFrames = maxKeptPauseMs ~/ frameMs;
    final from = math.max(0, first - edgeFrames);
    final to = math.min(frameCount - 1, last + edgeFrames);
    final out = BytesBuilder(copy: false);
    final cut = <int>{};
    for (final p in pauses) {
      if (p.length > keepFrames) {
        final drop = p.length - keepFrames;
        final dropStart = p.start + keepFrames ~/ 2;
        for (var f = dropStart; f < dropStart + drop; f++) {
          cut.add(f);
        }
      }
    }
    var keptFrames = 0;
    for (var f = from; f <= to; f++) {
      if (cut.contains(f)) continue;
      keptFrames++;
    }
    final keptSamples = Int16List(keptFrames * frameLen);
    var o = 0;
    for (var f = from; f <= to; f++) {
      if (cut.contains(f)) continue;
      keptSamples.setRange(o, o + frameLen, samples, f * frameLen);
      o += frameLen;
    }
    out.add(_wavHeader(keptSamples.lengthInBytes, sampleRate, channels));
    out.add(keptSamples.buffer.asUint8List());

    return PreparedSpeech(
      metrics: SpeechMetrics(
        totalSeconds: totalSeconds,
        speakingSeconds: speakingSeconds,
        voicedSeconds: voicedFrames * frameMs / 1000,
        pauseCount: pauses.length,
        longPauseCount: longPauses.length,
        longestPauseSeconds: longest * frameMs / 1000,
        wpm: wpm,
        sentSeconds: keptFrames * frameMs / 1000,
      ),
      audio: out.takeBytes(),
      prosody: prosody,
    );
  }

  static Prosody _prosody({
    required Int16List samples,
    required int sampleRate,
    required int channels,
    required int frameLen,
    required List<double> db,
    required List<bool> voiced,
    required int first,
    required int last,
    required double floor,
    required List<({int start, int length})> pauses,
  }) {
    // Pitch by autocorrelation on a 40 ms window, every other voiced frame,
    // on the signal decimated to ~8 kHz (fast enough for a phone).
    final step = math.max(1, sampleRate ~/ 8000);
    final rate = sampleRate / step;
    final win = (rate * 0.04).round();
    final minLag = (rate / 400).floor();
    final maxLag = (rate / 75).ceil();
    final pitches = <double>[];
    final buf = Float64List(win + maxLag);
    for (var f = first; f <= last; f += 2) {
      if (!voiced[f]) continue;
      final start = f * frameLen;
      if (start + (win + maxLag) * step * channels > samples.length) break;
      var energy = 0.0;
      for (var i = 0; i < buf.length; i++) {
        final v = samples[start + i * step * channels].toDouble();
        buf[i] = v;
      }
      for (var i = 0; i < win; i++) {
        energy += buf[i] * buf[i];
      }
      if (energy <= 0) continue;
      var best = 0.0;
      var bestLag = 0;
      for (var lag = minLag; lag <= maxLag; lag++) {
        var sum = 0.0;
        var e2 = 0.0;
        for (var i = 0; i < win; i++) {
          sum += buf[i] * buf[i + lag];
          e2 += buf[i + lag] * buf[i + lag];
        }
        if (e2 <= 0) continue;
        final r = sum / math.sqrt(energy * e2);
        if (r > best) {
          best = r;
          bestLag = lag;
        }
      }
      if (best >= 0.6 && bestLag > 0) pitches.add(rate / bestLag);
    }
    var pitchStd = 0.0;
    if (pitches.length >= 5) {
      final sorted = [...pitches]..sort();
      final median = sorted[sorted.length ~/ 2];
      // Semitones from the median; octave errors are dropped.
      final st = [
        for (final p in pitches)
          if (p > median * 0.6 && p < median * 1.7)
            12 * math.log(p / median) / math.ln2,
      ];
      if (st.length >= 5) {
        final mean = st.reduce((a, b) => a + b) / st.length;
        final variance =
            st.map((x) => (x - mean) * (x - mean)).reduce((a, b) => a + b) /
            st.length;
        pitchStd = math.sqrt(variance);
      }
    }

    // Loudness and phrase endings: phrases are voiced stretches between
    // pauses; compare the last quarter of each with the rest.
    final voicedDb = [
      for (var f = first; f <= last; f++)
        if (voiced[f]) db[f],
    ];
    final meanDb = voicedDb.isEmpty
        ? -100.0
        : voicedDb.reduce((a, b) => a + b) / voicedDb.length;
    final bounds = <(int, int)>[];
    var segStart = first;
    for (final p in pauses) {
      bounds.add((segStart, p.start - 1));
      segStart = p.start + p.length;
    }
    bounds.add((segStart, last));
    final drops = <double>[];
    var bursts = 0;
    for (final (a, b) in bounds) {
      final len = b - a + 1;
      if (len * frameMs < 150) {
        bursts++;
        continue;
      }
      if (len * frameMs < 600) continue;
      final cut = a + (len * 0.75).floor();
      double avg(int from, int to) {
        var sum = 0.0;
        var n = 0;
        for (var f = from; f <= to; f++) {
          if (voiced[f]) {
            sum += db[f];
            n++;
          }
        }
        return n == 0 ? meanDb : sum / n;
      }

      drops.add(avg(a, cut - 1) - avg(cut, b));
    }
    final drop = drops.isEmpty
        ? 0.0
        : drops.reduce((a, b) => a + b) / drops.length;

    // Syllables: loudness peaks at least 100 ms apart that rise 2 dB over
    // the dips around them (smoothed over 3 frames).
    final smooth = List<double>.filled(db.length, -100);
    for (var f = first + 1; f < last; f++) {
      smooth[f] = (db[f - 1] + db[f] + db[f + 1]) / 3;
    }
    var syllables = 0;
    var lastPeak = -100;
    for (var f = first + 2; f < last - 1; f++) {
      if (!voiced[f]) continue;
      final v = smooth[f];
      if (v < smooth[f - 1] || v < smooth[f + 1]) continue;
      if ((f - lastPeak) * frameMs < 100) continue;
      var dipBefore = v;
      for (var g = f - 1; g >= math.max(first, f - 8); g--) {
        dipBefore = math.min(dipBefore, smooth[g]);
      }
      var dipAfter = v;
      for (var g = f + 1; g <= math.min(last, f + 8); g++) {
        dipAfter = math.min(dipAfter, smooth[g]);
      }
      if (v - dipBefore >= 2 && v - dipAfter >= 2) {
        syllables++;
        lastPeak = f;
      }
    }

    return Prosody(
      pitchFrames: pitches.length,
      pitchStdSemitones: pitchStd,
      meanVoicedDb: meanDb,
      noiseFloorDb: floor,
      phraseEndDropDb: drop,
      syllableCount: syllables,
      shortBursts: bursts,
      pauseSeconds: [for (final p in pauses) p.length * frameMs / 1000],
    );
  }

  static ({Int16List samples, int sampleRate, int channels})? _readPcm16(
    Uint8List bytes,
  ) {
    if (bytes.length < 44 ||
        String.fromCharCodes(bytes.sublist(0, 4)) != 'RIFF' ||
        String.fromCharCodes(bytes.sublist(8, 12)) != 'WAVE') {
      return null;
    }
    final data = ByteData.sublistView(bytes);
    var offset = 12;
    int? rate;
    var channels = 1;
    var bits = 16;
    var format = 1;
    while (offset + 8 <= bytes.length) {
      final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      var size = data.getUint32(offset + 4, Endian.little);
      final body = offset + 8;
      if (id == 'fmt ' && body + 16 <= bytes.length) {
        format = data.getUint16(body, Endian.little);
        channels = data.getUint16(body + 2, Endian.little);
        rate = data.getUint32(body + 4, Endian.little);
        bits = data.getUint16(body + 14, Endian.little);
      } else if (id == 'data') {
        // Some recorders leave the size at 0 or 0xFFFFFFFF while streaming.
        if (size == 0 || body + size > bytes.length) size = bytes.length - body;
        if (rate == null || bits != 16 || channels < 1) return null;
        if (format != 1 && format != 0xFFFE) return null;
        final count = size ~/ 2;
        final samples = Int16List(count);
        for (var i = 0; i < count; i++) {
          samples[i] = data.getInt16(body + i * 2, Endian.little);
        }
        return (samples: samples, sampleRate: rate, channels: channels);
      }
      offset = body + size + (size.isOdd ? 1 : 0);
    }
    return null;
  }

  static Uint8List _wavHeader(int dataLength, int sampleRate, int channels) {
    final out = Uint8List(44);
    final h = ByteData.sublistView(out);
    out.setAll(0, 'RIFF'.codeUnits);
    h.setUint32(4, 36 + dataLength, Endian.little);
    out.setAll(8, 'WAVEfmt '.codeUnits);
    h.setUint32(16, 16, Endian.little);
    h.setUint16(20, 1, Endian.little);
    h.setUint16(22, channels, Endian.little);
    h.setUint32(24, sampleRate, Endian.little);
    h.setUint32(28, sampleRate * channels * 2, Endian.little);
    h.setUint16(32, channels * 2, Endian.little);
    h.setUint16(34, 16, Endian.little);
    out.setAll(36, 'data'.codeUnits);
    h.setUint32(40, dataLength, Endian.little);
    return out;
  }
}
