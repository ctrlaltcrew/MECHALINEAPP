-- Phase 6: push notifications through FCM.
-- Events on requests, fares, messages and mechanic approval are posted to the
-- `send-push` Edge Function, which picks the recipients and calls FCM.
--
-- One-time setup after `supabase db push --remote` (SQL editor):
--   select vault.create_secret('https://<ref>.supabase.co/functions/v1/send-push', 'push_url');
--   select vault.create_secret('<random string, same as PUSH_SECRET>', 'push_secret');
-- Until both secrets exist, no pushes are sent and nothing else changes.

create extension if not exists pg_net;

-- ---------------------------------------------------------------- device tokens
-- One row per phone. Written only through the two RPCs below, so a phone that
-- signs in to another account moves its token to that account.
create table public.device_tokens (
  token text primary key,
  user_id uuid not null references public.profiles on delete cascade,
  platform text,
  updated_at timestamptz not null default now()
);
create index device_tokens_user_id on public.device_tokens (user_id);
alter table public.device_tokens enable row level security; -- no policies: RPCs only

create or replace function public.register_device_token(p_token text, p_platform text default null)
returns void
language sql security definer set search_path = public as $$
  insert into device_tokens (token, user_id, platform)
  select p_token, auth.uid(), p_platform where auth.uid() is not null
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();
$$;

create or replace function public.unregister_device_token(p_token text)
returns void
language sql security definer set search_path = public as $$
  delete from device_tokens where token = p_token and user_id = auth.uid();
$$;

revoke all on function public.register_device_token(text, text) from public, anon;
revoke all on function public.unregister_device_token(text) from public, anon;
grant execute on function public.register_device_token(text, text) to authenticated;
grant execute on function public.unregister_device_token(text) to authenticated;

-- ---------------------------------------------------------------- recipients
-- The Edge Function (service role) also needs the nearby mechanics of a request.
create or replace function public.nearby_mechanics_for_request(p_request_id uuid)
returns table (mechanic_id uuid, distance_km double precision)
language sql stable security definer set search_path = public, extensions as $$
  select p.id, st_distance(p.shop_location, r.location) / 1000
  from service_requests r
  join profiles p on p.user_type = 'mechanic' and p.approval_status = 'approved' and p.is_available
  where r.id = p_request_id
    and (r.client_id = auth.uid() or is_admin() or auth.role() = 'service_role')
    and (p.id = r.target_mechanic_id
         or (r.target_mechanic_id is null
             and st_dwithin(p.shop_location, r.location, least(p.max_distance_km, 30) * 1000)))
  order by 2;
$$;

-- ---------------------------------------------------------------- event hook
-- Posts {table, type, actor, record, old_record} to send-push. Never blocks the
-- write: a missing secret or a network error only skips the push.
create or replace function public.push_event() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_url text;
  v_secret text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'push_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'push_secret';
  if v_url is null or v_secret is null then return null; end if;

  perform net.http_post(
    url := v_url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', v_secret),
    body := jsonb_build_object(
      'table', tg_table_name,
      'type', tg_op,
      'actor', auth.uid(),
      'record', to_jsonb(new) - 'location',
      'old_record', case when tg_op = 'UPDATE' then to_jsonb(old) - 'location' end
    )
  );
  return null;
exception when others then
  raise warning 'push_event skipped: %', sqlerrm;
  return null;
end $$;

create trigger push_service_request_insert after insert on public.service_requests
  for each row when (new.status = 'pending') execute function public.push_event();
create trigger push_service_request_status after update of status on public.service_requests
  for each row when (old.status is distinct from new.status) execute function public.push_event();
create trigger push_fare after insert or update on public.fares
  for each row execute function public.push_event();
create trigger push_message after insert on public.messages
  for each row when (new.type <> 'system') execute function public.push_event();
create trigger push_approval after update of approval_status on public.profiles
  for each row when (old.approval_status is distinct from new.approval_status)
  execute function public.push_event();
