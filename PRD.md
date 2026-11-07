# MechaLine — Comprehensive Product Requirements & Engineering Specification Document (PRD)

> **Document Version:** 1.0.0  
> **Target App Version:** 1.1.0+2  
> **Target Audience:** Developers, Product Managers, QA Engineers, and DevOps Engineers  
> **Status:** Active / Under Active Maintenance  
> **Last Updated:** October 2026  

---

## 1. Executive Summary & Product Vision

### 1.1 Product Overview
**MechaLine** is an on-demand roadside assistance, vehicle maintenance, and emergency towing/cargo marketplace mobile application built natively using the Flutter framework. It bridges vehicle owners ("Clients") facing vehicle breakdowns or requiring scheduled maintenance with nearby automotive technicians, garages, and recovery operators ("Mechanics").

The platform was originally scoped around a hybrid Python/Flask + Socket.IO microservices architecture, but has since undergone a complete architectural pivot to a **Firebase-First Serverless Architecture** (Firebase Auth, Cloud Firestore, Firebase Storage, and Flutter Local Notifications).

### 1.2 Target Market & Regional Context
* **Primary Geography:** Pakistan (Initial anchor coordinate set to Haripur, Khyber Pakhtunkhwa: `33.9946° N, 72.9346° E`).
* **Base Currency:** Pakistani Rupee (`PKR` / `Rs.`).
* **Local Integrations Target:** EasyPaisa, JazzCash, manual bank transfers, cash-on-delivery (COD).
* **Identity Context:** Pakistani National Identity Card (CNIC), local workshop registrations, Pakistani mobile phone number formatting (+92).
* **Typography & Aesthetics:** Clean, modern interface powered by Google Poppins typography, dynamic Light/Dark mode support, high-contrast status colors, and card-based responsive views.

---

## 2. Technology Stack & Infrastructure

| Layer | Technology | Details / Versions |
| :--- | :--- | :--- |
| **Mobile Framework** | Flutter | SDK `^3.0.0` (Dart `>=3.0.0 <4.0.0`) |
| **State Management** | Provider | `provider: ^6.1.1` (ChangeNotifier pattern) |
| **Backend / DB** | Cloud Firestore | `cloud_firestore: ^4.14.0` (Serverless NoSQL) |
| **Authentication** | Firebase Auth | `firebase_auth: ^4.16.0` + `google_sign_in: ^6.2.1` |
| **Cloud Storage** | Firebase Storage | `firebase_storage: ^11.6.0` (Images, Voice clips) |
| **Maps & Geo** | Google Maps Flutter + Geolocation | `google_maps_flutter: ^2.5.3`, `geolocator: ^10.1.0`, `geocoding: ^2.1.1` |
| **Audio/Voice** | Record & Audioplayers | `record: ^5.1.2`, `audioplayers: ^5.2.1`, `path_provider: ^2.1.2` |
| **Notifications** | Local Notifications | `flutter_local_notifications: ^16.3.2` |
| **Persistence** | Shared Preferences | `shared_preferences: ^2.2.2` (theme, auth cache) |
| **Networking/HTTP** | HTTP / Image Picker | `http: ^1.2.0`, `image_picker: ^1.0.7` |
| **Legacy / Unused** | Socket.IO Client | `socket_io_client: ^3.1.3` (Installed but disconnected) |

### Firebase Project Details
* **Firebase Project ID:** `mechaline-25192`
* **Android Application ID:** `com.example.mechalineapp`
* **Google Services App ID:** `1:648317481380:android:fd1515ae66d3b22ac11131`
* **Storage Bucket:** `mechaline-25192.firebasestorage.app`

---

## 3. High-Level Architecture & Evolution

```mermaid
graph TD
    ClientApp[Client Mobile App] --> |Auth, Requests, Fares, Reviews| Firestore[(Cloud Firestore)]
    MechanicApp[Mechanic Mobile App] --> |KYC, Quotes, Jobs, Location| Firestore
    ClientApp --> |Audio clips, Profile pics| Storage[(Firebase Storage)]
    MechanicApp --> |Audio clips, Workshop pics| Storage
    ClientApp --> |Google OAuth| FirebaseAuth[Firebase Auth]
    MechanicApp --> |Google OAuth / Email| FirebaseAuth
    Firestore -.-> |Realtime Snapshot Streams| ClientApp
    Firestore -.-> |Realtime Snapshot Streams| MechanicApp
    ClientApp --> |Location & Reverse Geo| GoogleMapsAPI[Google Maps & Geocoding API]
```

