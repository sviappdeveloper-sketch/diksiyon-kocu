import 'dart:io';

import 'package:diksiyon_kocu/core/ai/ai_service.dart';
import 'package:flutter_test/flutter_test.dart';

class ClientException implements Exception {
  ClientException(this.message);
  final String message;
  @override
  String toString() => 'ClientException: $message';
}

void main() {
  test('geçici ağ hataları tanınır', () {
    expect(
      FirebaseAiService.isTransientNetworkError(
        ClientException('Software caused connection abort, uri=https://x'),
      ),
      isTrue,
    );
    expect(
      FirebaseAiService.isTransientNetworkError(
        const SocketException('Failed host lookup'),
      ),
      isTrue,
    );
    expect(
      FirebaseAiService.isTransientNetworkError(Exception('quota exceeded')),
      isFalse,
    );
  });
}
