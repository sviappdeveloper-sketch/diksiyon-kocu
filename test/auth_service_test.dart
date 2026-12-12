import 'dart:async';

import 'package:diksiyon_kocu/features/auth/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserDocumentEnsurer', () {
    test(
      'calls ensureUserDocument once per uid and skips duplicate emissions',
      () async {
        final calls = <({String uid, String? displayName, String? photoUrl})>[];
        final ensurer = UserDocumentEnsurer(({
          required String uid,
          String? displayName,
          String? photoUrl,
        }) async {
          calls.add((uid: uid, displayName: displayName, photoUrl: photoUrl));
        });

        const user1 = AuthUser(
          uid: 'uid-1',
          displayName: 'Ayşe Yılmaz',
          photoUrl: 'https://example.com/a.png',
        );
        const user2 = AuthUser(uid: 'uid-2', displayName: 'Mehmet Kaya');

        ensurer.ensureOnce(user1);
        ensurer.ensureOnce(user1);
        ensurer.ensureOnce(user2);
        await Future<void>.delayed(Duration.zero);

        expect(calls, hasLength(2));
        expect(calls[0].uid, 'uid-1');
        expect(calls[0].displayName, 'Ayşe Yılmaz');
        expect(calls[0].photoUrl, 'https://example.com/a.png');
        expect(calls[1].uid, 'uid-2');
      },
    );

    test('markEnsured prevents redundant call for the same uid', () async {
      var callCount = 0;
      final ensurer = UserDocumentEnsurer(({
        required String uid,
        String? displayName,
        String? photoUrl,
      }) async {
        callCount++;
      });

      ensurer.markEnsured('uid-1');
      ensurer.ensureOnce(const AuthUser(uid: 'uid-1'));
      await Future<void>.delayed(Duration.zero);

      expect(callCount, 0);
    });

    test('is non-blocking and logs errors without throwing', () async {
      final completer = Completer<void>();
      final logged = <String>[];

      final ensurer = UserDocumentEnsurer(
        ({required String uid, String? displayName, String? photoUrl}) =>
            completer.future,
        onError: (message, error, _) {
          logged.add('$message: $error');
        },
      );

      // Returns immediately while ensureUserDocument is still pending.
      ensurer.ensureOnce(const AuthUser(uid: 'uid-err'));
      expect(logged, isEmpty);

      completer.completeError(StateError('firestore unavailable'));
      await Future<void>.delayed(Duration.zero);

      expect(logged, hasLength(1));
      expect(logged.first, contains('uid-err'));
      expect(logged.first, contains('firestore unavailable'));
    });
  });
}
