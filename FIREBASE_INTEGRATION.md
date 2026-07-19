# Firebase Integration Guide for MechaLine

This guide will help you integrate Firebase Authentication into the MechaLine Flutter application.

## Prerequisites

1. A Firebase account
2. Flutter SDK installed
3. The MechaLine Flutter project

## Step 1: Create a Firebase Project

1. Go to the [Firebase Console](https://console.firebase.google.com/)
2. Click "Add project"
3. Enter a project name (e.g., "MechaLine")
4. Follow the setup wizard to create your project

## Step 2: Register Your App with Firebase

### For Android:

1. In the Firebase console, click on your project
2. Click the Android icon to add an Android app
3. Enter your app's package name (e.g., `com.example.mechaline`)
4. Enter a nickname for your app (optional)
5. Enter your SHA-1 key (for Google Sign-In)
6. Click "Register app"
7. Download the `google-services.json` file
8. Place the file in the `android/app` directory of your Flutter project

### For iOS:

1. In the Firebase console, click on your project
2. Click the iOS icon to add an iOS app
3. Enter your app's bundle ID (e.g., `com.example.mechaline`)
4. Enter a nickname for your app (optional)
5. Click "Register app"
6. Download the `GoogleService-Info.plist` file
7. Place the file in the `ios/Runner` directory of your Flutter project

## Step 3: Add Firebase Dependencies

1. Add the following dependencies to your `pubspec.yaml` file:

```yaml
dependencies:
  firebase_core: ^2.15.0
  firebase_auth: ^4.7.2
  cloud_firestore: ^4.8.4
  firebase_storage: ^11.2.5
```

2. Run `flutter pub get` to install the dependencies

## Step 4: Initialize Firebase in Your App

1. Update your `main.dart` file to initialize Firebase:

```dart
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:mechaline/app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const MechaLineApp());
}
```

## Step 5: Update the Auth Service

1. Create a new file `lib/services/firebase_auth_service.dart`:

```dart
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:mechaline/models/user.dart';

class FirebaseAuthService {
  final firebase_auth.FirebaseAuth _firebaseAuth;

  FirebaseAuthService({
    firebase_auth.FirebaseAuth? firebaseAuth,
  }) : _firebaseAuth = firebaseAuth ?? firebase_auth.FirebaseAuth.instance;

  // Sign up with email and password
  Future<User> signUp({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String userType,
  }) async {
    try {
      final userCredential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Update user profile
      await userCredential.user?.updateDisplayName(name);

      // Create user in Firestore
      // TODO: Add Firestore integration

      return User(
        id: userCredential.user!.uid,
        name: name,
        email: email,
        phone: phone,
        userType: userType,
      );
    } catch (e) {
      throw Exception('Failed to sign up: $e');
    }
  }

  // Sign in with email and password
  Future<User> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final userCredential = await _firebaseAuth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Get user data from Firestore
      // TODO: Add Firestore integration

      return User(
        id: userCredential.user!.uid,
        name: userCredential.user!.displayName ?? '',
        email: userCredential.user!.email ?? '',
        phone: '', // Get from Firestore
        userType: '', // Get from Firestore
      );
    } catch (e) {
      throw Exception('Failed to sign in: $e');
    }
  }

  // Sign out
  Future<void> signOut() async {
    try {
      await _firebaseAuth.signOut();
    } catch (e) {
      throw Exception('Failed to sign out: $e');
    }
  }

  // Get current user
  User? getCurrentUser() {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      return null;
    }

    return User(
      id: user.uid,
      name: user.displayName ?? '',
      email: user.email ?? '',
      phone: '', // Get from Firestore
      userType: '', // Get from Firestore
    );
  }

  // Check if user is signed in
  bool isSignedIn() {
    return _firebaseAuth.currentUser != null;
  }

  // Get auth state changes
  Stream<User?> get authStateChanges {
    return _firebaseAuth.authStateChanges().map((user) {
      if (user == null) {
        return null;
      }

      return User(
        id: user.uid,
        name: user.displayName ?? '',
        email: user.email ?? '',
        phone: '', // Get from Firestore
        userType: '', // Get from Firestore
      );
    });
  }

  // Reset password
  Future<void> resetPassword(String email) async {
    try {
      await _firebaseAuth.sendPasswordResetEmail(email: email);
    } catch (e) {
      throw Exception('Failed to reset password: $e');
    }
  }
}
```

2. Update the `AuthProvider` to use Firebase authentication:

```dart
import 'package:flutter/material.dart';
import 'package:mechaline/models/user.dart';
import 'package:mechaline/services/firebase_auth_service.dart';

class AuthProvider extends ChangeNotifier {
  final FirebaseAuthService _authService = FirebaseAuthService();
  
  User? _currentUser;
  bool _isLoading = false;
  String? _error;
  
  User? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isAuthenticated => _currentUser != null;
  
  AuthProvider() {
    _initAuth();
  }
  
  Future<void> _initAuth() async {
    _currentUser = _authService.getCurrentUser();
    notifyListeners();
    
    // Listen for auth state changes
    _authService.authStateChanges.listen((user) {
      _currentUser = user;
      notifyListeners();
    });
  }
  
  Future<bool> register({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String userType,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    
    try {
      _currentUser = await _authService.signUp(
        name: name,
        email: email,
        password: password,
        phone: phone,
        userType: userType,
      );
      
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }
  
  Future<bool> login({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    
    try {
      _currentUser = await _authService.signIn(
        email: email,
        password: password,
      );
      
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }
  
  Future<void> logout() async {
    _isLoading = true;
    notifyListeners();
    
    try {
      await _authService.signOut();
      _currentUser = null;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
    }
  }
  
  Future<bool> resetPassword(String email) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    
    try {
      await _authService.resetPassword(email);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }
  
  void clearError() {
    _error = null;
    notifyListeners();
  }
}
```

## Step 6: Update the Login and Registration Screens

Update the login and registration screens to use the Firebase authentication methods.

## Step 7: Configure Firebase Authentication Methods

1. In the Firebase console, go to Authentication > Sign-in method
2. Enable Email/Password authentication
3. Optionally, enable other authentication methods like Google, Facebook, etc.

## Step 8: Set Up Firestore Database

1. In the Firebase console, go to Firestore Database
2. Click "Create database"
3. Choose a starting mode (Test mode or Production mode)
4. Select a location for your database
5. Click "Enable"

## Step 9: Create Firestore Collections

Create the following collections in Firestore:

1. `users`: Store user information
2. `service_requests`: Store service request information
3. `chats`: Store chat messages
4. `reviews`: Store reviews and ratings

## Step 10: Update Security Rules

Update the Firestore security rules to secure your data:

**IMPORTANT:** Copy these rules to your Firebase Console → Firestore Database → Rules tab:

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Users collection - users can read all, write only their own
    match /users/{userId} {
      allow read: if request.auth != null;
      allow write: if request.auth != null && request.auth.uid == userId;
    }
    
    // Service requests - authenticated users can create, read all, update/delete own or assigned
    match /serviceRequests/{requestId} {
      allow read: if request.auth != null;
      allow create: if request.auth != null;
      allow update, delete: if request.auth != null && (
        resource.data.client_id == request.auth.uid || 
        resource.data.mechanic_id == request.auth.uid
      );
    }
    
    // Chats collection with participants array
    match /chats/{chatId} {
      // Allow read if user is in the participants array
      allow read: if request.auth != null && 
        request.auth.uid in resource.data.participants;
      
      // Allow create if user is one of the participants being added
      allow create: if request.auth != null && 
        request.auth.uid in request.resource.data.participants;
      
      // Allow update if user is in the existing participants
      allow update: if request.auth != null && 
        request.auth.uid in resource.data.participants;
      
      // Messages subcollection within chats
      match /messages/{messageId} {
        // Allow read/write if user is a participant in the parent chat
        allow read, write: if request.auth != null && 
          request.auth.uid in get(/databases/$(database)/documents/chats/$(chatId)).data.participants;
      }
    }
    
    // Reviews collection
    match /reviews/{reviewId} {
      allow read: if request.auth != null;
      allow create: if request.auth != null;
      allow update, delete: if request.auth != null && 
        resource.data.client_id == request.auth.uid;
    }
  }
}
```

**How to apply these rules:**
1. Open [Firebase Console](https://console.firebase.google.com/)
2. Select your MechaLine project
3. Go to **Firestore Database** in the left sidebar
4. Click the **Rules** tab
5. Replace all content with the rules above
6. Click **Publish**

## Step 11: Set Up Firebase Storage

1. In the Firebase console, go to Storage
2. Click "Get started"
3. Choose a starting mode (Test mode or Production mode)
4. Select a location for your storage
5. Click "Done"

## Step 12: Update Storage Rules

Update the Firebase Storage rules to secure your files:

```
rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {
    match /users/{userId}/{allPaths=**} {
      allow read: if request.auth != null;
      allow write: if request.auth != null && request.auth.uid == userId;
    }
    
    match /service_requests/{requestId}/{allPaths=**} {
      allow read: if request.auth != null;
      allow write: if request.auth != null;
    }
    
    match /chats/{chatId}/{allPaths=**} {
      allow read: if request.auth != null;
      allow write: if request.auth != null;
    }
  }
}
```

## Step 13: Test Firebase Integration

1. Run your app and test the authentication flow
2. Verify that user data is being stored in Firestore
3. Test file uploads to Firebase Storage

## Additional Resources

- [Firebase Documentation](https://firebase.google.com/docs)
- [FlutterFire Documentation](https://firebase.flutter.dev/docs/overview/)
- [Firebase Authentication](https://firebase.google.com/docs/auth)
- [Cloud Firestore](https://firebase.google.com/docs/firestore)
- [Firebase Storage](https://firebase.google.com/docs/storage)

