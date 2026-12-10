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

class FirebaseAuthService implements AuthService {
  FirebaseAuthService(
    this._firebaseAuth,
    this._userRepository, {
    GoogleSignIn? googleSignIn,
  }) : _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  final FirebaseAuth _firebaseAuth;
  final UserRepository _userRepository;
  final GoogleSignIn _googleSignIn;

  static Future<void>? _googleInitFuture;

  Future<void> _ensureGoogleSignInInitialized() {
    return _googleInitFuture ??= _googleSignIn.initialize();
  }

  @override
  Stream<AuthUser?> authStateChanges() {
    return _firebaseAuth.authStateChanges().map(
          (user) => user == null ? null : AuthUser.fromFirebaseUser(user),
        );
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

      final authorization = await account.authorizationClient
          .authorizationForScopes(const ['email']);
      final credential = GoogleAuthProvider.credential(
        idToken: idToken,
        accessToken: authorization?.accessToken,
      );

      final userCredential =
          await _firebaseAuth.signInWithCredential(credential);
      final user = userCredential.user;
      if (user == null) {
        throw const AuthException(
          'Oturum açılamadı. Lütfen tekrar deneyin.',
        );
      }

      await _userRepository.ensureUserDocument(
        uid: user.uid,
        displayName: user.displayName,
        photoUrl: user.photoURL,
      );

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
      _ =>
        'Google ile giriş yapılamadı. Lütfen bağlantınızı kontrol edip tekrar deneyin.',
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
