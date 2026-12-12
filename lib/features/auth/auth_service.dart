import 'dart:async';
import 'dart:developer' as developer;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/data/user_repository.dart';

class AuthUser {
  const AuthUser({
    required this.uid,
    this.displayName,
    this.email,
    this.photoUrl,
  });

  factory AuthUser.fromFirebaseUser(User user) {
    return AuthUser(
      uid: user.uid,
      displayName: user.displayName,
      email: user.email,
      photoUrl: user.photoURL,
    );
  }

  final String uid;
  final String? displayName;
  final String? email;
  final String? photoUrl;
}

class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class AuthService {
  Stream<AuthUser?> authStateChanges();
  Future<AuthUser?> signInWithGoogle();
  Future<void> signOut();
}

typedef EnsureUserDocumentFn = Future<void> Function({
  required String uid,
  String? displayName,
  String? photoUrl,
});

typedef ErrorLoggerFn = void Function(
  String message,
  Object error,
  StackTrace stackTrace,
);

/// Ensures `users/{uid}` exists at most once per uid per session without
/// blocking UI or surfacing errors to the caller.
class UserDocumentEnsurer {
  UserDocumentEnsurer(this._ensureUserDocument, {ErrorLoggerFn? onError})
    : _onError = onError ?? _defaultLog;

  final EnsureUserDocumentFn _ensureUserDocument;
  final ErrorLoggerFn _onError;
  final Set<String> _ensuredUids = <String>{};

  void markEnsured(String uid) {
    _ensuredUids.add(uid);
  }

  void ensureOnce(AuthUser user) {
    if (!_ensuredUids.add(user.uid)) return;
    unawaited(_run(user));
  }

  Future<void> _run(AuthUser user) async {
    try {
      await _ensureUserDocument(
        uid: user.uid,
        displayName: user.displayName,
        photoUrl: user.photoUrl,
      );
    } catch (error, stackTrace) {
      _onError(
        'Failed to ensure user document for uid=${user.uid}',
        error,
        stackTrace,
      );
    }
  }

  static void _defaultLog(String message, Object error, StackTrace stackTrace) {
    developer.log(
      message,
      name: 'UserDocumentEnsurer',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

Future<void>? _googleInitFuture;

/// `GoogleSignIn.initialize` must run exactly once per app process.
Future<void> ensureGoogleSignInInitialized(GoogleSignIn googleSignIn) {
  return _googleInitFuture ??= googleSignIn.initialize();
}

class FirebaseAuthService implements AuthService {
  FirebaseAuthService(
    this._firebaseAuth,
    this._userRepository, {
    GoogleSignIn? googleSignIn,
    UserDocumentEnsurer? userDocumentEnsurer,
  }) : _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
       _userDocumentEnsurer =
           userDocumentEnsurer ??
           UserDocumentEnsurer(_userRepository.ensureUserDocument);

  final FirebaseAuth _firebaseAuth;
  final UserRepository _userRepository;
  final GoogleSignIn _googleSignIn;
  final UserDocumentEnsurer _userDocumentEnsurer;

  Future<void> _ensureGoogleSignInInitialized() =>
      ensureGoogleSignInInitialized(_googleSignIn);

  @override
  Stream<AuthUser?> authStateChanges() {
    return _firebaseAuth.authStateChanges().map((user) {
      if (user == null) return null;
      final authUser = AuthUser.fromFirebaseUser(user);
      _userDocumentEnsurer.ensureOnce(authUser);
      return authUser;
    });
  }

  @override
  Future<AuthUser?> signInWithGoogle() async {
    try {
      await _ensureGoogleSignInInitialized();
      final account = await _googleSignIn.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthException(
          'Google kimlik doğrulama bilgisi alınamadı. Lütfen tekrar deneyin.',
        );
      }

      final credential = GoogleAuthProvider.credential(
        idToken: idToken,
        accessToken: null,
      );

      final userCredential = await _firebaseAuth.signInWithCredential(
        credential,
      );
      final user = userCredential.user;
      if (user == null) {
        throw const AuthException('Oturum açılamadı. Lütfen tekrar deneyin.');
      }

      await _userRepository.ensureUserDocument(
        uid: user.uid,
        displayName: user.displayName,
        photoUrl: user.photoURL,
      );
      _userDocumentEnsurer.markEnsured(user.uid);

      return AuthUser.fromFirebaseUser(user);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      throw AuthException(_mapGoogleSignInError(e));
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseAuthError(e));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        'Giriş sırasında bir hata oluştu. İnternet bağlantınızı kontrol edip tekrar deneyin.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    await _firebaseAuth.signOut();
    try {
      await _ensureGoogleSignInInitialized();
      await _googleSignIn.signOut();
    } catch (_) {
      // Signing out of Firebase is authoritative even if GoogleSignIn cache clear fails.
    }
  }

  String _mapGoogleSignInError(GoogleSignInException error) {
    return switch (error.code) {
      GoogleSignInExceptionCode.clientConfigurationError ||
      GoogleSignInExceptionCode.providerConfigurationError =>
        'Google ile giriş yapılandırması tamamlanmamış görünüyor.',
      GoogleSignInExceptionCode.uiUnavailable =>
        'Giriş penceresi açılamadı. Lütfen tekrar deneyin.',
      _ => 'Google ile giriş yapılamadı. Lütfen bağlantınızı kontrol edip tekrar deneyin.',
    };
  }

  String _mapFirebaseAuthError(FirebaseAuthException error) {
    return switch (error.code) {
      'network-request-failed' =>
        'İnternet bağlantısı kurulamadı. Lütfen tekrar deneyin.',
      'account-exists-with-different-credential' =>
        'Bu e-posta başka bir giriş yöntemiyle kayıtlı.',
      'user-disabled' => 'Bu hesap devre dışı bırakılmış.',
      _ => 'Giriş yapılamadı. Lütfen tekrar deneyin.',
    };
  }
}

final authServiceProvider = Provider<AuthService>((ref) {
  return FirebaseAuthService(
    FirebaseAuth.instance,
    ref.watch(userRepositoryProvider),
  );
});

final authStateProvider = StreamProvider<AuthUser?>((ref) {
  return ref.watch(authServiceProvider).authStateChanges();
});
