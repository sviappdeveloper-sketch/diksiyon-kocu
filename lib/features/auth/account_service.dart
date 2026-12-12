import 'dart:developer' as developer;
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/user_repository.dart';
import 'auth_service.dart';

/// How the signed-in user created the account.
enum AccountProvider { google, apple, password, other }

/// Sign in with Apple, e-mail sign-up/sign-in and account deletion.
/// (Google sign-in stays in [AuthService].)
abstract class AccountService {
  Future<AuthUser?> signInWithApple();

  Future<AuthUser> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  });

  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  });

  Future<void> sendPasswordReset(String email);

  AccountProvider currentProvider();

  /// Re-authenticates, deletes all cloud data, local data and the account.
  /// [password] is required for e-mail accounts.
  Future<void> deleteAccount({String? password});
}

class FirebaseAccountService implements AccountService {
  FirebaseAccountService(this._auth, this._users, {GoogleSignIn? googleSignIn})
    : _google = googleSignIn ?? GoogleSignIn.instance;

  final FirebaseAuth _auth;
  final UserRepository _users;
  final GoogleSignIn _google;

  static AppleAuthProvider _appleProvider() => AppleAuthProvider()
    ..addScope('email')
    ..addScope('name');

  @override
  Future<AuthUser?> signInWithApple() async {
    try {
      final credential = await _auth.signInWithProvider(_appleProvider());
      final user = credential.user;
      if (user == null) {
        throw const AuthException('Apple ile giriş yapılamadı.');
      }
      // Apple shares the name only on the first sign-in.
      final appleName = credential.additionalUserInfo?.profile?['name'];
      if ((user.displayName == null || user.displayName!.isEmpty) &&
          appleName is Map) {
        final full = [
          appleName['firstName'],
          appleName['lastName'],
        ].whereType<String>().join(' ').trim();
        if (full.isNotEmpty) await user.updateDisplayName(full);
      }
      await _users.ensureUserDocument(
        uid: user.uid,
        displayName: user.displayName,
        photoUrl: user.photoURL,
      );
      return AuthUser.fromFirebaseUser(_auth.currentUser ?? user);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'canceled' ||
          e.code == 'web-context-canceled' ||
          e.code == 'user-cancelled') {
        return null;
      }
      throw AuthException(mapFirebaseAuthError(e));
    }
  }

  @override
  Future<AuthUser> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user!;
      await user.updateDisplayName(name.trim());
      await _users.ensureUserDocument(uid: user.uid, displayName: name.trim());
      try {
        await user.sendEmailVerification();
      } catch (_) {}
      return AuthUser(
        uid: user.uid,
        displayName: name.trim(),
        email: user.email,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(mapFirebaseAuthError(e));
    }
  }

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return AuthUser.fromFirebaseUser(credential.user!);
    } on FirebaseAuthException catch (e) {
      throw AuthException(mapFirebaseAuthError(e));
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.setLanguageCode('tr');
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthException(mapFirebaseAuthError(e));
    }
  }

  @override
  AccountProvider currentProvider() {
    final ids =
        _auth.currentUser?.providerData.map((p) => p.providerId) ??
        const <String>[];
    if (ids.contains('apple.com')) return AccountProvider.apple;
    if (ids.contains('google.com')) return AccountProvider.google;
    if (ids.contains('password')) return AccountProvider.password;
    return AccountProvider.other;
  }

  @override
  Future<void> deleteAccount({String? password}) async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      // 1) Fresh sign-in, so the final delete cannot fail half way.
      switch (currentProvider()) {
        case AccountProvider.apple:
          final cred = await user.reauthenticateWithProvider(_appleProvider());
          // Apple requires revoking the Sign in with Apple token.
          final code = cred.additionalUserInfo?.authorizationCode;
          if (code != null) {
            try {
              await _auth.revokeTokenWithAuthorizationCode(code);
            } catch (error) {
              developer.log(
                'Apple token revoke failed',
                name: 'AccountService',
                error: error,
              );
            }
          }
        case AccountProvider.google:
          await ensureGoogleSignInInitialized(_google);
          final account = await _google.authenticate();
          final idToken = account.authentication.idToken;
          await user.reauthenticateWithCredential(
            GoogleAuthProvider.credential(idToken: idToken),
          );
        case AccountProvider.password:
          if (password == null || password.isEmpty) {
            throw const AuthException('Hesabı silmek için şifreni gir.');
          }
          await user.reauthenticateWithCredential(
            EmailAuthProvider.credential(
              email: user.email ?? '',
              password: password,
            ),
          );
        case AccountProvider.other:
          break;
      }

      // 2) Cloud data, 3) local data, 4) the account itself.
      await _users.deleteAllUserData(user.uid);
      await _clearLocalData();
      await user.delete();
      try {
        await _google.signOut();
      } catch (_) {}
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthException('Hesap silme iptal edildi.');
      }
      throw const AuthException(
        'Google ile kimliğin doğrulanamadı. Lütfen tekrar dene.',
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'canceled' || e.code == 'web-context-canceled') {
        throw const AuthException('Hesap silme iptal edildi.');
      }
      throw AuthException(mapFirebaseAuthError(e));
    }
  }

  /// Removes recordings, the AI voice cache and local settings.
  Future<void> _clearLocalData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    } catch (_) {}
    for (final getDir in [
      getApplicationDocumentsDirectory,
      getApplicationSupportDirectory,
      getTemporaryDirectory,
    ]) {
      try {
        final dir = await getDir();
        for (final entity in dir.listSync()) {
          final name = entity.path.split(Platform.pathSeparator).last;
          if (name == 'recordings' ||
              name == 'tts_cache' ||
              entity.path.toLowerCase().endsWith('.wav') ||
              entity.path.toLowerCase().endsWith('.m4a')) {
            await entity.delete(recursive: true);
          }
        }
      } catch (_) {}
    }
  }
}

/// Turkish messages for Firebase Auth errors.
String mapFirebaseAuthError(FirebaseAuthException error) {
  return switch (error.code) {
    'network-request-failed' =>
      'İnternet bağlantısı kurulamadı. Lütfen tekrar dene.',
    'email-already-in-use' =>
      'Bu e-posta ile zaten bir hesap var. Giriş yapmayı dene.',
    'invalid-email' => 'E-posta adresi geçerli görünmüyor.',
    'weak-password' => 'Şifre en az 8 karakter olmalı.',
    'user-not-found' ||
    'wrong-password' ||
    'invalid-credential' ||
    'INVALID_LOGIN_CREDENTIALS' => 'E-posta ya da şifre hatalı.',
    'too-many-requests' =>
      'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.',
    'requires-recent-login' =>
      'Güvenlik için yeniden giriş yapman gerekiyor. Çıkış yapıp tekrar gir.',
    'operation-not-allowed' =>
      'Bu giriş yöntemi henüz etkin değil. Lütfen başka bir yöntem dene.',
    'account-exists-with-different-credential' =>
      'Bu e-posta başka bir giriş yöntemiyle kayıtlı.',
    'user-disabled' => 'Bu hesap devre dışı bırakılmış.',
    _ => 'İşlem tamamlanamadı. Lütfen tekrar dene.',
  };
}

final accountServiceProvider = Provider<AccountService>((ref) {
  return FirebaseAccountService(
    FirebaseAuth.instance,
    ref.watch(userRepositoryProvider),
  );
});