### Architectural Shift (Crucial Context for New Developers)
1. **Legacy Flask & Socket.IO:** Early design documents referenced a Python Flask server (`app.py`) providing WebSockets for location and chat. **This backend was fully deprecated.** Any references to `socket_io_client`, `socket_service.dart`, or external REST endpoints are legacy artifacts.
2. **Current Model:** Pure client-to-Firebase architecture. Firestore snapshot listeners (`snapshots()`) drive live chat, active job status transitions, and fare negotiations.
3. **Dual Role Navigation:** Both roles exist inside a single unified Flutter binary. At login/signup, the user's role (`client` or `mechanic`) is retrieved from `users/{uid}` and determines the root view:
   * **Client:** `ClientDashboardScreen` with `ClientBottomNav`
   * **Mechanic:** `MechanicDashboardScreen` with `MechanicBottomNav`

---

## 4. Comprehensive Feature Matrix

### 4.1 Section A: Fully Implemented & Functioning (Production Ready)

| Module | Feature | Implementation Details & Files |
| :--- | :--- | :--- |
| **Auth** | Email / Password Authentication | Full registration & login with role selection (`client` / `mechanic`). Handles Pigeon errors, auth retries, error banners. `lib/screens/auth/login_screen.dart`, `register_screen.dart`. |
| **Auth** | Google Sign-In | One-tap OAuth flow creating/updating user profile in Firestore. |
| **Auth** | Splash & Dynamic Routing | `splash_screen.dart` with animated progress indicator. Auto-routes based on auth token state and role cached/queried. |
| **Client** | Interactive Map Discovery | Google Map viewport rendering user position and nearby mechanics within 30km. Monolithic engine in `client_dashboard_screen.dart`. |
| **Client** | Service Request Creation | Create emergency or general requests (`Puncture`, `Battery Jump`, `Engine Failure`, `Towing`, etc.) with cargo/flatbed toggle. `client_request_service_screen.dart`. |
| **Client** | Direct Workshop Requests | Ability to browse workshop cards (`workshop_details_screen.dart`) and send direct service requests to a target mechanic (`targetMechanicId`). |
| **Mechanic** | Emergency Job Broadcast Feed | Mechanics within 50km radius receive and display live incoming requests in real-time. `mechanic_dashboard_screen.dart`. |
| **Lifecycle** | State Machine Workflow | Full bidirectional job status updates: `pending` → `accepted` → `in_progress` → `completed` / `cancelled`. Handled via `service_request_service.dart`. |
| **Negotiation**| Fare Negotiation System | Mechanics can propose quotes; clients can accept or counter-offer. Interactive status cards in `fare_agreement_screen.dart`. Writes to `fares` collection. |
| **Chat** | Real-Time Multimedia Chat | Chat threads in `chats/{chatId}/messages`. Features: text messaging, camera/gallery image upload to Firebase Storage, voice note recording (`record`) and audio playback (`audioplayers`). |
| **Chat** | Automated System Messages | Triggered status alerts (e.g. "Mechanic has arrived", "Fare agreed: Rs. 1500") injected as special message items. |
| **Chat** | Automated Chat Cleanup | Auto-delete routine for chats older than 24 hours while explicitly skipping conversations tied to active requests. `AUTO_CHAT_CLEANUP.md`. |
| **Review** | Ratings & Reviews | 5-star scoring and text reviews upon job completion. Updates mechanic aggregate score in `users/{mechanicId}`. `client_review_screen.dart`. |
| **KYC** | Mechanic Onboarding Wizard | Multi-step identity and shop verification form collecting CNIC, workshop location, services offered, and years of experience. `kyc_onboarding_screen.dart`. |
| **Cargo** | Towing & Cargo Haulage | Dedicated option for flatbed/cargo towing requests with distance-based rate calculation. Toggle on mechanic profile to offer/opt-out. |
| **Finance** | Payment & Earnings Tracker | Tracks lifetime `total_spent` for clients and `total_earnings` for mechanics. Filterable transaction history views. `payment_service.dart`. |
| **Design** | Theme Switching | Complete Dark Mode and Light Mode support with theme preferences persisted to `SharedPreferences`. `lib/providers/theme_provider.dart`. |
| **Device** | Local Notifications | Alerts for job acceptance, new messages, and status changes using `flutter_local_notifications`. |

