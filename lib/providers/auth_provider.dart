import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/services/profile_data.dart';
import 'package:mechaline/services/notification_service.dart';
import 'package:mechaline/utils/ui_helpers.dart';

/// Web OAuth client from google-services.json (client_type 3). Supabase checks
/// the Google ID token's audience against the client IDs set in its dashboard.
const _googleWebClientId =
    '648317481380-sj6fqi1g4nq8gnqc3tppuuog095cd3ho.apps.googleusercontent.com';

/// Where the password-reset email link opens the app (see AndroidManifest).
const passwordResetRedirect = 'com.mechaline.mcp://reset-password';

class AuthProvider extends ChangeNotifier {
  final GoogleSignIn _googleSignIn =
      GoogleSignIn(scopes: ['email'], serverClientId: _googleWebClientId);
  late final StreamSubscription<AuthState> _authSub;

  User? get _user => db.auth.currentUser;
  bool get isAuthenticated => _user != null;

  // Screens use these instead of the auth user object.
  String? get uid => _user?.id;
  String? get email => _user?.email;
  String? get displayName =>
      _user?.userMetadata?['full_name'] ?? _user?.userMetadata?['name'] ?? _userProfile?['name'];
  String? get photoUrl =>
      _user?.userMetadata?['avatar_url'] ?? _user?.userMetadata?['picture'];
  String? get phone => _userProfile?['phone'];

  bool _isLoading = false;
  String? _error;
  Map<String, dynamic>? _userProfile;

  bool get isLoading => _isLoading;
  String? get error => _error;
  Map<String, dynamic>? get userProfile => _userProfile;

  AuthProvider() {
    _authSub = db.auth.onAuthStateChange.listen((s) {
      if (s.session != null &&
          (s.event == AuthChangeEvent.signedIn ||
              s.event == AuthChangeEvent.passwordRecovery ||
              s.event == AuthChangeEvent.initialSession)) {
        NotificationService().registerDevice();
      }
      if (sessionEnded(s)) {
        _userProfile = null;
        NotificationService().unregisterDevice();
      }
      notifyListeners(); // auto-login / auto-logout
    });
  }

  @override
  void dispose() {
    _authSub.cancel();
    super.dispose();
  }

  void _start() {
    _isLoading = true;
    _error = null;
    notifyListeners();
  }

  void _done([String? error]) {
    _isLoading = false;
    _error = error;
    notifyListeners();
  }

