// Phase 2/3: load a Firebase export (scripts/export/<ts>/) into Supabase.
//
//   node import_supabase.js --dry-run            # map the latest export, print counts, touch nothing
//   node --env-file=.env import_supabase.js      # WIPE imported data in Supabase, then reload it
//
// .env (git-ignored, never share it):
//   SUPABASE_URL=https://pncgrvpjvomnghvthwep.supabase.co
//   SUPABASE_SERVICE_ROLE_KEY=...   (Dashboard → Project Settings → API Keys → service_role / secret)
//
// Users are created without passwords: email users use "Forgot password" once,
// Google users are linked by email on their first Google sign-in.
const fs = require('fs');
const path = require('path');
const { randomUUID } = require('crypto');

const DRY = process.argv.includes('--dry-run');

// ---------------------------------------------------------------- export helpers
function latestExport() {
  const dir = path.join(__dirname, 'export');
  const runs = fs.readdirSync(dir).filter((d) => fs.statSync(path.join(dir, d)).isDirectory()).sort();
  if (!runs.length) throw new Error('No export found in scripts/export');
  return path.join(dir, runs[runs.length - 1]);
}

const ts = (v) => (v && typeof v === 'object' && v.__ts ? v.__ts : typeof v === 'string' && !isNaN(Date.parse(v)) ? new Date(v).toISOString() : null);
const num = (v) => (v === null || v === undefined || v === '' || isNaN(Number(v)) ? null : Number(v));
const str = (v) => (v === null || v === undefined || v === '' ? null : String(v));
const bool = (v, d = false) => (typeof v === 'boolean' ? v : d);
const pick = (o, ...keys) => { for (const k of keys) if (o[k] !== undefined && o[k] !== null) return o[k]; return null; };