---

### 4.2 Section B: Implemented But Inactive / Disconnected / Stubs

These components exist in code but are currently bypassed, commented out, stubbed, or not hooked into the active runtime:

| Component / Artifact | File Location | Nature of Inactivity & Required Action to Enable |
| :--- | :--- | :--- |
| **`AppTheme` Static Theme Engine** | `lib/theme/app_theme.dart` | A complete, sophisticated theme system with modern tokens, custom color schemes, and component styles is implemented. However, `main.dart` builds its own inline `ThemeData` blocks instead of consuming `AppTheme.lightTheme` and `AppTheme.darkTheme`. **Action:** Refactor `main.dart` to consume `AppTheme`. |
| **`ChatProvider` State Holder** | `lib/providers/chat_provider.dart` | A 974-byte placeholder class. The screens (`client_chat_screen.dart` and `mechanic_chat_screen.dart`) bypass `ChatProvider` entirely and query `ChatService` or Firestore streams directly. **Action:** Either expand `ChatProvider` to centralize chat state or delete it to reduce dead code. |
| **`AuthService` Duplication** | `lib/services/auth_service.dart` | Auth methods exist in both `AuthService` and `AuthProvider`. `AuthProvider` contains its own inline Firebase Auth calls rather than wrapping `AuthService`. **Action:** Consolidate auth logic inside `AuthService` and let `AuthProvider` strictly manage reactive UI state. |
| **Payment Gateway Stubs** | `lib/services/payment_service.dart` | Methods `processEasyPaisaPayment()`, `processJazzCashPayment()`, and `processBankTransfer()` return simulated success `Future.delayed` responses with dummy transaction IDs. **Action:** Integrate real third-party merchant APIs or redirect URLs. |
| **`fetchNearbyMechanics()` Stub** | `lib/services/location_service.dart` | A commented/TODO method exists in `location_service.dart` because the app queries Firestore directly in `client_dashboard_screen.dart`. **Action:** Move the geospatial Firestore querying out of the UI widget into `LocationService`. |
| **Legacy Java File** | `lib/screens/client/RegisterScreen.java` | An unused 15.8KB Android native Java file residing in a Flutter Dart screen folder. **Action:** Safely delete. |
| **Mechanic Screen Backup File** | `lib/screens/mechanic/mechanic_active_job_screen.dart.backup` | Backup file left in source tree. **Action:** Safely delete. |
| **Unused `socket_io_client` Dependency** | `pubspec.yaml` | Included in packages but no server exists. **Action:** Remove from `pubspec.yaml`. |
| **Mechanic Admin Approval Workflow** | `lib/models/user.dart` (`approvalStatus`) | Fields `approvalStatus: 'pending' | 'approved' | 'rejected'` exist on user records, but all mechanics currently get unrestricted access immediately because there is no admin verification gate. **Action:** Add admin panel or Firestore rule enforcing `approvalStatus == 'approved'`. |

---

### 4.3 Section C: Remaining / Not Yet Implemented (Feature Backlog)

Prioritized backlog of features required for complete enterprise-readiness:

#### Priority 0 (Critical Path & Launch Blockers)
1. **Push Notifications via FCM (`firebase_messaging`):**
   * *Problem:* Notifications currently only fire when the application is active or via local notifications. When the phone is locked or app is killed, mechanics miss emergency calls.
   * *Requirement:* Add Firebase Cloud Messaging + Cloud Functions trigger on new documents in `serviceRequests` and `chats/{chatId}/messages`.
2. **Real Payment Gateway Integration:**
   * Integrate Pakistani payment SDKs or web-view checkouts for **EasyPaisa REST API** and **JazzCash Payment Gateway API**.
3. **Live Turn-by-Turn Mechanic En-Route Tracking:**
   * When a job moves to `accepted` / `in_progress`, stream the mechanic's GPS coordinates (`geolocator.getPositionStream`) to a live sub-field in `serviceRequests/{id}/mechanicLocation`, displaying a moving marker and dynamic ETA on the client's map.
4. **Admin Dashboard / Web Portal:**
   * A lightweight portal (Flutter Web or React/Next.js) to inspect mechanic KYC documents (CNICs, workshop pictures), review dispute flags, and toggle `approvalStatus`.

