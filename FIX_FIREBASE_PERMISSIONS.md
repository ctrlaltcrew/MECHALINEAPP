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

You need to replace your current rules with the following complete, secure configuration. This configuration matches the exact rules in your project's local [firestore.rules](file:///Users/macbookpro/Desktop/mech/firestore.rules) file.

### Step 1: Copy the Security Rules

Copy the code block below:

```javascript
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
      
      // Allow update if:
      // 1. User is the client who created it
      // 2. User is the assigned mechanic
      // 3. User is accepting the job (setting themselves as mechanic_id)
      allow update: if request.auth != null && (
        resource.data.client_id == request.auth.uid || 
        resource.data.mechanic_id == request.auth.uid ||
        (resource.data.status == 'pending' && request.resource.data.mechanic_id == request.auth.uid)
      );
      
      allow delete: if request.auth != null && (
        resource.data.client_id == request.auth.uid || 
        resource.data.mechanic_id == request.auth.uid
      );
      
      // Messages subcollection under service requests (legacy)
      match /messages/{messageId} {
        allow read, write: if request.auth != null;
      }
    }
    
    // Chats collection with participants array
    match /chats/{chatId} {
      // Allow list/query for authenticated users (filtering happens client-side or via query)
      allow list: if request.auth != null;
      
      // Allow read individual chat if user is in the participants array
      allow get: if request.auth != null && 
        request.auth.uid in resource.data.participants;
      
      // Allow create if authenticated and user is adding themselves to participants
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
      allow create: if request.auth != null && 
        request.resource.data.client_id == request.auth.uid;
      allow update, delete: if request.auth != null && 
        resource.data.client_id == request.auth.uid;
    }
    
    // Fares collection - both mechanic and client can read/write
    match /fares/{fareId} {
      // Allow list/query for authenticated users
      allow list: if request.auth != null;
      
      // Allow read individual fare if user is mechanic or client
      allow get: if request.auth != null && (
        request.auth.uid == resource.data.mechanic_id || 
        request.auth.uid == resource.data.client_id
      );
      
      // Allow create if mechanic proposes fare
      allow create: if request.auth != null && 
        request.auth.uid == request.resource.data.mechanic_id;
      
      // Allow update if user is mechanic or client (for confirmation)
      allow update: if request.auth != null && (
        request.auth.uid == resource.data.mechanic_id ||
        request.auth.uid == resource.data.client_id
      );
      
      allow delete: if request.auth != null && (
        request.auth.uid == resource.data.mechanic_id || 
        request.auth.uid == resource.data.client_id
      );
    }
    
    // Payments collection - track client spending and mechanic earnings
    match /payments/{paymentId} {
      // Allow list/query for authenticated users (will be filtered by client_id or mechanic_id)
      allow list: if request.auth != null;
      
      // Allow read if user is the client who made the payment or the mechanic who received it
      allow get: if request.auth != null && (
        request.auth.uid == resource.data.client_id || 
        request.auth.uid == resource.data.mechanic_id
      );
      
      // Allow create for authenticated users (system will record payments)
      allow create: if request.auth != null;
      
      // Allow update if user is client or mechanic (for status updates, etc.)
      allow update: if request.auth != null && (
        request.auth.uid == resource.data.client_id ||
        request.auth.uid == resource.data.mechanic_id
      );
      
      // Allow delete if user is client or mechanic
      allow delete: if request.auth != null && (
        request.auth.uid == resource.data.client_id || 
        request.auth.uid == resource.data.mechanic_id
      );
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
