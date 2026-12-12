import 'dart:typed_data';

import 'package:diksiyon_kocu/core/audio/wav_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int u32(Uint8List b, int o) =>
      ByteData.sublistView(b).getUint32(o, Endian.little);

  test('Raw PCM gets a WAV header and leading/trailing silence', () {
    final pcm = Uint8List.fromList(List.filled(480, 7)); // 10 ms @ 24 kHz
    final wav = padSpeechAudio(pcm, mimeType: 'audio/L16;codec=pcm;rate=24000');
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(u32(wav, 24), 24000);
    final lead = 24000 * 450 ~/ 1000 * 2;
    final tail = 24000 * 250 ~/ 1000 * 2;
    expect(u32(wav, 40), lead + 480 + tail);
    expect(wav.sublist(44, 44 + lead).every((b) => b == 0), isTrue);
    expect(wav[44 + lead], 7);
  });

  test('An existing WAV keeps its format and gains silence', () {
    final first = padSpeechAudio(
      Uint8List.fromList(List.filled(100, 3)),
      mimeType: 'audio/L16;rate=16000',
      leadMs: 0,
      tailMs: 0,
    );
    expect(u32(first, 24), 16000);
    final padded = padSpeechAudio(first, mimeType: 'audio/wav');
    expect(u32(padded, 24), 16000);
    expect(
      u32(padded, 40),
      16000 * 450 ~/ 1000 * 2 + 100 + 16000 * 250 ~/ 1000 * 2,
    );
  });
}
