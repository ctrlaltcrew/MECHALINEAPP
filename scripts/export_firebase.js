// One-off export of all Firestore data + Auth users to JSON (Phase 0).
// Usage:
//   cd scripts && npm install
//   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json node export_firebase.js
// Output: scripts/export/<timestamp>/{firestore.json,auth.json,counts.json}
// The output contains personal data and password hashes: never commit it.

const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

admin.initializeApp({ credential: admin.credential.applicationDefault() });
const db = admin.firestore();

// Firestore types -> plain JSON the import script can read.
function toJson(v) {
  if (v === null || v === undefined) return v;
  if (v instanceof admin.firestore.Timestamp) return { __ts: v.toDate().toISOString() };
  if (v instanceof admin.firestore.GeoPoint) return { __geo: { lat: v.latitude, lng: v.longitude } };
  if (v instanceof admin.firestore.DocumentReference) return { __ref: v.path };
  if (Array.isArray(v)) return v.map(toJson);
  if (typeof v === 'object') return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, toJson(x)]));
  return v;
}

// Walks every collection and subcollection. Result: { "chats/abc/messages": { docId: data } }
async function exportCollections(collections, out) {
  for (const col of collections) {
    const snap = await col.get();
    out[col.path] = out[col.path] || {};
    for (const doc of snap.docs) {
      out[col.path][doc.id] = toJson(doc.data());
      await exportCollections(await doc.ref.listCollections(), out);
    }
    // Docs with only subcollections (no fields) don't appear in get(); catch them too.
    for (const ref of await col.listDocuments()) {
      if (!(ref.id in out[col.path])) await exportCollections(await ref.listCollections(), out);
    }
  }
}

async function exportAuth() {
  const users = [];
  let pageToken;
  do {
    const page = await admin.auth().listUsers(1000, pageToken);
    for (const u of page.users) {
      users.push({
        uid: u.uid,
        email: u.email,
        emailVerified: u.emailVerified,
        phoneNumber: u.phoneNumber,
        displayName: u.displayName,
        photoURL: u.photoURL,
        disabled: u.disabled,
        passwordHash: u.passwordHash, // needs the hash params from Firebase console for import
        passwordSalt: u.passwordSalt,
        providers: u.providerData.map((p) => ({ providerId: p.providerId, uid: p.uid, email: p.email })),
        createdAt: u.metadata.creationTime,
        lastSignInAt: u.metadata.lastSignInTime,
      });
    }
    pageToken = page.pageToken;
  } while (pageToken);
  return users;
}

(async () => {
  const dir = path.join(__dirname, 'export', new Date().toISOString().replace(/[:.]/g, '-'));
  fs.mkdirSync(dir, { recursive: true });

  const firestore = {};
  await exportCollections(await db.listCollections(), firestore);
  const auth = await exportAuth();

  const counts = Object.fromEntries(Object.entries(firestore).map(([k, v]) => [k, Object.keys(v).length]));
  counts['auth.users'] = auth.length;

  fs.writeFileSync(path.join(dir, 'firestore.json'), JSON.stringify(firestore, null, 2));
  fs.writeFileSync(path.join(dir, 'auth.json'), JSON.stringify(auth, null, 2));
  fs.writeFileSync(path.join(dir, 'counts.json'), JSON.stringify(counts, null, 2));

  // Collapse subcollection paths (chats/<id>/messages -> chats/*/messages) for a readable summary.
  const summary = {};
  for (const [k, n] of Object.entries(counts)) {
    const key = k.split('/').map((s, i) => (i % 2 ? '*' : s)).join('/');
    summary[key] = (summary[key] || 0) + n;
  }
  console.table(summary);
  console.log(`Wrote ${dir}`);
  if (auth.length && !auth.some((u) => u.passwordHash)) {
    console.warn('No password hashes exported: the service account needs the Firebase Auth Admin role.');
  }
  process.exit(0);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