// ---------------------------------------------------------------- mapping (pure)
// userId(firebaseUid) → new Supabase uuid, or undefined if that user wasn't imported.
function buildRows(firestore, userId) {
  const skipped = [];
  const out = { profiles: [], profile_private: [], service_requests: [], fares: [], chats: [], chat_participants: [], messages: [], reviews: [], payments: [] };

  // profiles
  for (const [fid, u] of Object.entries(firestore.users || {})) {
    const id = userId(fid);
    const type = str(pick(u, 'user_type', 'userType', 'role'))?.toLowerCase();
    if (!id) { skipped.push(`profile ${fid}: no auth account`); continue; }
    if (!['client', 'mechanic', 'admin'].includes(type)) { skipped.push(`profile ${fid}: no role (user picks one at next sign-in)`); continue; }
    const loc = u.location || {};
    const approval = str(pick(u, 'approval_status', 'approvalStatus'));
    out.profiles.push({
      id, firebase_uid: fid, user_type: type,
      name: str(u.name), phone: str(u.phone), whatsapp: str(u.whatsapp),
      city: str(u.city), gender: str(u.gender), address: str(u.address), bio: str(pick(u, 'bio', 'about')),
      profile_image: str(u.profile_image),
      shop_name: str(u.shop_name),
      latitude: num(pick(loc, 'lat', 'latitude') ?? loc.__geo?.lat),
      longitude: num(pick(loc, 'lng', 'longitude') ?? loc.__geo?.lng),
      skills: Array.isArray(u.skills) ? u.skills.map(String) : [],
      experience_years: num(pick(u, 'experience_years', 'experience')),
      offers_cargo: bool(u.offers_cargo), kyc_completed: bool(u.kyc_completed),
      max_distance_km: num(u.max_distance_km) ?? 30,
      is_available: bool(u.is_available, true),
      last_seen: ts(u.last_seen),
      // Missing approval: mechanics wait for an admin, clients don't need one.
      approval_status: type === 'mechanic' ? (['approved', 'rejected', 'pending'].includes(approval) ? approval : 'pending') : 'approved',
      vehicle_type: str(u.vehicle_type), vehicle_make: str(u.vehicle_make),
      vehicle_model: str(u.vehicle_model), vehicle_year: str(u.vehicle_year),
      notifications_enabled: bool(u.notifications_enabled, true),
      created_at: ts(pick(u, 'created_at', 'createdAt')) ?? new Date().toISOString(),
      updated_at: ts(pick(u, 'updated_at', 'updatedAt')) ?? new Date().toISOString(),
    });
    out.profile_private.push({
      id, cnic: str(u.cnic), license_number: str(u.license_number), dob: str(u.dob), email: str(u.email),
      total_spent: num(u.total_spent) ?? 0, total_earnings: num(u.total_earnings) ?? 0,
    });
  }
  const hasProfile = new Set(out.profiles.map((p) => p.id));
  const profileOf = (fid) => { const id = fid && userId(fid); return id && hasProfile.has(id) ? id : null; };

  // service_requests
  const requestId = {};
  const STATUSES = ['chat', 'pending', 'accepted', 'on_the_way', 'arrived', 'in_progress', 'completed', 'cancelled'];
  for (const [fid, r] of Object.entries(firestore.serviceRequests || {})) {
    const client = profileOf(r.client_id);
    if (!client) { skipped.push(`request ${fid}: client not imported`); continue; }
    const id = (requestId[fid] = randomUUID());
    out.service_requests.push({
      id, client_id: client,
      mechanic_id: profileOf(r.mechanic_id), target_mechanic_id: profileOf(r.target_mechanic_id),
      target_mechanic_name: str(r.target_mechanic_name),
      title: str(pick(r, 'title', 'service_title')), description: str(r.description), address: str(r.address),
      latitude: num(pick(r, 'latitude', 'lat')) ?? 0, longitude: num(pick(r, 'longitude', 'lng')) ?? 0,
      status: STATUSES.includes(r.status) ? r.status : 'pending',
      images: [], // Firebase never had a storage bucket
      needs_cargo: bool(r.needs_cargo), cargo_distance: num(r.cargo_distance),
      estimated_cost: num(r.estimated_cost), final_cost: num(r.final_cost),
      scheduled_time: ts(r.scheduled_time), accepted_at: ts(r.accepted_at), completed_at: ts(r.completed_at),
      cancelled_at: ts(r.cancelled_at), cancelled_by: str(r.cancelled_by),
      archived: bool(r.archived), archived_at: ts(r.archived_at), reviewed: bool(r.reviewed),
      created_at: ts(r.created_at) ?? new Date().toISOString(),
      updated_at: ts(r.updated_at) ?? ts(r.created_at) ?? new Date().toISOString(),
    });
  }

  // fares (one per request)
  const fareFor = new Set();
  for (const [fid, f] of Object.entries(firestore.fares || {})) {
    const req = requestId[f.service_request_id];
    const client = profileOf(f.client_id), mech = profileOf(f.mechanic_id);
    if (!req || !client || !mech) { skipped.push(`fare ${fid}: request or party not imported`); continue; }
    if (fareFor.has(req)) { skipped.push(`fare ${fid}: duplicate for request`); continue; }
    fareFor.add(req);
    const both = bool(f.client_confirmed) && bool(f.mechanic_confirmed);
    out.fares.push({
      id: randomUUID(), service_request_id: req, client_id: client, mechanic_id: mech,
      amount: num(f.amount) ?? 0, description: str(f.description), currency: str(f.currency) ?? 'PKR',
      client_confirmed: bool(f.client_confirmed), mechanic_confirmed: bool(f.mechanic_confirmed),
      confirmed_at: both ? ts(f.confirmed_at) ?? ts(f.updated_at) : null,
      created_at: ts(pick(f, 'created_at', 'timestamp')) ?? new Date().toISOString(),
      updated_at: ts(f.updated_at) ?? new Date().toISOString(),
    });
  }

  // chats, participants, messages
  for (const [fid, c] of Object.entries(firestore.chats || {})) {
    const members = [...new Set((c.participants || []).map(profileOf).filter(Boolean))];
    if (members.length < 2) { skipped.push(`chat ${fid}: fewer than 2 imported participants`); continue; }
    const id = randomUUID();
    out.chats.push({
      id, service_request_id: requestId[c.service_request_id] ?? null, last_message: str(c.last_message),
      created_at: ts(c.created_at) ?? new Date().toISOString(), updated_at: ts(c.updated_at) ?? new Date().toISOString(),
    });
    for (const m of members) out.chat_participants.push({ chat_id: id, user_id: m });
    const msgs = Object.values(firestore[`chats/${fid}/messages`] || {})
      .map((m) => ({ m, at: ts(pick(m, 'timestamp', 'created_at')) ?? new Date(0).toISOString() }))
      .sort((a, b) => a.at.localeCompare(b.at));
    for (const { m, at } of msgs) {
      const type = ['text', 'image', 'voice', 'system'].includes(m.type) ? m.type : 'text';
      out.messages.push({
        id: randomUUID(), chat_id: id, sender_id: profileOf(m.sender_id), // 'system' → null
        message: str(m.message), type, image_url: str(m.image_url), voice_url: str(m.voice_url),
        voice_duration: num(m.voice_duration), is_read: bool(pick(m, 'is_read', 'read')), created_at: at,
      });
    }
  }

  // reviews
  for (const [fid, r] of Object.entries(firestore.reviews || {})) {
    const req = requestId[r.service_request_id], client = profileOf(r.client_id), mech = profileOf(r.mechanic_id);
    const rating = num(r.rating);
    if (!req || !client || !mech || !(rating >= 1 && rating <= 5)) { skipped.push(`review ${fid}: missing link or bad rating`); continue; }
    out.reviews.push({
      id: randomUUID(), service_request_id: req, client_id: client, mechanic_id: mech,
      client_name: str(r.client_name), mechanic_name: str(r.mechanic_name), rating, comment: str(r.comment),
      created_at: ts(r.created_at) ?? new Date().toISOString(),
    });
  }

  // payments
  for (const [fid, p] of Object.entries(firestore.payments || {})) {
    const client = profileOf(p.client_id);
    if (!client || num(p.amount) === null) { skipped.push(`payment ${fid}: client not imported or no amount`); continue; }
    out.payments.push({
      id: randomUUID(), service_request_id: requestId[p.service_request_id] ?? null,
      client_id: client, mechanic_id: profileOf(p.mechanic_id), amount: num(p.amount),
      payment_method: str(p.payment_method) ?? 'cash', transaction_id: str(p.transaction_id),
      status: ['pending', 'completed', 'failed', 'refunded'].includes(p.status) ? p.status : 'completed',
      metadata: p.metadata && typeof p.metadata === 'object' ? p.metadata : {},
      created_at: ts(p.created_at) ?? new Date().toISOString(),
    });
  }

  return { out, skipped };
}

