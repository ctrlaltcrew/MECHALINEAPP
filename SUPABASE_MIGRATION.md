# MechaLine: Firebase → Supabase Migration Plan

**Goal:** move auth, database and file storage from Firebase to Supabase in phases, with the app working the whole time and a way back at every step.

**Golden rule:** the app keeps running on Firebase until the final cutover. All rewriting happens on the `supabase-migration` branch, against **one Supabase project** filled with a *copy* of the Firebase data. The import is re-run once more at cutover.

**Current state (2026-11-21):** the app has no real users yet (19 Auth accounts, 15 profiles, 4 requests, 1 chat, 1 fare; no `reviews` or `payments` docs). So there is no force-update step, and old installs don't need to be blocked.

---

## 1. What we have today

| Firebase product | Used for | Size |
|---|---|---|
| Firebase Auth | Email/password, Google sign-in, password reset | 6 files |
| Cloud Firestore | All app data, 25 live listeners (`.snapshots()`), 2 transactions, 2 batches | ~160 calls in 20 files |
| Firebase Storage | Chat images, chat voice notes, service request photos | 2 files |
| `flutter_local_notifications` | "Notifications" (local only, see bugs) | 1 file |

**Not affected:** Google Maps, `location`, `geocoding`, `record`/`audioplayers`, `url_launcher`.

### Collections → future tables

| Firestore collection | Fields (as written by the app) | Supabase table |
|---|---|---|
| `users` | name, email, phone, user_type, profile_image, shop_name, address, location{lat,lng}, skills[], experience, bio, offers_cargo, is_available, is_online, last_seen, approval_status, cnic, vehicle_*, total_spent, total_earnings, rating, total_reviews | `profiles` |
| `serviceRequests` | client_id, mechanic_id, target_mechanic_id/name, title, description, status, latitude, longitude, address, images[], needs_cargo, cargo_distance, estimated_cost, final_cost, scheduled_time, accepted_at, completed_at, reviewed | `service_requests` |
| `fares` | service_request_id, mechanic_id, client_id, amount, description, currency, mechanic_confirmed, client_confirmed, confirmed_at | `fares` |
| `chats` | participants[], service_request_id, last_message, updated_at | `chats` + `chat_participants` |
| `chats/{id}/messages` | sender_id, message, type (text/image/voice), image_url, voice_url, voice_duration, read, timestamp | `messages` |
| `messages` (top-level, legacy, used by `chat_provider.dart`) | service_request_id, … | **Drop** if unused (check first) |
| `serviceRequests/{id}/messages` (legacy) | — | **Drop** if empty |
| `reviews` | client_id, client_name, mechanic_id, mechanic_name, service_request_id, rating, comment | `reviews` |
| `payments` | client_id, mechanic_id, service_request_id, amount, payment_method, metadata | `payments` |

### Storage → one authenticated bucket

All files go into **one private bucket, `mechaline`**. Only signed-in users can read or write it, and nothing in it is public. The app shows files through short-lived signed URLs.

| Firebase path | Path inside `mechaline` bucket |
|---|---|
| `chat_images/{chatId}/…` | `chat_images/{chatId}/…` |
| `chat_voices/{chatId}/…` | `chat_voices/{chatId}/…` |
| `service_requests/{requestId}/…` | `service_requests/{requestId}/…` |
| `profile_images/{userId}/…` | `profile_images/{userId}/…` |

---

## 2. Decisions and bugs to fix during the migration

### Decisions (agreed)

| Topic | Decision |
|---|---|
| Mechanic approval | **Only a signed-in admin approves mechanics.** No auto-approval anywhere. Every new mechanic starts as `pending`. |
| File storage | **One authenticated (private) storage bucket**, `mechaline`, with access per folder (see §1 and Phase 2). |
| Notifications | **Fixed as part of the migration:** real push sent from the server to the right person's phone (Phase 6). |
| Job assignment | **Normal request** (from the Request Service screen): offered to nearby approved, available mechanics, **nearest shop first**. The **first mechanic to accept gets it** (first come, first served), and everyone else sees it disappear. **Direct request** (mechanic picked on the Explore tab): goes only to that mechanic. A job can never end up with two mechanics. |

### Bugs found in the current app

