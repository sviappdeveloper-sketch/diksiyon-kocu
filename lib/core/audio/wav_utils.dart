import 'dart:typed_data';

/// Returns a WAV file with [leadMs] of silence before and [tailMs] after the
/// speech. Gemini TTS answers either raw 16-bit PCM (`audio/L16;rate=24000`)
/// or a WAV file. Players often swallow the first few hundred milliseconds
/// while the audio output wakes up, which cut the first words; the leading
/// silence absorbs that.
Uint8List padSpeechAudio(
  Uint8List bytes, {
  String mimeType = 'audio/L16;rate=24000',
  int leadMs = 450,
  int tailMs = 250,
}) {
  var sampleRate = _rateFromMime(mimeType) ?? 24000;
  var channels = 1;
  var bitsPerSample = 16;
  Uint8List pcm = bytes;

  final isWav =
      bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WAVE';
  if (isWav) {
    final data = ByteData.sublistView(bytes);
    var offset = 12;
    Uint8List? found;
    while (offset + 8 <= bytes.length) {
      final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final size = data.getUint32(offset + 4, Endian.little);
      final body = offset + 8;
      if (id == 'fmt ' && body + 16 <= bytes.length) {
        channels = data.getUint16(body + 2, Endian.little);
        sampleRate = data.getUint32(body + 4, Endian.little);
        bitsPerSample = data.getUint16(body + 14, Endian.little);
      } else if (id == 'data') {
        final end = (body + size).clamp(body, bytes.length);
        found = bytes.sublist(body, end);
        break;
      }
      offset = body + size + (size.isOdd ? 1 : 0);
    }
    if (found == null) return bytes;
    pcm = found;
  }

  final frameBytes = channels * (bitsPerSample ~/ 8);
  int silence(int ms) => (sampleRate * ms ~/ 1000) * frameBytes;
  final lead = silence(leadMs);
  final tail = silence(tailMs);
  final dataLength = lead + pcm.length + tail;

  final out = Uint8List(44 + dataLength);
  final header = ByteData.sublistView(out, 0, 44);
  out.setAll(0, 'RIFF'.codeUnits);
  header.setUint32(4, 36 + dataLength, Endian.little);
  out.setAll(8, 'WAVEfmt '.codeUnits);
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little); // PCM
  header.setUint16(22, channels, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * frameBytes, Endian.little);
  header.setUint16(32, frameBytes, Endian.little);
  header.setUint16(34, bitsPerSample, Endian.little);
  out.setAll(36, 'data'.codeUnits);
  header.setUint32(40, dataLength, Endian.little);
  out.setAll(44 + lead, pcm); // silence regions stay zero
  return out;
}

int? _rateFromMime(String mimeType) {
  final match = RegExp(r'rate=(\d+)').firstMatch(mimeType);
  return match == null ? null : int.tryParse(match.group(1)!);
}