// ---------------------------------------------------------------- Supabase I/O
async function wipe(sb) {
  // Children first. Deleting the auth users cascades to profiles.
  const ALL = '00000000-0000-0000-0000-000000000000';
  for (const t of ['messages', 'chats', 'reviews', 'payments', 'fares', 'service_requests', 'profile_private']) {
    const { error } = await sb.from(t).delete().neq('id', ALL);
    if (error) throw new Error(`wipe ${t}: ${error.message}`);
  }
  for (let page = 1; ; page++) {
    const { data, error } = await sb.auth.admin.listUsers({ page, perPage: 1000 });
    if (error) throw error;
    for (const u of data.users) {
      if (u.app_metadata?.firebase_uid) {
        const { error: e } = await sb.auth.admin.deleteUser(u.id);
        if (e) throw new Error(`delete user ${u.email}: ${e.message}`);
      }
    }
    if (data.users.length < 1000) break;
  }
}

async function importUsers(sb, authUsers) {
  const map = {};
  for (const u of authUsers) {
    if (!u.email) { console.warn(`  skip auth user ${u.uid}: no email`); continue; }
    const { data, error } = await sb.auth.admin.createUser({
      email: u.email,
      email_confirm: true, // Google sign-in links to a confirmed email of the same address
      app_metadata: { firebase_uid: u.uid, firebase_providers: (u.providers || []).map((p) => p.providerId) },
      ban_duration: u.disabled ? '876000h' : undefined,
    });
    if (error) throw new Error(`create user ${u.email}: ${error.message}`);
    map[u.uid] = data.user.id;
  }
  return map;
}