#### Priority 1 (Core Polish & User Retention)
5. **Scheduled Bookings & Calendar Picker:**
   * Model already supports `scheduledTime`, but UI only supports immediate on-demand dispatch. Add date/time picker UI for maintenance scheduling.
6. **Mechanic Portfolio / Gallery Uploads:**
   * The workshop details view has a "Gallery" tab (`workshop_details_screen.dart`), but mechanics currently have no UI in `mechanic_profile_screen.dart` to upload garage or project photos.
7. **Mechanic Search, Filter & Sorting:**
   * Filter mechanics on the map by rating (>4.0), service specialty (Tyre, Battery, AC, Transmission), or cargo towing capability.
8. **In-App Notification Center Screen:**
   * A persistent bell-icon inbox displaying past alerts, price quotes, and system announcements.

#### Priority 2 (Advanced Polish & Scalability)
9. **Dispute Resolution & Cancellation Penalties:**
   * Formal flow for cancelling requests after acceptance with reason codes.
10. **PDF Invoice & Receipt Generator:**
    * Generating downloadable PDF receipts with breakdown of base price, distance cost, cargo fee, and tax.
11. **Crashlytics & App Performance Monitoring:**
    * Add `firebase_crashlytics` and `firebase_performance` for remote log capture and real-world diagnostics.

---

## 5. Data Models & Entity Schemas

### 5.1 User Model (`lib/models/user.dart`)
Represents both clients and mechanics within the single `users` collection.

```dart
class UserModel {
  final String id;                  // Firebase Auth UID
  final String name;                // Full Name
  final String email;               // Email Address
  final String phone;               // Local contact number
  final String userType;            // 'client' | 'mechanic'
  final String? profileImage;       // Cloud Storage HTTPS URL
  final double rating;              // Aggregate score (default 5.0)
  final int totalReviews;           // Count of reviews
  final String? specialization;     // Mechanic trade (e.g. Electrician, Mechanic)
  final String? vehicleType;        // Client vehicle type (Car, Bike, Truck)
  final String? vehicleModel;       // e.g. Honda Civic
  final String? vehicleYear;        // e.g. 2021
  final bool isOnline;              // Availability status
  final String? shopName;           // Workshop Name
  final String? bio;                // Description / Summary
  final List<String>? skills;       // Tags: ['Brakes', 'Oil Change', 'Wiring']
  final int? experience;            // Years in business
  final String? address;            // Street / Workshop Address
  final GeoPoint? location;         // Current or Workshop coordinates
  final bool offersCargo;           // If mechanic possesses tow truck/recovery bed
  final double totalSpent;          // Lifetime financial tracker (Client)
  final double totalEarnings;       // Lifetime financial tracker (Mechanic)
  final String approvalStatus;      // 'pending' | 'approved' | 'rejected'
}
```

### 5.2 Service Request Model (`lib/models/service_request.dart`)
Defines the core operational lifecycle of a service job in the `serviceRequests` collection.

```dart
class ServiceRequest {
  final String id;                  // Firestore document ID
  final String clientId;            // Foreign key -> users.id
  final String? mechanicId;          // Foreign key -> users.id (null when broadcast)
  final String title;               // Short title
  final String description;         // Diagnostic notes from client
  final String status;              // 'pending'|'accepted'|'in_progress'|'completed'|'cancelled'
  final String serviceType;         // 'Emergency Repair', 'Towing', 'Tire Change', etc.
  final double? price;              // Agreed / Base price in PKR
  final bool needsCargo;            // Requires transport/towing
  final double? cargoDistance;      // Distance in KM
  final String? targetMechanicId;   // Specific workshop direct request
  final String? targetMechanicName; // Workshop name
  final double latitude;            // Client latitude
  final double longitude;           // Client longitude
  final String address;             // Readable pickup location
  final List<String> images;        // Storage URLs of damage/parts
  final double? estimatedCost;      // Initial estimate
  final double? finalCost;          // Final settled amount
  final DateTime? scheduledTime;    // Optional appointment timestamp
  final DateTime createdAt;         // Creation timestamp
  final DateTime? startTime;        // Job start timestamp
  final DateTime? endTime;          // Completion timestamp
  final bool reviewed;              // Flag indicating if client submitted a review
}
```

