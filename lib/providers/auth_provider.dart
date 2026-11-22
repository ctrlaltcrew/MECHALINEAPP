import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/services/firestore_utils.dart';

class AuthProvider extends ChangeNotifier {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  late final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email'],
  );

  User? get firebaseUser => _auth.currentUser;
  bool get isAuthenticated => firebaseUser != null;

  // Screens use these instead of the Firebase user object.
  String? get uid => firebaseUser?.uid;
  String? get email => firebaseUser?.email;
  String? get displayName => firebaseUser?.displayName;
  String? get photoUrl => firebaseUser?.photoURL;
  String? get phone => firebaseUser?.phoneNumber;

  DocumentReference<Map<String, dynamic>> _userDoc(String id) =>
      _firestore.collection('users').doc(id);

  static Map<String, dynamic> get _newStamps => {
        'created_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      };

  bool _isLoading = false;
  String? _error;
  Map<String, dynamic>? _userProfile;

  bool get isLoading => _isLoading;
  String? get error => _error;
  Map<String, dynamic>? get userProfile => _userProfile;

  AuthProvider() {
    _auth.authStateChanges().listen((user) {
      notifyListeners(); // auto-login / auto-logout
    });
  }

  /// REGISTER
  Future<bool> register({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String userType,
  }) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      final cred = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      final profileData = {
        'id': cred.user!.uid,
        'name': name,
        'email': email,
        'phone': phone,
        'user_type': userType,
        'is_online': false,
      };

      await _userDoc(cred.user!.uid).set({...profileData, ..._newStamps});
      _userProfile = profileData;

      _isLoading = false;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _isLoading = false;
      _error = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  /// LOGIN
  Future<bool> login({
    required String email,
    required String password,
  }) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      // Sign in with FirebaseAuth
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = credential.user;
      if (user == null) throw Exception("Login failed");

      // Delay to allow Firebase to stabilize
      await Future.delayed(const Duration(milliseconds: 500));

      // Try to load Firestore profile with retry logic
      Map<String, dynamic>? profileData;

      for (int attempt = 0; attempt < 3; attempt++) {
        try {
          final doc = await _userDoc(user.uid).get().timeout(
                    const Duration(seconds: 10),
                    onTimeout: () => throw Exception("Firestore timeout"),
                  );

          if (doc.exists) {
            profileData = plainData(doc);
            debugPrint(
                'Login: Successfully loaded Firestore profile on attempt ${attempt + 1}');
            break;
          }
        } on Exception {
          if (attempt < 2) {
            // Exponential backoff: 800ms, then 1600ms
            await Future.delayed(Duration(milliseconds: 800 * (attempt + 1)));
          }
        }
      }

      // If Firestore read fails, create/ensure the user doc exists with default values
      if (profileData == null) {
        debugPrint(
            'Login: Firestore doc not found or empty after retries. Creating default profile.');
        final defaultProfile = {
          'id': user.uid,
          'email': user.email ?? email,
          'name': user.displayName ?? 'User',
          'phone': '',
          'user_type': 'client', // Default to client
          'is_online': true,
        };

        try {
          // Use merge: true to avoid overwriting existing data
          await _userDoc(user.uid)
              .set({...defaultProfile, ..._newStamps}, SetOptions(merge: true));
          profileData = defaultProfile;
          debugPrint('Login: Default profile created/merged in Firestore');
        } catch (e) {
          debugPrint('Login: Error writing default profile: $e');
        }
      }

      _userProfile = profileData ??
          {
            'id': user.uid,
            'email': user.email ?? email,
            'name': user.displayName ?? 'User',
          };

      _isLoading = false;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _isLoading = false;
      switch (e.code) {
        case 'user-not-found':
          _error = 'No account found for this email.';
          break;
        case 'wrong-password':
          _error = 'Incorrect password. Please try again.';
          break;
        case 'user-disabled':
          _error = 'This account has been disabled.';
          break;
        default:
          _error = e.message ?? 'Login failed. Please try again.';
      }
      notifyListeners();
      return false;
    } catch (e) {
      _isLoading = false;
      // Check if this is a Pigeon/platform channel type error
      if (e.toString().contains('PigeonUserDetails') ||
          e.toString().contains('List<Object?>') ||
          e.toString().contains('type cast') ||
          e.toString().contains('is not a subtype')) {
        debugPrint('Pigeon type casting error caught and suppressed: $e');
        _error = 'Connection issue - please try again';
      } else {
        _error = e.toString();
      }
      notifyListeners();
      return false;
    }
  }

  /// LOGOUT
  Future<void> logout() async {
    _userProfile = null; // Clear cached profile
    _error = null; // Clear any errors
    try {
      await _auth.signOut();
      await _googleSignIn.signOut();
    } catch (e) {
      debugPrint('Logout error: $e');
    }
    notifyListeners();
  }

  /// UPDATE PROFILE (merge updates into users doc)
  Future<void> updateProfile(Map<String, dynamic> updates) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw Exception('Not authenticated');
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      await _userDoc(uid).set(
          {...updates, 'updated_at': FieldValue.serverTimestamp()},
          SetOptions(merge: true));

      // Merge into local cached profile map if present
      _userProfile = {...?_userProfile, ...updates};

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// GET USER DATA STREAM
  Stream<Map<String, dynamic>?> get userStream {
    if (firebaseUser == null) {
      return const Stream.empty();
    }
    return _userDoc(firebaseUser!.uid)
        .snapshots()
        .map((d) => d.exists ? docToMap(d) : null);
  }

  /// Any user's profile (plain data with 'id'), or null if missing.
  Future<Map<String, dynamic>?> getUserById(String id) async {
    final d = await _userDoc(id).get();
    return d.exists ? docToMap(d) : null;
  }

  /// Live profile of any user.
  Stream<Map<String, dynamic>?> watchUser(String id) => _userDoc(id)
      .snapshots()
      .map((d) => d.exists ? docToMap(d) : null);

  /// Heartbeat: marks the signed-in user online/offline and stamps last_seen.
  Future<void> setOnline(bool online) async {
    final id = uid;
    if (id == null) return;
    await _userDoc(id).set({
      'is_online': online,
      'last_seen': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// GET USER TYPE
  Future<String?> getUserType() async {
    if (firebaseUser == null) return null;

    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        final snap = await _userDoc(firebaseUser!.uid).get().timeout(
              const Duration(seconds: 10),
              onTimeout: () =>
                  throw Exception('Firestore timeout getting user type'),
            );

        final data = snap.exists ? plainData(snap) : null;
        if (data == null) {
          if (attempt < 2) {
            debugPrint(
                'getUserType: Firestore document is null on attempt ${attempt + 1}, retrying...');
            await Future.delayed(Duration(milliseconds: 800 * (attempt + 1)));
            continue;
          }
          debugPrint(
              'getUserType: Firestore document is null for uid ${firebaseUser!.uid} after retries');
          return null;
        }

        // Cache user profile in memory
        _userProfile = data;

        // Check snake_case field (actual Firestore schema)
        var userType = data['user_type'] as String?;
        if (userType == null) {
          debugPrint('getUserType: user_type field is null or missing. Defaulting to client.');
          userType = 'client';
          try {
            await _userDoc(firebaseUser!.uid).update({'user_type': 'client'});
            _userProfile?['user_type'] = 'client';
          } catch (e) {
            debugPrint('Failed to update missing user_type to client: $e');
          }
        }

        debugPrint('getUserType: Successfully retrieved user_type=$userType');
        return userType;
      } on Exception catch (e) {
        // Catch Pigeon type casting errors
        if (e.toString().contains('PigeonUserDetails') ||
            e.toString().contains('List<Object?>') ||
            e.toString().contains('type cast')) {
          debugPrint(
              'getUserType: Pigeon type error on attempt ${attempt + 1} (will retry): $e');
          if (attempt < 2) {
            await Future.delayed(Duration(milliseconds: 800 * (attempt + 1)));
            continue;
          }
          // After final attempt, try SharedPreferences fallback
          try {
            final prefs = await SharedPreferences.getInstance();
            return prefs.getString(AppConstants.userTypeKey);
          } catch (_) {
            return 'client'; // Default fallback
          }
        }
        debugPrint('getUserType exception on attempt ${attempt + 1}: $e');
        if (attempt < 2) {
          await Future.delayed(Duration(milliseconds: 800 * (attempt + 1)));
          continue;
        }
        return null;
      }
    }
    return null;
  }

  /// FETCH USER PROFILE
  Future<Map<String, dynamic>?> fetchUserProfile() async {
    if (firebaseUser == null) return null;
    try {
      final doc = await _userDoc(firebaseUser!.uid).get();
      if (doc.exists) {
        _userProfile = plainData(doc);
        notifyListeners();
        return _userProfile;
      }
    } catch (e) {
      debugPrint('Error fetching user profile: $e');
    }
    return null;
  }

  /// GET USER PROFILE
  Future<Map<String, dynamic>?> getUserProfile() async {
    if (firebaseUser == null) return null;

    try {
      final snap = await _userDoc(firebaseUser!.uid).get().timeout(
            const Duration(seconds: 10),
            onTimeout: () =>
                throw Exception('Firestore timeout getting user profile'),
          );

      final data = snap.exists ? plainData(snap) : null;
      if (data == null) {
        debugPrint('getUserProfile: Firestore document is null');
        return null;
      }

      // Data is guaranteed to be Map<String, dynamic> after null check
      return data;
    } on Exception catch (e) {
      debugPrint('getUserProfile exception: $e');
      return null;
    } catch (e) {
      debugPrint(
          'getUserProfile unexpected error: $e (type: ${e.runtimeType})');
      return null;
    }
  }

  /// REFRESH USER PROFILE from Firestore
  Future<void> refreshUserProfile() async {
    if (firebaseUser == null) return;

    try {
      final snap = await _userDoc(firebaseUser!.uid).get();
      if (snap.exists) {
        _userProfile = plainData(snap);
        notifyListeners();
        debugPrint('Profile refreshed from Firestore');
      }
    } catch (e) {
      debugPrint('Error refreshing profile: $e');
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// RESET PASSWORD - Send password reset email
  Future<bool> resetPassword(String email) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      await _auth.sendPasswordResetEmail(email: email);

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// GOOGLE SIGN-IN
  Future<Map<String, dynamic>?> signInWithGoogle() async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      // Clear last used Google account to force account chooser
      try {
        await _googleSignIn.signOut();
      } catch (e) {
        debugPrint('Google Sign-In: SignOut error before signin: $e');
      }

      // Trigger Google Sign-In flow
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        // User canceled the sign-in
        _isLoading = false;
        notifyListeners();
        return null;
      }

      // Obtain auth details
      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      // Create credential
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      // Sign in to Firebase with Google credentials
      final userCredential = await _auth.signInWithCredential(credential);
      final user = userCredential.user;

      if (user == null) throw Exception('Google sign-in failed');

      // Check if user exists in Firestore
      final docSnap = await _userDoc(user.uid).get();

      if (!docSnap.exists) {
        // New user - need to complete profile with user type
        _isLoading = false;
        notifyListeners();
        return {
          'isNewUser': true,
          'uid': user.uid,
          'name': user.displayName ?? '',
          'email': user.email ?? '',
          'photoUrl': user.photoURL,
        };
      }

      // Existing user - load profile
      _userProfile = plainData(docSnap);
      _isLoading = false;
      notifyListeners();

      return {
        'isNewUser': false,
        'userType': _userProfile?['user_type'],
      };
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  /// Complete Google Sign-In registration with user type, optional password, and optional cnic
  Future<bool> completeGoogleSignUp({
    required String userType,
    String? phone,
    String? password,
    String? cnic,
  }) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      final user = _auth.currentUser;
      if (user == null) throw Exception('No user found');

      if (password != null && password.trim().isNotEmpty) {
        try {
          await user.updatePassword(password.trim());
        } catch (pwErr) {
          print('Error setting password for Google account: $pwErr');
        }
      }

      final profileData = {
        'id': user.uid,
        'name': user.displayName ?? '',
        'email': user.email ?? '',
        'phone': phone ?? '',
        'user_type': userType,
        'cnic': cnic ?? '',
        'profile_image': user.photoURL,
        // Mechanics always start pending; only an admin approves (bug #1).
        if (userType == AppConstants.userTypeMechanic) 'approval_status': 'pending',
      };

      await _userDoc(user.uid).set({...profileData, ..._newStamps});
      _userProfile = profileData;

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }
}