async function insertAll(sb, out) {
  for (const [table, rows] of Object.entries(out)) {
    for (let i = 0; i < rows.length; i += 500) {
      // upsert: a database trigger already made each profile's private row
      const { error } = await sb.from(table).upsert(rows.slice(i, i + 500));
      if (error) throw new Error(`insert ${table}: ${error.message}`);
    }
  }
  // The message trigger set chats.updated_at to the import time; put the real time back.
  for (const c of out.chats) {
    const { error } = await sb.from('chats').update({ updated_at: c.updated_at }).eq('id', c.id);
    if (error) throw new Error(`chat time: ${error.message}`);
  }
}

async function countRows(sb, tables) {
  const res = {};
  for (const t of tables) {
    const { count, error } = await sb.from(t).select('*', { count: 'exact', head: true });
    res[t] = error ? `error: ${error.message}` : count;
  }
  return res;
}

// ---------------------------------------------------------------- main
async function main() {
  const dir = latestExport();
  const firestore = JSON.parse(fs.readFileSync(path.join(dir, 'firestore.json'), 'utf8'));
  const authUsers = JSON.parse(fs.readFileSync(path.join(dir, 'auth.json'), 'utf8'));
  console.log(`Export: ${path.basename(dir)} (${authUsers.length} auth users)`);

  let userMap;
  let sb;
  if (DRY) {
    userMap = Object.fromEntries(authUsers.filter((u) => u.email).map((u) => [u.uid, randomUUID()]));
  } else {
    const { SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY } = process.env;
    if (!SUPABASE_URL || !SUPABASE_SERVICE_ROLE_KEY) throw new Error('Set SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY in scripts/.env');
    const { createClient } = require('@supabase/supabase-js');
    sb = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, { auth: { persistSession: false } });
    console.log('Wiping previously imported data…');
    await wipe(sb);
    console.log('Creating auth users…');
    userMap = await importUsers(sb, authUsers);
  }

  const { out, skipped } = buildRows(firestore, (fid) => userMap[fid]);
  if (!DRY) { console.log('Inserting rows…'); await insertAll(sb, out); }

  const source = {
    'auth.users': authUsers.length, profiles: Object.keys(firestore.users || {}).length,
    service_requests: Object.keys(firestore.serviceRequests || {}).length,
    fares: Object.keys(firestore.fares || {}).length, chats: Object.keys(firestore.chats || {}).length,
    messages: Object.keys(firestore).filter((k) => /^chats\/[^/]+\/messages$/.test(k))
      .reduce((n, k) => n + Object.keys(firestore[k]).length, 0),
    reviews: Object.keys(firestore.reviews || {}).length, payments: Object.keys(firestore.payments || {}).length,
  };
  const db = DRY ? null : await countRows(sb, Object.keys(out));
  console.log('\n table              firebase  mapped  supabase');
  for (const t of Object.keys(source)) {
    const mapped = t === 'auth.users' ? Object.keys(userMap).length : out[t].length;
    console.log(` ${t.padEnd(18)} ${String(source[t]).padStart(8)} ${String(mapped).padStart(7)} ${String(db ? db[t] ?? '' : '-').padStart(9)}`);
  }
  if (skipped.length) console.log(`\nSkipped (${skipped.length}):\n  ` + skipped.join('\n  '));
  if (db) {
    const bad = Object.keys(out).filter((t) => db[t] !== out[t].length);
    if (bad.length) { console.error(`\nMISMATCH in: ${bad.join(', ')}`); process.exit(1); }
    console.log('\nOK: Supabase row counts match the mapped rows.');
  }
}

if (require.main === module) main().catch((e) => { console.error(e.message || e); process.exit(1); });
module.exports = { buildRows };