### 5.3 Fare Model (`lib/models/fare.dart`)
Tracks price negotiation documents in the `fares` collection.

```dart
class Fare {
  final String id;
  final String serviceRequestId;    // Links to serviceRequests document
  final String mechanicId;
  final String clientId;
  final double amount;              // Amount in PKR
  final String description;         // Breakdown notes (e.g. "Parts + Labour")
  final String currency;            // "PKR"
  final bool mechanicConfirmed;     // Mechanic agreement flag
  final bool clientConfirmed;       // Client agreement flag
  final DateTime createdAt;
  final DateTime updatedAt;
}
```

### 5.4 Chat Message Model (`lib/models/chat_message.dart`)
Message items stored in subcollection `chats/{chatId}/messages/{messageId}`.

```dart
class ChatMessage {
  final String id;
  final String senderId;            // User UID
  final String senderName;          // Display name
  final String text;                // Text body (or audio label)
  final DateTime timestamp;
  final String messageType;         // 'text' | 'image' | 'voice' | 'system'
  final String? mediaUrl;           // HTTPS URL for image
  final String? voiceUrl;           // HTTPS URL for audio file
  final int? voiceDuration;         // Duration in seconds
  final bool isRead;                // Delivery/read receipt
}
```

---

## 6. Firestore Database Architecture & Security Rules

### 6.1 Database Collections Structure

```text
/databases/(default)/documents
│
├── /users/{userId}
│     └── (User profiles, settings, location, earnings)
│
├── /serviceRequests/{requestId}
│     └── (State machine records, GPS coords, assigned mechanic)
│
├── /chats/{chatId}
│     │   - participants: [userId1, userId2]
│     │   - serviceRequestId: string
│     │   - lastMessage: string
│     │   - lastMessageTime: timestamp
│     │
│     └── /messages/{messageId}
│           └── (ChatMessage records: text, images, voice clips)
│
├── /fares/{fareId}
│     └── (Active negotiations tied to serviceRequestId)
│
├── /reviews/{reviewId}
│     └── (Ratings and feedback left for mechanics)
│
└── /payments/{paymentId}
      └── (Transaction audits, paymentMethod, amount, timestamp)
```

### 6.2 Firebase Storage Layout
* `/profile_images/{userId}.jpg` — Avatar portraits.
* `/chat_images/{chatId}/{timestamp}.jpg` — Compressed camera/gallery photos.
* `/chat_voices/{chatId}/{timestamp}.m4a` — Voice recordings.
* `/service_images/{requestId}/{timestamp}.jpg` — Vehicle breakdown images.

### 6.3 Security Rules Assessment
* **Users Collection:** Readable by authenticated users; update permissions restricted to `request.auth.uid == userId`.
* **Service Requests:** Read/Write allowed for parties involved (`request.auth.uid in [resource.data.clientId, resource.data.mechanicId]`) and open creation for authenticated clients.
* **Chats & Messages:** Restricted strictly to participants (`request.auth.uid in get(/databases/$(database)/documents/chats/$(chatId)).data.participants`).
* **Payments & Fares:** Writes restricted to involved client and mechanic.

---

## 7. Codebase Directory Tour

