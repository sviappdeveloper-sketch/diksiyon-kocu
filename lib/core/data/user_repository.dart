import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_service.dart';
import 'models/user_profile.dart';

final userRepositoryProvider = Provider<UserRepository>((ref) {
  return UserRepository(FirebaseFirestore.instance);
});

final currentUserProfileProvider = StreamProvider<UserProfile?>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) {
    return Stream<UserProfile?>.value(null);
  }
  return ref.watch(userRepositoryProvider).watchUser(user.uid);
});

class UserRepository {
  UserRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) {
    return _firestore.collection('users').doc(uid);
  }

  /// Builds the initial `users/{uid}` document payload per ARCHITECTURE §7.
  static Map<String, dynamic> buildInitialUserData({
    required String uid,
    String? displayName,
    String? photoUrl,
    Object? createdAt,
  }) {
    final profile = UserProfile.initial(
      uid: uid,
      displayName: displayName,
      photoUrl: photoUrl,
    );
    return profile.toJson(
      createdAtValue: createdAt ?? FieldValue.serverTimestamp(),
    );
  }

  /// Creates `users/{uid}` if it does not exist yet. Existing user documents
  /// are left untouched so progress is preserved across sign-ins.
  Future<void> ensureUserDocument({
    required String uid,
    String? displayName,
    String? photoUrl,
  }) async {
    final docRef = _userDoc(uid);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) {
        transaction.set(
          docRef,
          buildInitialUserData(
            uid: uid,
            displayName: displayName,
            photoUrl: photoUrl,
          ),
        );
      }
    });
  }

  Future<UserProfile?> getUser(String uid) async {
    final snapshot = await _userDoc(uid).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) {
      return null;
    }
    return _fromFirestore(uid, data);
  }

  Stream<UserProfile?> watchUser(String uid) {
    return _userDoc(uid).snapshots().map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        return null;
      }
      return _fromFirestore(uid, data);
    });
  }

  UserProfile _fromFirestore(String uid, Map<String, dynamic> data) {
    final normalized = Map<String, dynamic>.from(data);
    final rawCreatedAt = normalized['createdAt'];
    if (rawCreatedAt is Timestamp) {
      normalized['createdAt'] = rawCreatedAt.toDate();
    }
    return UserProfile.fromJson(uid, normalized);
  }
}
