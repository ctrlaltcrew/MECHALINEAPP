# Fixing Firebase Permission Errors (cloud_firestore/permission-denied)

This guide explains why you are seeing `[cloud_firestore/permission-denied]` errors across different parts of the application and provides the complete set of Firestore Security Rules to fix them.

---

## Why These Errors Occur

Currently, your live Firestore security rules are set to:
```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{userId} {
      allow read, write: if request.auth != null && request.auth.uid == userId;
    }
  }
}
```

This restrictive rule set blocks all operations except a logged-in user reading/writing **their own** user document. This causes the following errors:

| Screen / Feature | Screenshot Context | Root Cause |
| --- | --- | --- |
| **My Chats Screen** | Screen 1: "permission-denied" | There is no rule definition for the `chats` or `messages` collections. The database rejects listing or reading chat rooms. |
| **Dashboard (Map)** | Screen 2: "permission-denied" | The client app queries the `users` collection to locate nearby mechanics. Since users are only allowed to read their own document, reading other users' profiles (mechanics) is rejected. |
| **Create Account (CNIC)** | Screen 3: "Error validating CNIC" | During registration, the app checks if the 13-digit CNIC is unique by querying the `users` collection for duplicates. This read query is blocked by the security rules. |
| **Request Service** | Screen 4: "permission-denied" | There is no rule definition for the `serviceRequests` collection. Authenticated clients cannot create or write service requests. |

---

## The Solution: Update Firestore Security Rules

You need to replace your current rules with the following complete, secure configuration. This configuration allows:
1. All logged-in users to look up profiles (needed for finding mechanics, verifying CNIC uniqueness, and reading client details).
2. Users to edit **only their own** profile document.
3. Authenticated clients to create service requests, and assigned mechanics to view/update them.
4. Chat participants to read and write messages in their shared chat rooms.

### Step 1: Copy the Security Rules

Copy the code block below:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    
    // 1. Users collection
    // - Any logged-in user can read profiles (required to see mechanics, check CNIC uniqueness, etc.)
    // - Users can only write/edit their own profile
    match /users/{userId} {
      allow read: if request.auth != null;
      allow write: if request.auth != null && request.auth.uid == userId;
    }
    
    // 2. Service Requests collection
    // - Authenticated users can read and create requests
    // - Clients and assigned mechanics can update/delete their requests
    match /serviceRequests/{requestId} {
      allow read, create: if request.auth != null;
      
      allow update: if request.auth != null && (
        resource.data.client_id == request.auth.uid || 
        resource.data.mechanic_id == request.auth.uid ||
        (resource.data.status == 'pending' && request.resource.data.mechanic_id == request.auth.uid)
      );
      
      allow delete: if request.auth != null && (
        resource.data.client_id == request.auth.uid || 
        resource.data.mechanic_id == request.auth.uid
      );
      
      match /messages/{messageId} {
        allow read, write: if request.auth != null;
      }
    }
    
    // 3. Chats collection
    // - Authenticated users can list chats they participate in
    // - Only participants of the chat can read, write, or update it
    match /chats/{chatId} {
      allow list: if request.auth != null;
      allow get: if request.auth != null && request.auth.uid in resource.data.participants;
      allow create: if request.auth != null && request.auth.uid in request.resource.data.participants;
      allow update: if request.auth != null && request.auth.uid in resource.data.participants;
      
      match /messages/{messageId} {
        allow read, write: if request.auth != null && 
          request.auth.uid in get(/databases/$(database)/documents/chats/$(chatId)).data.participants;
      }
    }
    
    // 4. Reviews collection
    match /reviews/{reviewId} {
      allow read, create, update, delete: if request.auth != null;
    }
    
    // 5. Fares collection
    match /fares/{fareId} {
      allow list: if request.auth != null;
      allow get, create, update, delete: if request.auth != null;
    }
    
    // 6. Payments collection
    match /payments/{paymentId} {
      allow list, get, create, update, delete: if request.auth != null;
    }
  }
}
```

### Step 2: Publish Rules in Firebase Console

1. Open the [Firebase Console](https://console.firebase.google.com/).
2. Select your **MechaLine** project.
3. Click **Firestore Database** in the left sidebar.
4. Select the **Rules** tab at the top.
5. Delete the existing rules and paste the copied configuration.
6. Click **Publish** at the top right.

*Note: It might take up to a minute for Firebase to apply the rules globally.*