```text
mech/
├── android/                        # Android Native Project (Gradle, Manifest, Icons)
├── ios/                            # iOS Native Project (Xcode, Podfile)
├── assets/
│   ├── icons/                      # App branding & SVG/PNG icons
│   └── images/                     # Graphic illustrations, placeholders
├── lib/
│   ├── main.dart                   # Application bootstrap, Providers registration, Themes
│   ├── firebase_options.dart       # Auto-generated Firebase CLI configuration
│   │
│   ├── models/                     # Strongly-typed Dart entities
│   │   ├── user.dart               # Unified Client/Mechanic user model
│   │   ├── service_request.dart    # Core job lifecycle model
│   │   ├── chat_message.dart       # Chat model (text, image, audio, system)
│   │   ├── fare.dart               # Fare negotiation model
│   │   └── review.dart             # Rating and feedback model
│   │
│   ├── providers/                  # State management (ChangeNotifiers)
│   │   ├── auth_provider.dart      # Reactive authentication & current user profile
│   │   ├── theme_provider.dart     # Light/Dark mode state & disk persistence
│   │   └── chat_provider.dart      # (Minimal stub - needs expansion or cleanup)
│   │
│   ├── services/                   # Business logic & Firebase APIs
│   │   ├── auth_service.dart       # Firebase Auth raw operations
│   │   ├── service_request_service.dart # Job creation, updates, status streams
│   │   ├── chat_service.dart       # Real-time messages, audio upload, cleanup
│   │   ├── location_service.dart   # GPS coordinates, distance calc, geocoding
│   │   ├── payment_service.dart    # Financial tracking & payment stubs
│   │   └── notification_service.dart# Local push notifications
│   │
│   ├── theme/
│   │   └── app_theme.dart          # Production design system tokens (needs reconnection)
│   │
│   ├── widgets/                    # Reusable UI widgets
│   │   ├── app_button.dart         # Standard brand buttons
│   │   ├── app_logo.dart           # Vector/Image logo widget
│   │   ├── auth_header.dart        # Reusable auth screen header banner
│   │   ├── custom_text_field.dart  # Form field with consistent borders & icons
│   │   ├── client_bottom_nav.dart  # Persistent client navigation bar
│   │   ├── mechanic_bottom_nav.dart# Persistent mechanic navigation bar
│   │   ├── role_toggle.dart        # Client vs Mechanic selector
│   │   └── social_auth_buttons.dart# Google Sign-In button
│   │
│   └── screens/
│       ├── auth/                   # Authentication & Welcome
│       │   ├── login_screen.dart
│       │   ├── register_screen.dart
│       │   └── onboarding_screen.dart
│       │
│       ├── client/                 # Client (Vehicle Owner) Portal
│       │   ├── client_dashboard_screen.dart       # Map & discovery engine (141KB)
│       │   ├── client_request_service_screen.dart # Request creation with cargo
│       │   ├── client_active_request_screen.dart  # Live tracker for current job
│       │   ├── client_chats_list_screen.dart      # Active chat threads
│       │   ├── client_chat_screen.dart            # Live chat window (audio/photo)
│       │   ├── workshop_details_screen.dart       # Mechanic workshop showcase & direct booking
│       │   ├── client_profile_screen.dart         # Profile & vehicle details
│       │   ├── client_bookings_screen.dart        # History of appointments
│       │   ├── client_service_history_screen.dart # Completed service logs
│       │   ├── client_payment_history_screen.dart # Financial transactions
│       │   └── client_review_screen.dart          # Star rating & review dialog
│       │
│       ├── mechanic/               # Mechanic (Technician / Tow Operator) Portal
│       │   ├── mechanic_dashboard_screen.dart     # Nearby jobs radar & incoming alerts
│       │   ├── mechanic_active_job_screen.dart    # Step-by-step job completion flow
│       │   ├── kyc_onboarding_screen.dart         # CNIC & workshop onboarding form
│       │   ├── mechanic_chats_list_screen.dart    # Mechanic conversation threads
│       │   ├── mechanic_chat_screen.dart          # Mechanic chat window
│       │   ├── mechanic_profile_screen.dart       # Profile, cargo toggle, skills
│       │   ├── mechanic_earnings_screen.dart      # Revenue tracker
│       │   └── mechanic_service_history_screen.dart# Finished work history
│       │
│       └── common/                 # Shared Cross-Role Screens
│           ├── splash_screen.dart                 # Initial loading & route gate
│           └── fare_agreement_screen.dart         # Interactive price negotiation
│
└── pubspec.yaml                    # Flutter project dependencies & asset definitions
```

---

## 8. Technical Debt & Developer Gotchas

### 8.1 Monolithic Files
* **`client_dashboard_screen.dart` is ~141 KB:** It contains the Google Map controller, live location stream listener, bottom sheet modals, mechanic card carousels, category selectors, and search logic in a single file.  
  * *Refactor Recommendation:* Split into `MapViewportWidget`, `MechanicCarouselSheet`, and `ServiceCategoryGrid`.

### 8.2 Clean Up Redundant Files
* Delete `lib/screens/client/RegisterScreen.java` (Legacy non-Dart file).
* Delete `lib/screens/mechanic/mechanic_active_job_screen.dart.backup`.
* Remove `socket_io_client: ^3.1.3` from `pubspec.yaml`.