  static String _authMessage(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login credentials')) {
      return 'Incorrect email or password. If you haven\'t signed in since the app '
          'update, tap "Forgot password" to set a new password.';
    }
    if (m.contains('already registered')) return 'An account with this email already exists.';
    if (m.contains('email not confirmed')) return 'Please confirm your email first.';
    if (m.contains('expired') || m.contains('otp')) {
      return 'That code is wrong or has expired. Ask for a new one.';
    }
    if (e is AuthRetryableFetchException) return friendlyError(e.message);
    return e.message;
  }

  Future<Map<String, dynamic>?> _loadOwnProfile() async {
    final id = uid;
    if (id == null) return null;
    _userProfile = await fetchProfile(id, withPrivate: true);
    return _userProfile;
  }

  /// The sign-in event comes before the profile exists, and a phone can only be
  /// registered for a user with a profile: do it here for new users.
  Future<void> _createProfile(Map<String, dynamic> row) async {
    await db.from('profiles').insert(row);
    NotificationService().registerDevice();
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
      _start();
      final res = await db.auth.signUp(
          email: email, password: password, data: {'name': name});
      final user = res.user;
      if (user == null || res.session == null) {
        throw const AuthException('Sign-up needs email confirmation; turn it off in Supabase.');
      }
      await _createProfile({
        'id': user.id, 'name': name, 'phone': phone, 'user_type': userType,
      });
      await _loadOwnProfile();
      _done();
      return true;
    } on AuthException catch (e) {
      _done(_authMessage(e));
      return false;
    } catch (e) {
      _done(friendlyError(e));
      return false;
    }
  }

  /// LOGIN
  Future<bool> login({required String email, required String password}) async {
    try {
      _start();
      final res = await db.auth.signInWithPassword(email: email, password: password);
      final user = res.user;
      if (user == null) throw Exception('Login failed');

      // Accounts without a profile (or role) default to client, as before.
      if (await _loadOwnProfile() == null) {
        await _createProfile({
          'id': user.id,
          'name': displayName ?? 'User', 'phone': '', 'user_type': 'client',
        });
        await _loadOwnProfile();
      }
      _done();
      return true;
    } on AuthException catch (e) {
      _done(_authMessage(e));
      return false;
    } catch (e) {
      _done(friendlyError(e));
      return false;
    }
  }

  /// LOGOUT
  Future<void> logout() async {
    _userProfile = null;
    _error = null;
    try {
      await setOnline(false);
    } catch (_) {}
    await NotificationService().unregisterDevice();
    try {
      await db.auth.signOut();
      await _googleSignIn.signOut();
    } catch (e) {
      debugPrint('Logout error: $e');
    }
    notifyListeners();
  }

  /// UPDATE PROFILE (merge updates into the signed-in user's profile)
  Future<void> updateProfile(Map<String, dynamic> updates) async {
    final id = uid;
    if (id == null) throw Exception('Not authenticated');
    try {
      _start();
      await saveProfileUpdates(id, updates);
      _userProfile = {...?_userProfile, ...updates};
      _done();
    } catch (e) {
      _done(friendlyError(e));
      rethrow;
    }
  }

  /// Live profile of the signed-in user.
  Stream<Map<String, dynamic>?> get userStream {
    final id = uid;
    return id == null ? const Stream.empty() : watchProfile(id);
  }

  /// Any user's profile (plain data with 'id'), or null if missing.
  Future<Map<String, dynamic>?> getUserById(String id) => fetchProfile(id);

  /// Live profile of any user.
  Stream<Map<String, dynamic>?> watchUser(String id) => watchProfile(id);

  /// Heartbeat: online = last_seen within the last 10 minutes.
  Future<void> setOnline(bool online) async {
    final id = uid;
    if (id == null) return;
    await db.from('profiles').update({'last_seen': online ? nowIso() : null}).eq('id', id);
  }

  /// GET USER TYPE (null when the user has no profile yet). Throws when the
  /// profile can't be loaded, e.g. offline.
  Future<String?> getUserType() async {
    if (!isAuthenticated) return null;
    final p = await _loadOwnProfile().timeout(const Duration(seconds: 15));
    return p?['user_type'] as String?;
  }

  /// FETCH USER PROFILE
  Future<Map<String, dynamic>?> fetchUserProfile() async {
    try {
      final p = await _loadOwnProfile();
      notifyListeners();
      return p;
    } catch (e) {
      debugPrint('Error fetching user profile: $e');
      return null;
    }
  }

  /// GET USER PROFILE (does not touch the cache)
  Future<Map<String, dynamic>?> getUserProfile() async {
    final id = uid;
    if (id == null) return null;
    try {
      return await fetchProfile(id, withPrivate: true);
    } catch (e) {
      debugPrint('getUserProfile error: $e');
      return null;
    }
  }

  /// REFRESH USER PROFILE
  Future<void> refreshUserProfile() async {
    await fetchUserProfile();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// RESET PASSWORD: emails a code (works wherever the email is read).
  Future<bool> resetPassword(String email) async {
    try {
      _start();
      await db.auth.resetPasswordForEmail(email, redirectTo: passwordResetRedirect);
      _done();
      return true;
    } on AuthException catch (e) {
      _done(_authMessage(e));
      return false;
    } catch (e) {
      _done(friendlyError(e));
      return false;
    }
  }

  /// Signs in with the code from the reset email. The app then asks for
  /// the new password (see main.dart), as it does after opening the link.
  Future<bool> verifyResetCode(String email, String code) async {
    try {
      _start();
      await db.auth.verifyOTP(type: OtpType.recovery, email: email, token: code);
      _done();
      return true;
    } on AuthException catch (e) {
      _done(_authMessage(e));
      return false;
    } catch (e) {
      _done(friendlyError(e));
      return false;
    }
  }

  /// Sets the new password after a reset code or link.
  Future<bool> setNewPassword(String password) async {
    try {
      _start();
      await db.auth.updateUser(UserAttributes(password: password));
      _done();
      return true;
    } on AuthException catch (e) {
      _done(_authMessage(e));
      return false;
    } catch (e) {
      _done(friendlyError(e));
      return false;
    }
  }

  /// GOOGLE SIGN-IN
  Future<Map<String, dynamic>?> signInWithGoogle() async {
    try {
      _start();
      // Clear last used Google account to force the account chooser.
      try {
        await _googleSignIn.signOut();
      } catch (_) {}

      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        _done(); // cancelled
        return null;
      }
      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;
      if (idToken == null) throw Exception('Google did not return an ID token');

      final res = await db.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: googleAuth.accessToken,
      );
      final user = res.user;
      if (user == null) throw Exception('Google sign-in failed');

      if (await _loadOwnProfile() == null) {
        _done();
        return {
          'isNewUser': true,
          'uid': user.id,
          'name': googleUser.displayName ?? displayName ?? '',
          'email': user.email ?? googleUser.email,
          'photoUrl': googleUser.photoUrl ?? photoUrl,
        };
      }
      _done();
      return {'isNewUser': false, 'userType': _userProfile?['user_type']};
    } on AuthException catch (e) {
      _done(_authMessage(e));
      return null;
    } catch (e) {
      _done(friendlyError(e));
      return null;
    }
  }

  /// Completes Google sign-up with user type, optional password and optional CNIC.
  Future<bool> completeGoogleSignUp({
    required String userType,
    String? phone,
    String? password,
    String? cnic,
  }) async {
    try {
      _start();
      final user = _user;
      if (user == null) throw Exception('No user found');

      if (password != null && password.trim().isNotEmpty) {
        try {
          await db.auth.updateUser(UserAttributes(password: password.trim()));
        } catch (e) {
          debugPrint('Error setting password for Google account: $e');
        }
      }

      // The database forces new mechanics to 'pending' (bug #1).
      await _createProfile({
        'id': user.id,
        'name': displayName ?? '',
        'phone': phone ?? '',
        'user_type': userType,
        'profile_image': photoUrl,
      });
      if (cnic != null && cnic.isNotEmpty) {
        await db.from('profile_private').upsert({'id': user.id, 'cnic': cnic});
      }
      await _loadOwnProfile();
      _done();
      return true;
    } catch (e) {
      _done(friendlyError(e));
      return false;
    }
  }
}
