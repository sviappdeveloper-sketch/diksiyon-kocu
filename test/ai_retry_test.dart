import 'dart:io';

import 'package:diksiyon_kocu/core/ai/ai_config.dart';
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
  test('kota ve yoğunluk hatalarında sıradaki model denenir', () {
    expect(
      AiConfig.shouldTryNextModel(
        'You exceeded your current quota, please check your plan',
      ),
      isTrue,
    );
    expect(AiConfig.shouldTryNextModel('model is overloaded (503)'), isTrue);
    expect(AiConfig.shouldTryNextModel('API key not valid'), isFalse);
  });
}