### 8.3 Theme System Disconnection
* `lib/theme/app_theme.dart` contains complete ColorScheme tokens, card styling, and typography. However, `main.dart` redundantly re-declares `ThemeData(brightness: Brightness.light, ...)` inline.  
  * *Fix:* In `main.dart`, pass `theme: AppTheme.lightTheme` and `darkTheme: AppTheme.darkTheme`.

### 8.4 Location Querying & Geo-Hashing
* Currently, nearby mechanics are queried by fetching mechanics from Firestore and computing distance on the client using the Haversine formula in `LocationService`.  
  * *Long-term Scaling Fix:* As the mechanic userbase grows beyond hundreds of users, implement **GeoFlutterFire** or geohash-based bounded box queries in Firestore to avoid full table scans.

---

## 9. Developer Setup & Onboarding Guide

### 9.1 Prerequisites
1. **Flutter SDK:** Version `3.19.x` or later (`dart --version` >= 3.0.0).
2. **Android Studio / Xcode:** Configured with Android SDK 34 and iOS deployment tools.
3. **Google Maps API Key:**
   * Android: Validated in `android/app/src/main/AndroidManifest.xml` under `com.google.android.geo.API_KEY`.
   * iOS: Registered in `ios/Runner/AppDelegate.swift`.
4. **Firebase CLI:** Installed via `npm install -g firebase-tools`.

### 9.2 Step-by-Step Local Setup

1. **Clone & Install Dependencies:**
   ```bash
   cd /Users/macbookpro/Desktop/mech
   flutter clean
   flutter pub get
   ```

2. **Verify Firebase Setup:**
   Confirm `android/app/google-services.json` exists and matches project ID `mechaline-25192`.
   Verify `lib/firebase_options.dart` is present.

3. **Run Code Generation / Lints:**
   ```bash
   flutter analyze
   ```

4. **Launch Application:**
   * Launch on Android Emulator or Physical Device:
     ```bash
     flutter run
     ```

### 9.3 Testing the Core User Flow (Sanity Test)
1. **Create Client Account:** Launch app, register as `Client`, grant location permission. Verify you land on `ClientDashboardScreen` showing the Haripur map.
2. **Create Mechanic Account (on 2nd device or logged out):** Register as `Mechanic`, complete the KYC wizard (`kyc_onboarding_screen.dart`), and ensure `offersCargo` is toggled ON.
3. **Request a Service:** From the Client app, tap "Request Service", select "Battery Jump", check "Need Cargo/Towing", and submit.
4. **Accept Job:** Check Mechanic dashboard. The job appears in the radar feed within 50km. Tap "Accept".
5. **Negotiate & Chat:** Open the chat. Send text, take a photo, record a voice note. Open the Fare Negotiation card and agree on a price in PKR.
6. **Complete & Review:** Progress job to `in_progress` then `completed`. The client screen presents the review dialog. Submit 5 stars. Verify mechanic's aggregate rating updates in Firestore.

---

## 10. Future Milestones & Engineering Roadmap

```mermaid
gantt
    title MechaLine Engineering Roadmap
    dateFormat  YYYY-MM-DD
    section Phase 1 - Stability
    Theme & Architecture Refactoring :p1_1, 2026-11-01, 14d
    Dead Code & Dependency Cleanup   :p1_2, 2026-11-05, 5d
    FCM Push Notifications Setup     :p1_3, 2026-11-15, 14d
    section Phase 2 - Production Readiness
    Live Mechanic GPS Tracker (En-Route):p2_1, 2026-12-01, 21d
    EasyPaisa & JazzCash Gateway APIs   :p2_2, 2026-12-15, 21d
    Admin KYC Verification Dashboard    :p2_3, 2027-01-01, 28d
    section Phase 3 - Scale
    Geohash-based Spatial Indexing      :p3_1, 2027-02-01, 21d
    Scheduled Bookings Engine           :p3_2, 2027-02-15, 21d
    Automated Invoicing & Tax Receipts  :p3_3, 2027-03-01, 14d
```

---

## 11. Document Approvals & Sign-Off

| Role | Name | Status |
| :--- | :--- | :--- |
| **Lead Mobile Architect** | Engineering Team | Approved |
| **Product Manager** | MechaLine PM | Approved |
| **QA Lead** | Quality Assurance | Pending Test Plan Execution |

---
*End of PRD. For architectural questions or updates to this document, submit a pull request against the root `PRD.md`.*
