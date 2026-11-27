// Phase 6: turns database events (see migrations/20261128000000_push.sql) into
// FCM pushes. Deploy: supabase functions deploy send-push --no-verify-jwt
// Secrets: FCM_SERVICE_ACCOUNT (Firebase service account JSON), PUSH_SECRET.
import { createClient } from 'npm:@supabase/supabase-js@2';

type Row = Record<string, any>;
type Event = { table: string; type: 'INSERT' | 'UPDATE'; actor: string | null; record: Row; old_record: Row | null };
type Push = { to: string[]; title?: string; body?: string; data: Record<string, string> };

const sb = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
  auth: { persistSession: false },
});
const account = JSON.parse(Deno.env.get('FCM_SERVICE_ACCOUNT') ?? '{}');

// ---------------------------------------------------------------- FCM auth
let cached: { token: string; exp: number } | null = null;

const b64url = (b: ArrayBuffer | Uint8Array | string) =>
  btoa(typeof b === 'string' ? b : String.fromCharCode(...new Uint8Array(b instanceof Uint8Array ? b : new Uint8Array(b))))
    .replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');

async function accessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.exp - 60 > now) return cached.token;
  const der = Uint8Array.from(
    atob(account.private_key.replace(/-----[^-]+-----/g, '').replace(/\s/g, '')),
    (c) => c.charCodeAt(0),
  );
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const unsigned = `${b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }))}.${b64url(JSON.stringify({
    iss: account.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 3600,
  }))}`;
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(unsigned));
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${unsigned}.${b64url(sig)}`,
    }),
  });
  if (!res.ok) throw new Error(`google token: ${res.status} ${await res.text()}`);
  const json = await res.json();
  cached = { token: json.access_token, exp: now + json.expires_in };
  return cached.token;
}

// ---------------------------------------------------------------- sending
/** Sends to every phone of the users in [to], in that order. Silent if no title. */
async function send(p: Push) {
  const users = [...new Set(p.to.filter(Boolean))];
  if (!users.length) return 0;
  // Visible pushes respect the user's notification switch; silent ones always go.
  let allowed = users;
  if (p.title) {
    const { data } = await sb.from('profiles').select('id').in('id', users).eq('notifications_enabled', true);
    const ok = new Set((data ?? []).map((r) => r.id));
    allowed = users.filter((u) => ok.has(u));
  }
  const { data: tokens } = await sb.from('device_tokens').select('token, user_id').in('user_id', allowed);
  if (!tokens?.length) return 0;
  tokens.sort((a, b) => allowed.indexOf(a.user_id) - allowed.indexOf(b.user_id)); // nearest first

  const auth = await accessToken();
  let sent = 0;
  for (const { token } of tokens) {
    const message: Row = { token, data: p.data, android: { priority: 'high' } };
    if (p.title) {
      message.notification = { title: p.title, body: p.body ?? '' };
      message.android.notification = { channel_id: 'mechaline_channel' };
    }
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${auth}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ message }),
    });
    if (res.ok) { sent++; continue; }
    const err = await res.text();
    // Uninstalled app or stale token: forget it.
    if (res.status === 404 || err.includes('UNREGISTERED') || err.includes('registration token is not a valid')) {
      await sb.from('device_tokens').delete().eq('token', token);
    } else {
      console.error(`fcm ${res.status}: ${err}`);
    }
  }
  return sent;
}

const name = async (id: string | null | undefined, fallback: string) => {
  if (!id) return fallback;
  const { data } = await sb.from('profiles').select('name').eq('id', id).maybeSingle();
  return data?.name || fallback;
};
const rs = (n: unknown) => `Rs ${Math.round(Number(n) || 0)}`;
const nearby = async (requestId: string) => {
  const { data, error } = await sb.rpc('nearby_mechanics_for_request', { p_request_id: requestId });
  if (error) console.error(`nearby: ${error.message}`);
  return (data ?? []).map((r: Row) => r.mechanic_id as string);
};

// ---------------------------------------------------------------- events → pushes
export async function pushesFor(e: Event): Promise<Push[]> {
  const r = e.record;
  const old = e.old_record;

  if (e.table === 'service_requests') {
    const data = { type: '', request_id: String(r.id) };
    const title = r.title || 'service request';
    if (e.type === 'INSERT') {
      const direct = !!r.target_mechanic_id;
      return [{
        to: await nearby(r.id),
        title: direct ? '📌 Direct Job Booking!' : '🔧 New Job Nearby!',
        body: `${title}\n${r.address ?? ''}`.trim(),
        data: { ...data, type: 'new_job' },
      }];
    }
    const out: Push[] = [];
    // A job leaves the open list: tell the other mechanics' phones quietly.
    if (old?.status === 'pending' && ['accepted', 'cancelled'].includes(r.status)) {
      out.push({ to: (await nearby(r.id)).filter((m: string) => m !== r.mechanic_id), data: { ...data, type: 'job_taken' } });
    }
    const mech = await name(r.mechanic_id, 'Your mechanic');
    const toClient: Record<string, [string, string]> = {
      accepted: ['✅ Mechanic Accepted!', `${mech} accepted your request for ${title}. Fare negotiation will begin.`],
      on_the_way: ['🚗 Mechanic On The Way', `${mech} is heading to your location`],
      arrived: ['📍 Mechanic Arrived', `${mech} has arrived at your location`],
      in_progress: ['🔧 Work Started', `${mech} has started working on your vehicle`],
      completed: ['✅ Work Completed', `${mech} completed ${title}. Please review the service.`],
    };
    if (toClient[r.status]) {
      const [t, b] = toClient[r.status];
      out.push({ to: [r.client_id], title: t, body: b, data: { ...data, type: r.status } });
    }
    if (r.status === 'cancelled' && r.mechanic_id && e.actor === r.client_id) {
      out.push({ to: [r.mechanic_id], title: '❌ Job Cancelled', body: `The client cancelled ${title}`, data: { ...data, type: 'cancelled' } });
    }
    return out;
  }

  if (e.table === 'fares') {
    const other = e.actor === r.client_id ? r.mechanic_id : e.actor === r.mechanic_id ? r.client_id : null;
    if (!other) return [];
    const who = await name(e.actor, 'The other side');
    const data = { type: 'fare', request_id: String(r.service_request_id) };
    if (e.type === 'INSERT') {
      return [{ to: [other], title: '💰 New Fare Proposal', body: `${who} proposed ${rs(r.amount)}. Review and confirm.`, data }];
    }
    if (!old?.confirmed_at && r.confirmed_at) {
      return [{ to: [other], title: '✅ Fare Confirmed!', body: `${who} confirmed ${rs(r.amount)}. The job can start.`, data }];
    }
    if (Number(old?.amount) !== Number(r.amount)) {
      return [{ to: [other], title: '💰 New Fare Counter-Offer', body: `${who} proposed ${rs(r.amount)}`, data }];
    }
    return [];
  }

  if (e.table === 'messages') {
    const { data: members } = await sb.from('chat_participants').select('user_id').eq('chat_id', r.chat_id).neq('user_id', r.sender_id);
    const text = r.type === 'image' ? '📷 Photo' : r.type === 'voice' ? '🎤 Voice message' : String(r.message ?? '');
    return [{
      to: (members ?? []).map((m) => m.user_id),
      title: `💬 ${await name(r.sender_id, 'New message')}`,
      body: text.length > 80 ? `${text.slice(0, 80)}…` : text,
      data: { type: 'message', chat_id: String(r.chat_id) },
    }];
  }

  if (e.table === 'profiles' && r.user_type === 'mechanic') {
    const msg: Record<string, [string, string]> = {
      approved: ['🎉 Account Approved', 'You can now receive jobs on MechaLine.'],
      rejected: ['Account Not Approved', 'Your mechanic account was not approved. Contact support for details.'],
    };
    if (!msg[r.approval_status]) return [];
    const [t, b] = msg[r.approval_status];
    return [{ to: [r.id], title: t, body: b, data: { type: 'approval', status: r.approval_status } }];
  }
  return [];
}

Deno.serve(async (req) => {
  const secret = Deno.env.get('PUSH_SECRET');
  if (!secret || req.headers.get('x-push-secret') !== secret) return new Response('forbidden', { status: 403 });
  try {
    const event = (await req.json()) as Event;
    let sent = 0;
    for (const p of await pushesFor(event)) sent += await send(p);
    return Response.json({ sent });
  } catch (err) {
    console.error(err);
    return Response.json({ error: String(err) }, { status: 500 });
  }
});