1. **Mechanics can approve themselves.** `firestore.rules` lets users write any field on their own doc, and `login_screen.dart:485` sets `approval_status: 'approved'` on Google sign-up. Fix: delete that line (Phase 1). On Supabase, only an admin can change `approval_status`, which is enforced in the database (Phase 2).
2. **Photo, chat image and voice note uploads have never worked.** The Firebase project is on the free Spark plan and never had a Storage bucket, so every `putFile` fails. (The rules path was also wrong: `service_images/…` vs `service_requests/…`.) Fixed in Phase 4 by Supabase Storage, which the free plan includes.
3. **Notifications go to the wrong phone.** `notifyJobAccepted(clientId: …)` etc. call `showNotification()` on the *sender's* device. There is no real push. Needs a server-side push (see Phase 6).
4. **First-come-first-served isn't enforced today.** Accepting is a plain update, so two mechanics tapping Accept at the same moment could both "win", and the second silently overwrites the first. FCFS needs the database to decide who was first: `accept_request` assigns the job **only if it's still unassigned**, in a single statement, so exactly one mechanic succeeds.
5. **Finding nearby mechanics downloads every user** (plus every mechanic's reviews) and filters on the phone. On Supabase, use a PostGIS query that returns only mechanics within 30 km.
6. **Inconsistent field names** (`user_type`/`userType`/`role`, `approval_status`/`approvalStatus`, `createdAt`/`created_at`, `location.lat`/`location.latitude`, `isAvailable`/`is_available`). Normalise them once during data import, then delete the fallbacks in code.

---

## 3. Phases

Each phase ends with a **gate**: the checklist in §5 passes on two real phones (one client, one mechanic) before the next phase starts.

### Phase 0: Prep (no user impact)
- ✅ Branch `supabase-migration` created.
- ✅ Export script `scripts/export_firebase.js` written and run (2026-11-20). Firebase did not return password hashes.
- Create **one** Supabase project in Mumbai (`ap-south-1`).
- Install the Supabase CLI and keep the schema in `supabase/migrations/*.sql` (version-controlled).
- ~~Force-update check~~: dropped, because there are no real users to block.

**Gate:** Supabase project exists, CLI installed.

### Phase 1: Clean up the code while still on Firebase (no backend change)
Screens currently call Firestore directly, so swapping the backend would mean editing every screen twice. First, move **every** Firestore/Storage/Auth call out of screens into the existing services:

| Service (exists) | Takes over calls from |
|---|---|
| `auth_service.dart` + `auth_provider.dart` | login, register, Google, reset, profile read/write, `getUserType` |
| `service_request_service.dart` | dashboards, active request/job screens, history screens, `client_profile_screen` request streams |
| `chat_service.dart` | chat screens, chat lists (incl. last-message listeners) |
| `payment_service.dart` | earnings, payment history |
| **new** `fare_service.dart` | `fare_agreement_screen.dart`, fare parts of active request/job screens |
| **new** `review_service.dart` | `client_review_screen.dart`, review reads in `getNearbyMechanics` |

Rules for this phase:
- Services return **models** (`User`, `ServiceRequest`, `Fare`, `ChatMessage`, `Review`) or `Stream<model>`, never `DocumentSnapshot`/`QuerySnapshot`.
- Models stop using Firestore types: `Timestamp` → `DateTime`, `FieldValue.serverTimestamp()` stays inside services only.
- After this phase, `grep -r "cloud_firestore\|firebase_storage" lib/screens lib/models` must return nothing.
- Fix bugs #2 and #6 here (they're Firebase-side too).

It's a pure refactor, so the app should behave exactly the same.

**Status (2026-11-22): code done, phone testing pending.**
- Grep gate is empty. New: `fare_service.dart`, `review_service.dart`, `firestore_utils.dart` (Timestamp → DateTime, GeoPoint → {lat,lng}).
- Deviation: where a screen already read raw maps (dashboards, chat lists, history), the service returns **plain maps with an `id` key** instead of a model. They contain no Firestore types, so Phase 4 only changes the services. Converting those screens to models can happen later.
- `AuthProvider` exposes `uid`, `email`, `displayName`, `photoUrl`, `phone`, `getUserById`, `watchUser`, `setOnline`. Screens no longer touch the Firebase user.
- Bugs fixed: #1 (Google sign-up self-approval removed; mechanics saved as `pending`), #2 (`storage.rules` path corrected, but there is no Firebase bucket to deploy it to, see bug #2), #6 on the write side (`created_at`/`updated_at` everywhere, fares no longer use `timestamp`; the `User` model reads old name variants).
- Also fixed along the way: the confirmed fare was never used as the final cost (query sorted on a field fares didn't have); the client spending breakdown read `total_cost` instead of `final_cost`; chat avatars and read receipts read the wrong field names.
- Deleted dead code: `chat_provider.dart`, `AuthProvider.register`, `mechanic_active_job_screen.dart.backup`.
- Still a known gap until Phase 2: missing `approval_status` is treated as approved by job/Explore filters (unchanged behaviour).

**Gate:** checklist (§5) passes on Firebase, **except photos, chat images and voice notes** (no Firebase bucket; tested after Phase 4). The grep above is empty.

### Phase 2: Supabase schema, security and data copy 
Write `supabase/migrations/001_init.sql`. Outline:

```sql
create extension if not exists postgis;

create table profiles (
  id uuid primary key references auth.users on delete cascade,
  firebase_uid text unique,             -- for import mapping; drop after cutover
  name text, email text, phone text, cnic text,
  user_type text not null check (user_type in ('client','mechanic','admin')),
  profile_image text,
  shop_name text, address text, bio text,
  shop_location geography(point),       -- mechanic's shop (lat/lng)
  skills text[], experience int, offers_cargo bool default false,
  is_available bool default true,
  last_seen timestamptz,                 -- online = last_seen within 10 min
  approval_status text not null default 'pending' check (approval_status in ('pending','approved','rejected')),
  approved_by uuid references profiles, approved_at timestamptz,
  vehicle_type text, vehicle_model text, vehicle_year text,
  total_spent numeric default 0, total_earnings numeric default 0,
  created_at timestamptz default now(), updated_at timestamptz default now()
);

create table service_requests (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references profiles,
  mechanic_id uuid references profiles,
  target_mechanic_id uuid references profiles,
  title text, description text, address text,
  location geography(point) not null,
  status text not null default 'pending',
  images text[] default '{}',
  needs_cargo bool default false, cargo_distance numeric,
  estimated_cost numeric, final_cost numeric,
  scheduled_time timestamptz, accepted_at timestamptz, completed_at timestamptz,
  reviewed bool default false,
  created_at timestamptz default now(), updated_at timestamptz default now()
);
-- + fares, chats, chat_participants, messages, reviews, payments
-- + indexes: service_requests(status), (client_id), (mechanic_id), GIST(location);
--            profiles GIST(shop_location); messages(chat_id, created_at); payments(client_id, created_at), (mechanic_id, created_at)
-- + trigger to keep updated_at current
```

**SQL functions (RPC)** that replace phone-side logic:
| Function | Replaces |
|---|---|
| `nearby_mechanics(lat, lng, radius_km)` → mechanics + distance + avg rating + is_online | `getNearbyMechanics` (bug #5) |
| `nearby_requests(radius_km)` → pending, unassigned jobs within radius of *my shop location*, plus direct requests to me. Only for approved + available mechanics | `getNearbyServiceRequests` |
| `nearby_mechanics_for_request(request_id)` → approved, available mechanics within 30 km of the request, **sorted nearest shop first** (used to send push notifications in that order) | the distance loop in `notification_service.dart` |
| `accept_request(request_id, estimated_cost)` → `update … set mechanic_id = me where id = … and status = 'pending' and mechanic_id is null and (target_mechanic_id is null or target_mechanic_id = me)`. If 0 rows change, the job was already taken and the app shows "Job already taken" | `acceptServiceRequest` (bug #4, FCFS) |
| `set_mechanic_approval(mechanic_id, status)` → admin only; sets `approval_status`, `approved_by`, `approved_at` | manual edits in Firebase console |
| `complete_request(request_id, final_cost)` → sets status, inserts payment, updates totals in one transaction | `updateServiceRequestStatus('completed')` + both `runTransaction`s in `payment_service` |

**Row Level Security** (turn on for every table, replacing `firestore.rules`):
- **Admin role:** an admin is a `profiles` row with `user_type = 'admin'`, created by hand. A helper `is_admin()` (SQL function) checks it, and policies use it. Admin accounts are never created from the app's sign-up screens.
- `profiles`: anyone signed in can read; users update their own row **except** `approval_status`, `approved_by`, `approved_at`, `total_spent`, `total_earnings`, `user_type` (column privileges + a trigger that rejects changes to those columns unless `is_admin()`). Only `set_mechanic_approval` changes approval. Fixes bug #1.
- `service_requests`: clients see their own; mechanics see pending ones and ones assigned to them; only `accept_request` can assign a mechanic.
- `chats`/`messages`: only participants.
- `fares`, `payments`, `reviews`: only the client/mechanic involved; reviews insertable only by the request's client after completion.
- **Storage (`mechaline` bucket, private):** every policy requires `auth.role() = 'authenticated'`, plus:
  - `profile_images/{userId}/…`: any signed-in user can read; only that user can upload/replace.
  - `service_requests/{requestId}/…`: the request's client uploads; the client, the assigned/target mechanic, and mechanics who can see the pending job can read.
  - `chat_images/{chatId}/…`, `chat_voices/{chatId}/…`: only chat participants can read and upload.
  - Store the **file path** in the database (not a URL), and create a signed URL when displaying it.

**Status (2026-11-23): done. Gate passed** (security check passed, import counts match). Project ref `pncgrvpjvomnghvthwep`.
- `supabase/migrations/20261123000000_init.sql`: all tables, RLS, guard triggers, RPCs (`nearby_mechanics`, `nearby_requests`, `nearby_mechanics_for_request`, `accept_request`, `complete_request`, `set_mechanic_approval`, `get_or_create_chat`), realtime, and the private `mechaline` bucket with its policies.
- `supabase/tests/security_check.sql`: the gate's "must fail" list plus FCFS, fare, completion and review checks. Runs in a transaction and rolls back.
- Deviations from the outline above:
  - Locations are `latitude`/`longitude` columns (same names the app uses) with a generated PostGIS column for distance queries.
  - CNIC, license number and date of birth live in `profile_private` (owner and admin only), not in `profiles`, which every signed-in user can read.
  - One chat per client/mechanic pair, as the app does today. Chats are created only by `get_or_create_chat`. System messages are `type = 'system'` sent by the mechanic.
  - Reviews are readable by every signed-in user (they're shown on workshop pages). `rating`/`total_reviews` on `profiles` are kept by a trigger.
  - Fares: each side sets only its own confirmation, and changing the amount clears the other side's confirmation (today's app keeps it, which lets a confirmed fare change silently).
  - Request statuses: `chat, pending, accepted, on_the_way, arrived, in_progress, completed, cancelled`. Clients can only cancel; the assigned mechanic moves the job along; only `complete_request` completes it. `updated_at` is set by triggers, so the app doesn't need to send it.
- 2026-11-23: pushed with `supabase db push --remote`; `security_check.sql` → ALL CHECKS PASSED.
- `scripts/import_supabase.js`: wipes imported data, creates auth users (no passwords, `app_metadata.firebase_uid`), maps every collection, prints counts. `--dry-run` maps without touching Supabase. Dry run on the 2026-11-20 export: 19 users, 10 profiles, 4 requests, 1 fare, 1 chat, 5 messages. Skipped: 3 profiles with no auth account, 2 profiles with no role (they pick a role at next sign-in). Mechanics without `approval_status` import as `pending`.
- 2026-11-23: real import ran; Supabase counts match (19 users, 10 profiles, 4 requests, 1 fare, 1 chat, 5 messages).

**Data import script** (Node, reads Phase 0 JSON, writes with the service-role key):
1. Import Auth users first (see Phase 3). Build a map `firebase_uid → new uuid`.
2. Insert profiles, then requests, fares, chats, messages, reviews, payments, rewriting every `*_id` through the map and normalising field names (bug #6).
3. No files to copy: Firebase never had a Storage bucket. Keep `profile_image` as is when it's an external URL (e.g. Google avatar); new uploads store the bucket **path**.
4. Print row counts per table next to Firestore doc counts. They must match.

Make the script **re-runnable** (wipe and reload), because it runs many times during development and once more at cutover.

**Gate:** counts match. Security tests pass. Each of these must fail: as user A, read user B's chat or chat files; read the bucket while signed out; a mechanic approving themselves; a non-admin calling `set_mechanic_approval`; accepting a job already taken; accepting someone else's direct request.

### Phase 3: Auth
- Import Auth users by email (and Google identity) **without passwords**: the export returned no hashes, and there are no real users. Email users sign in with "Forgot password" once. Google users sign in as before (matched by email).
- Google sign-in: keep `google_sign_in` (with `forceAccountChooser` behaviour from commit c22c2b2), then call `supabase.auth.signInWithIdToken(provider: google, idToken, accessToken)`. Add the Android/Web client IDs in the Supabase dashboard → Auth → Google.
- Rewrite `auth_service.dart` and the auth parts of `auth_provider.dart`: register, login, Google, `completeGoogleSignUp`, reset password (Supabase sends the email; set the redirect URL), logout, the missing-phone prompt.
- `firebaseUser?.uid` → `supabase.auth.currentUser?.id` everywhere (all through `AuthProvider` after Phase 1).

**Gate:** checklist §5 A (accounts) including an imported old email user and an imported old Google user.

**Status (2026-11-23): Phases 3 and 4 done together, phone testing pending.** Imported users have new Supabase ids, so a Supabase-signed-in user can't use Firebase data: there is no bridge, so auth and every data domain moved in one step.
- `pubspec.yaml`: `supabase_flutter` added; `cloud_firestore`, `firebase_auth`, `firebase_storage` removed (`firebase_core` stays for Phase 6 push). `lib/` has no Firestore/Firebase Auth/Storage code left.
- `lib/services/db.dart`: client, row → app map (timestamps as `DateTime`), signed-URL cache. `lib/services/profile_data.dart`: profile adapter (adds `location` map and computed `is_online`, merges `profile_private` for the owner) and the update splitter (`location` → latitude/longitude, CNIC/license/dob → `profile_private`, unknown keys dropped).
- Auth: email/password, Google via `signInWithIdToken` (web client id as `serverClientId`), password reset by email link → `com.mechaline.mcp://reset-password` deep link → "Set a new password" dialog (`main.dart`). Wrong-password message tells imported users to use Forgot password.
- Requests: create (+ photos to bucket paths), `accept_request` (FCFS: "Job already taken" drops it from the list), status updates, `complete_request` (payment + totals in the database), nearby jobs/mechanics via RPC. Realtime via `.stream()`.
- Chats: `get_or_create_chat`, messages with image/voice uploads, signed URLs for display, system messages, old-chat cleanup. Fares, reviews, payments on their tables.
- Removed unused code: `auth_service.dart`, `firestore_utils.dart`, payment transactions/sync helpers, `createChatSession`, chat migration helper, location Firestore writes.
- Known: jobs taken by another mechanic stay in a mechanic's list until the next refresh or an Accept tap (RLS hides the change from them). Imported chat shows the import time.

### Phase 4: Data and realtime one domain at a time
Rewrite each service's internals with `supabase_flutter`. Screens don't change (that's the point of Phase 1). Order matters, because each depends on the previous one:

1. **Profiles**: `auth_provider` profile read/update, mechanic profile/KYC save (shop location → `shop_location`), heartbeat → `last_seen`.
2. **Service requests**: create, nearby (RPC), accept (RPC, FCFS: on "already taken" show a message and refresh the list), status updates, active/history lists. Pending-approval or unavailable mechanics see no jobs. Realtime: mechanic dashboard's pending-jobs listener and client active-request screen → `supabase.from('service_requests').stream(primaryKey: ['id'])`.
3. **Fares**: propose, counter, confirm. Realtime stream on the request's fare.
4. **Chats + messages + storage**: create chat, send text/image/voice (upload to bucket, then insert row), mark read, chat lists with last message. Realtime on `messages` filtered by `chat_id`.
5. **Reviews + payments**: submit review, ratings, payment history, earnings (`complete_request` RPC).

Firestore → Supabase cheat sheet:
| Firestore | Supabase |
|---|---|
| `.collection('x').doc(id).get()` | `.from('x').select().eq('id', id).single()` |
| `.add(data)` | `.insert(data).select().single()` |
| `.doc(id).set(data, merge)` | `.upsert(data)` |
| `.update(data)` | `.update(data).eq('id', id)` |
| `.where('a', isEqualTo: v)` | `.eq('a', v)` |
| `whereIn` / `arrayContains` | `.inFilter()` / `.contains()` |
| `.orderBy().limit()` | `.order().limit()` |
| `.snapshots()` | `.stream(primaryKey: ['id']).eq(...)` (enable Realtime on that table) |
| `runTransaction` / `batch` | SQL function called with `.rpc()` |
| `FieldValue.serverTimestamp()` | column default `now()` / trigger |
| `storage.ref(path).putFile()` + `getDownloadURL()` | `storage.from('mechaline').upload(path, file)`, save `path`; show with `createSignedUrl(path, 3600)` (cache it with `cached_network_image`) |

**Gate after each domain:** the matching part of §5 passes. Commit after each domain.

### Phase 5: Cutover
**When:** once, right before the Play Console release, after Phase 6 (FCM) is built and tested, so the first Supabase release already has push. Until then, testing keeps running against today's import. Cutover day takes about 1–2 hours.

**A. Before cutover day (any time)**
1. **Custom SMTP** in Supabase (Authentication → Emails → SMTP Settings). This is a blocker: the built-in sender only reaches project members, and every imported email user needs the "Forgot password" email to sign in.
2. Check the Supabase Auth settings:
   - "Confirm email" is off.
   - The redirect URL `com.mechaline.mcp://reset-password` is listed.
   - Google is enabled with both client IDs, the web client secret and "Skip nonce checks".
3. **Google sign-in on the Play build:** the Play App Signing SHA-1 (Play Console → Setup → App signing) must be on the Android OAuth client in Google Cloud / Firebase. If Google sign-in worked in the current Play version, it already is.
4. **Free-plan limits:** a free Supabase project pauses after 7 days without traffic and has no downloadable backups. Upgrade to Pro for launch, or at least plan for both.
5. Run the full §5 checklist on two phones. Then run `supabase/tests/security_check.sql` once more; it must pass.

**B. Cutover day**
1. **Freeze Firebase.**
   - Firebase console → Authentication → Settings → User actions: untick **Enable create (sign-up)**.
   - Firestore → Rules: publish the rules below. The old app can still read but can't write anything.
     ```
     rules_version = '2';
     service cloud.firestore {
       match /databases/{database}/documents {
         match /{document=**} { allow read: if request.auth != null; allow write: if false; }
       }
     }
     ```
2. **Fresh export:**
   ```
   cd scripts && GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json node export_firebase.js
   ```
3. **Dry run on that export:** `node import_supabase.js --dry-run`. The counts must look right, and the "Skipped" list must contain only expected entries.
4. **Clean out test data you don't want to keep:**
   - Supabase → Authentication → Users: delete the accounts made only for testing. The import wipe keeps non-imported accounts and their profiles; your admin account is one of these.
   - Storage → `mechaline`: delete test photos and voice notes.
5. **Import:** `node --env-file=.env import_supabase.js`.
   - It deletes all requests, chats, fares, reviews and payments, plus every imported user, then reloads them from the export.
   - It must end with `OK: Supabase row counts match`.
   - Imported users get **new IDs**, so testers must sign out or reinstall before signing in again.
6. **Approve mechanics:** run the approval SQL for any imported mechanic that is still `pending` and should be live.
7. **Smoke test:** on one phone, do a short pass of §5 with real imported accounts:
   - email user: Forgot password, then log in
   - Google user: log in
   - one request through accept, fare, complete and review
   - push arrives
8. **Release.** Merge `supabase-migration` into `main` (as a PR), bump the version in `pubspec.yaml`, build the app bundle (`flutter build appbundle`) and publish on Play Console.
9. **Watch for 48 hours** in Supabase → Logs (Auth, Postgres, Edge Functions) and in the Firebase Cloud Messaging reports.

**Rollback:** re-publish the previous Firestore rules and re-enable Firebase sign-ups; the old Play version works again at once. Anything users created in Supabase after the cutover would not exist in Firebase.

### Phase 6: Notifications and cleanup
**Status (built, not yet deployed or tested):**
- Database: `supabase/migrations/20261128000000_push.sql` adds `device_tokens` with the register/unregister RPCs, and a `push_event` trigger that uses pg_net to post events to the function. The trigger only fires once two Vault secrets exist: `push_url` and `push_secret`.
- Edge Function: `supabase/functions/send-push`. It chooses the recipients for every event in the table below and sends through FCM HTTP v1.
- App changes:
  - `firebase_messaging` is added. The app saves the phone's token after sign-in and removes it on logout.
  - Pushes that arrive while the app is open are shown with local notifications.
  - "job_taken" removes the job from other mechanics' lists immediately; the 15 s refresh stays as a fallback.
  - The old local-only notify calls and the open-app job listener are gone.
- Admin: users with `user_type = 'admin'` open on a "Pending mechanics" screen with Approve and Reject buttons.
- Kept until after Phase 5, because the import still needs them: the `firebase_uid` column, `firestore.rules`, `storage.rules` and `firebase.json`.
- Not done: tapping a push only opens the app; it doesn't go to a particular screen.

- **Push notifications** (bug #3, agreed fix): Supabase has no push service of its own. Keep `firebase_core` + add `firebase_messaging` for **FCM push only** (Firebase stays only as the push carrier, with no data in it). Steps:
  1. `device_tokens` table (user_id, fcm_token, platform, updated_at). The app saves its token after login and removes it on logout.
  2. Supabase **Edge Function `send-push`**, called by database webhooks:
     | Event | Who gets the push |
     |---|---|
     | New normal request | Nearby approved, available mechanics, **nearest shop first** (`nearby_mechanics_for_request`) |
     | New direct request | Only the target mechanic |
     | Job accepted | The client; other notified mechanics get "job taken" (silent, so the list refreshes) |
     | Fare proposed / counter / confirmed | The other party |
     | Status: on the way / arrived / in progress / completed | The client |
     | New chat message | The other participant |
     | Mechanic approved / rejected | That mechanic |
  3. Delete the local-only `notify*` calls in `notification_service.dart`. Keep `flutter_local_notifications` only for showing pushes while the app is open.
  - Test on a real device with the app in the foreground, in the background, and closed.
- Remove `cloud_firestore`, `firebase_storage`, `firebase_auth` from `pubspec.yaml`. Delete `firestore.rules`, `storage.rules`, `firestore.indexes.json` and the Firestore/Storage sections of `firebase.json`. Remove the `firebase_uid` column and the old field-name fallbacks.
- Keep Firebase data read-only for 30 days, then export a final backup and delete.
- **Admin approval:** an authenticated admin approves or rejects mechanics through `set_mechanic_approval`. The admin signs in like a normal user, with a `user_type = 'admin'` account made by hand. Either add a small "Pending mechanics" screen shown only to admins (list `approval_status = 'pending'` → Approve/Reject), or build a separate admin web panel later. Both use the same RPC, and approval triggers the push to the mechanic.

### Follow-up todo (agreed, do last: after Phases 5 and 6, including FCM push)
Done on 2026-11-29: all items below, plus tapping a push opens its job or chat. Needs `supabase db push --remote` for `20261129000000_price_list.sql`.
- [x] **Instant "job taken" while the app is open.** Today the mechanic dashboard re-checks every 15 s, because RLS hides a job from other mechanics once it is taken, so realtime never tells them. Fix: a database trigger on `service_requests` sends a Realtime **Broadcast** (`realtime.send`) on a `jobs` channel with `{request_id, status}` when a pending job is accepted or cancelled. The dashboard listens and removes that job at once. No Edge Function needed. Keep the 15 s refresh as a fallback.
- [x] **"Job taken" push when the app is closed:** part of Phase 6 `send-push` (table above).
- [x] **Price on accept:** tapping Accept asks "Your price for this job (Rs)". It saves the estimate and creates the first fare proposal, so the client sees a price straight away. Removes the hardcoded `?? 100`.
- [x] **"On the way" and "Arrived" buttons** for the mechanic (accepted → on_the_way → arrived → in_progress → completed). The service and system chat messages already exist; only the buttons and the client's live status view are missing.
- [x] **Price list (optional):** a few "service – from Rs X" lines on the mechanic profile, shown on their Explore / workshop page.
- [x] `workshop_details_screen.dart` showed a hardcoded `_reviewsList`; load real reviews instead.

---

## 4. File-by-file change list

| File | Phase | Change |
|---|---|---|
| `pubspec.yaml` | 2 / 6 | Add `supabase_flutter`; later remove Firestore/Storage/Auth, add `firebase_messaging` |
| `lib/main.dart` | 3 | `Supabase.initialize(url, anonKey)`; keep `Firebase.initializeApp` only for FCM |
| `lib/firebase_options.dart` | 6 | Keep (FCM only) |
| `lib/providers/auth_provider.dart` | 1, 3, 4 | Supabase auth + `profiles` table |
| `lib/services/auth_service.dart` | 3 | Supabase email + Google ID-token sign-in |
| `lib/services/service_request_service.dart` | 1, 4 | Table queries + RPCs; nearby search moves to SQL |
| `lib/services/chat_service.dart` | 1, 4 | `chats`/`messages` tables, storage buckets, realtime |
| `lib/services/payment_service.dart` | 1, 4 | Transactions → `complete_request` RPC |
| `lib/services/notification_service.dart` | 4, 6 | Pending-jobs listener → Supabase realtime; later FCM |
| `lib/services/location_service.dart` | 4 | `updateUserLocation` writes `profiles.shop_location` |
| `lib/services/fare_service.dart` (new) | 1, 4 | Fare logic from screens |
| `lib/services/review_service.dart` (new) | 1, 4 | Review logic from screens |
| `lib/providers/chat_provider.dart` | 1 | Delete if the legacy `messages` collection is unused |
| `lib/models/*.dart` | 1, 4 | `fromMap` reads Supabase column names; `DateTime` instead of `Timestamp`; `location` from lat/lng columns |
| `lib/screens/**` (13 screens with direct Firestore calls) | 1 | Call services only; **no change in Phase 4** |
| `lib/screens/auth/login_screen.dart`, `register_screen.dart` | 1 | Remove the self-approval line (bug #1); mechanics always start `pending` |
| `lib/screens/admin/pending_mechanics_screen.dart` (new, optional) | 6 | Admin-only approve/reject list |
| `supabase/functions/send-push/` (new) | 6 | Edge Function that sends FCM pushes |
| `lib/screens/auth/register_screen.dart`, `kyc_onboarding_screen.dart` | 1 | Profile writes through `AuthProvider` |
| `firestore.rules`, `storage.rules`, `firestore.indexes.json` | 6 | Delete (replaced by `supabase/migrations/*.sql`) |
| `supabase/migrations/*.sql` (new) | 2 | Schema, indexes, RLS, RPCs, buckets |
| `scripts/export_firebase.js`, `scripts/import_supabase.js` (new) | 0, 2 | One-off migration scripts |

---

## 5. Test checklist (run at every gate, two phones)

**A. Accounts**
- [ ] Register client (email). Register mechanic (email), who lands in "pending approval"
- [ ] Google sign-in: new user picks role; existing user logs straight in; account chooser shows
- [ ] Old account with no phone gets the phone prompt
- [ ] Password reset email arrives and works
- [ ] New mechanic (email **and** Google) is `pending`; sees no jobs and isn't listed on Explore
- [ ] Mechanic **cannot** approve themselves (app or direct API call); signed-in admin approves → mechanic gets a push and jobs unlock
- [ ] Admin reject → mechanic stays blocked

**B. Discovery**
- [ ] Mechanic sets shop location, which appears at that spot on the client's Explore map
- [ ] Mechanic with app open shows **Online**; closes app → **Offline** within ~10 min; Active/Offline toggle respected
- [ ] Mechanic >30 km away is not listed

**C. Requests**
- [ ] Client creates request with photos; photos visible to mechanic
- [ ] Mechanic within 30 km of shop sees it live (no restart); one >30 km away doesn't
- [ ] Direct request from Explore shows **only** to that mechanic, regardless of distance
- [ ] Normal request: nearest mechanic is notified first; **first to accept gets it**; second mechanic gets "Job already taken" and the job leaves their list
- [ ] Two mechanics tap Accept at the same moment, and exactly one wins
- [ ] Other mechanics cannot accept a direct request

**Storage**
- [ ] Signed-out request to any bucket file is refused
- [ ] Chat files can't be opened by a non-participant
- [ ] Images/voice notes still show after the signed URL expires (app fetches a new one)

**Notifications** (after Phase 6; app in foreground, background and closed)
- [ ] Each event in the Phase 6 table reaches the right phone, and only that phone

**D. Fare, job, chat**
- [ ] Propose, counter-offer and confirm fare, updating live on both phones
- [ ] Status flow: on the way → arrived → in progress → completed, live on client
- [ ] Chat: text, image, voice note; read receipts; chat list last message
- [ ] Other users cannot open the chat

**E. After the job**
- [ ] Payment recorded; client total spent and mechanic earnings update
- [ ] Review submitted once; mechanic rating updates
- [ ] Both history screens and payment history correct

---

## 6. Rough effort (one developer)

| Phase | Estimate |
|---|---|
| 0 Prep | done |
| 1 Move Firestore calls into services | 5–7 days |
| 2 Schema, RLS, RPCs, import script | 4–6 days |
| 3 Auth | 2–3 days |
| 4 Data + realtime (5 domains) | 6–9 days |
| 5 Cutover | 1 day + 2 days monitoring |
| 6 Push notifications + cleanup | 3–4 days |
| **Total** | **~5–7 weeks** |

These are estimates. Phases 1 and 4 carry the most risk of running long, because of the size of `client_dashboard_screen.dart` and `client_active_request_screen.dart`.
