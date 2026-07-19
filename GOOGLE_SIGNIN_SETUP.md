# Google Sign-In Setup Guide

## Overview
Google Sign-In has been integrated into MechaLine for both Login and Register screens. Users can now authenticate using their existing Google accounts.

## Features Implemented

### 1. **Login Screen**
- Google Sign-In button below the email/password login
- Automatic user type detection for returning users
- New users are prompted to select account type (Client/Mechanic)

### 2. **Register Screen**
- Google Sign-In button as alternative registration method
- Uses the selected user type (Client/Mechanic) from the registration form
- Seamless integration with existing registration flow

### 3. **Auth Provider**
- `signInWithGoogle()` - Handles Google authentication flow
- `completeGoogleSignUp()` - Completes profile setup for new Google users
- Automatic Firestore profile creation/retrieval

## Firebase Console Configuration Required

### Step 1: Enable Google Sign-In in Firebase
1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Select your MechaLine project
3. Navigate to **Authentication** → **Sign-in method**
4. Click on **Google** provider
5. Toggle **Enable**
6. Add your **support email** (required)
7. Click **Save**

### Step 2: Android Configuration
1. In Firebase Console, go to **Project Settings**
2. Under **Your apps**, select your Android app
3. Download the latest `google-services.json`
4. Replace the existing file at: `android/app/google-services.json`
5. Ensure your app's SHA-1 fingerprint is added:
   ```bash
   # Get SHA-1 for debug
   cd android
   ./gradlew signingReport
   ```
6. Add the SHA-1 to Firebase Console → Project Settings → Your Android app

### Step 3: iOS Configuration (if applicable)
1. Download the latest `GoogleService-Info.plist` from Firebase
2. Add it to your iOS project in Xcode
3. Update `Info.plist` with URL schemes (already handled by FlutterFire)

## Testing Google Sign-In

### Test Flow:
1. Launch the app
2. On Login/Register screen, tap "Continue with Google"
3. Select Google account
4. **For new users**: Select account type (Client/Mechanic)
5. Verify successful login and navigation to dashboard

### Expected Behavior:
- **New User**: 
  - Login screen: Shows user type selection dialog
  - Register screen: Uses pre-selected user type from form
  - Creates Firestore profile with Google account info
  - Navigates to appropriate dashboard

- **Returning User**:
  - Automatically loads existing Firestore profile
  - Navigates directly to dashboard based on saved user type
  - No additional prompts needed

## Error Handling

Common errors and solutions:

### "PlatformException: sign_in_failed"
- **Cause**: SHA-1 fingerprint not configured in Firebase
- **Solution**: Add debug/release SHA-1 to Firebase Console

### "Account picker not showing"
- **Cause**: Google Play Services issue
- **Solution**: Update Google Play Services on device

### "User canceled sign-in"
- **Cause**: User closed the Google account picker
- **Solution**: Normal behavior, user can retry

## Security Notes

1. **Google Profile Data**: 
   - Name, email, and profile picture are stored in Firestore
   - No passwords are stored (handled by Google)

2. **User Type Assignment**:
   - Only assigned once during first sign-in
   - Cannot be changed without contacting support

3. **Account Linking**:
   - Google accounts are treated as separate authentication method
   - Same email with different auth methods = different users

## Dependencies Added

```yaml
google_sign_in: ^6.2.1
```

## Code Locations

- Auth Provider: `lib/providers/auth_provider.dart`
  - `signInWithGoogle()`
  - `completeGoogleSignUp()`

- Login Screen: `lib/screens/auth/login_screen.dart`
  - `_signInWithGoogle()`
  - `_showUserTypeDialog()`

- Register Screen: `lib/screens/auth/register_screen.dart`
  - `_signInWithGoogle()`

## Next Steps

1. Configure Firebase Console as described above
2. Test on physical device (Google Sign-In may not work on emulators)
3. Test both new user and returning user flows
4. Verify Firestore profile creation
5. Add release SHA-1 for production builds

## Support

For issues or questions, refer to:
- [Google Sign-In Flutter Plugin](https://pub.dev/packages/google_sign_in)
- [Firebase Authentication Docs](https://firebase.google.com/docs/auth)
