import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mechaline/utils/constants.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Register a new user (email/password) and create profile in Firestore
  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String userType, // 'client' or 'mechanic'
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      await cred.user?.updateDisplayName(name);

      final uid = cred.user?.uid;
      if (uid == null) throw Exception("Registration failed: UID is null");

      final profile = {
        'id': uid,
        'name': name,
        'email': email,
        'phone': phone,
        'user_type': userType,
        'created_at': FieldValue.serverTimestamp(),
      };

      await _db.collection('users').doc(uid).set(profile, SetOptions(merge: true));

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppConstants.userIdKey, uid);
      await prefs.setString(AppConstants.userTypeKey, userType);

      final idToken = await cred.user!.getIdToken();
      if (idToken != null) {
        await prefs.setString(AppConstants.tokenKey, idToken);
      }

      return {
        'token': idToken,
        'user': profile,
      };
    } catch (e) {
      debugPrint('register error: $e');
      rethrow;
    }
  }

  // Login user (email/password)
  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user?.uid;
      if (uid == null) throw Exception("Login failed: UID is null");

      final snap = await _db.collection('users').doc(uid).get();
      final userDoc = snap.data() ?? {
        'id': uid,
        'name': cred.user?.displayName ?? '',
        'email': cred.user?.email ?? email,
        'user_type': 'client', // default if absent
      };

      final prefs = await SharedPreferences.getInstance();
      final idToken = await cred.user!.getIdToken(true);

      if (idToken != null) {
        await prefs.setString(AppConstants.tokenKey, idToken);
      }
      await prefs.setString(AppConstants.userIdKey, uid);
      await prefs.setString(
        AppConstants.userTypeKey,
        (userDoc['user_type'] as String?) ?? 'client',
      );

      return {
        'token': idToken,
        'user': userDoc,
      };
    } catch (e) {
      debugPrint('login error: $e');
      rethrow;
    }
  }

  // Logout user
  Future<void> logout() async {
    try {
      await _auth.signOut();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(AppConstants.tokenKey);
      await prefs.remove(AppConstants.userIdKey);
      await prefs.remove(AppConstants.userTypeKey);
    } catch (e) {
      debugPrint('logout error: $e');
      rethrow;
    }
  }

  // Get user profile (from Firestore)
  Future<Map<String, dynamic>> getUserProfile() async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Not authenticated');

      final snap = await _db.collection('users').doc(user.uid).get();
      final data = snap.data();
      if (data == null) throw Exception('Profile not found');

      return data;
    } catch (e) {
      debugPrint('getUserProfile error: $e');
      rethrow;
    }
  }

  // Update user profile (Firestore)
  Future<Map<String, dynamic>> updateUserProfile({
    required Map<String, dynamic> userData,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Not authenticated');

      await _db.collection('users').doc(user.uid).set(userData, SetOptions(merge: true));

      if (userData.containsKey('name')) {
        await user.updateDisplayName(userData['name'] as String);
      }

      final snap = await _db.collection('users').doc(user.uid).get();
      return snap.data() ?? {};
    } catch (e) {
      debugPrint('updateUserProfile error: $e');
      rethrow;
    }
  }

  // Check if user is logged in
  bool isLoggedIn() {
    return _auth.currentUser != null;
  }

  // Get stored token (Firebase ID token)
  Future<String?> getToken() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return null;

      final token = await user.getIdToken(true);
      final prefs = await SharedPreferences.getInstance();

      if (token != null) {
        await prefs.setString(AppConstants.tokenKey, token);
      }

      return token;
    } catch (e) {
      debugPrint('getToken error: $e');
      return null;
    }
  }

  // Get stored user ID
  String? getUserId() {
    return _auth.currentUser?.uid;
  }

  // Get stored user type
  Future<String?> getUserType() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(AppConstants.userTypeKey);
      if (cached != null) return cached;

      final uid = _auth.currentUser?.uid;
      if (uid == null) return null;

      final snap = await _db.collection('users').doc(uid).get();
      final userType = snap.data()?['user_type'] as String?;
      if (userType != null) {
        await prefs.setString(AppConstants.userTypeKey, userType);
      }
      return userType;
    } catch (e) {
      debugPrint('getUserType error: $e');
      return null;
    }
  }

  // Forgot password
  Future<Map<String, dynamic>> forgotPassword({required String email}) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
      return {'message': 'Password reset email sent'};
    } catch (e) {
      debugPrint('forgotPassword error: $e');
      rethrow;
    }
  }
}
