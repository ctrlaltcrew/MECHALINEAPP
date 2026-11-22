-- MechaLine initial schema (Phase 2 of SUPABASE_MIGRATION.md).
-- Tables, row level security, RPCs and the private `mechaline` storage bucket.
-- Guard triggers only restrict calls made as the `authenticated` role (the app);
-- SECURITY DEFINER functions and the service-role import script bypass them.

create extension if not exists postgis with schema extensions;
set search_path = public, extensions;

-- ============================================================ helpers

create or replace function public.set_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

-- ============================================================ tables

create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  firebase_uid text unique,                 -- import mapping; drop after cutover
  user_type text not null check (user_type in ('client','mechanic','admin')),
  name text, email text, phone text, whatsapp text,
  city text, gender text, address text, bio text,
  profile_image text,                       -- bucket path, or external URL (Google avatar)
  -- mechanic
  shop_name text,
  latitude double precision, longitude double precision,
  shop_location geography(point) generated always as (
    case when latitude is not null and longitude is not null
      then st_setsrid(st_makepoint(longitude, latitude), 4326)::geography end
  ) stored,
  skills text[] not null default '{}',
  experience_years int,
  offers_cargo boolean not null default false,
  kyc_completed boolean not null default false,
  max_distance_km int not null default 30,
  is_available boolean not null default true,
  last_seen timestamptz,                    -- online = last_seen within 10 min
  approval_status text not null default 'pending'
    check (approval_status in ('pending','approved','rejected')),
  approved_by uuid references public.profiles, approved_at timestamptz,
  -- client
  vehicle_type text, vehicle_make text, vehicle_model text, vehicle_year text,
  -- maintained by the database only
  total_spent numeric not null default 0,
  total_earnings numeric not null default 0,
  rating numeric not null default 0,
  total_reviews int not null default 0,
  notifications_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Sensitive identity data: only the owner and admins can read it.
create table public.profile_private (
  id uuid primary key references public.profiles on delete cascade,
  cnic text, license_number text, dob text,
  updated_at timestamptz not null default now()
);

create table public.service_requests (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.profiles,
  mechanic_id uuid references public.profiles,
  target_mechanic_id uuid references public.profiles,
  target_mechanic_name text,
  title text, description text, address text,
  latitude double precision not null default 0,
  longitude double precision not null default 0,
  location geography(point) generated always as (
    st_setsrid(st_makepoint(longitude, latitude), 4326)::geography
  ) stored,
  status text not null default 'pending' check (status in
    ('chat','pending','accepted','on_the_way','arrived','in_progress','completed','cancelled')),
  images text[] not null default '{}',     -- bucket paths
  needs_cargo boolean not null default false,
  cargo_distance numeric,
  estimated_cost numeric, final_cost numeric,
  scheduled_time timestamptz,
  accepted_at timestamptz, completed_at timestamptz,
  cancelled_at timestamptz, cancelled_by text,
  archived boolean not null default false, archived_at timestamptz,
  reviewed boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.fares (
  id uuid primary key default gen_random_uuid(),
  service_request_id uuid not null unique references public.service_requests on delete cascade,
  client_id uuid not null references public.profiles,
  mechanic_id uuid not null references public.profiles,
  amount numeric not null check (amount >= 0),
  description text,
  currency text not null default 'PKR',
  mechanic_confirmed boolean not null default false,
  client_confirmed boolean not null default false,
  confirmed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- One chat per client/mechanic pair (the app reuses it across requests).
create table public.chats (
  id uuid primary key default gen_random_uuid(),
  service_request_id uuid references public.service_requests on delete set null,
  last_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.chat_participants (
  chat_id uuid not null references public.chats on delete cascade,
  user_id uuid not null references public.profiles on delete cascade,
  primary key (chat_id, user_id)
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  chat_id uuid not null references public.chats on delete cascade,
  sender_id uuid references public.profiles on delete set null,
  message text,
  type text not null default 'text' check (type in ('text','image','voice','system')),
  image_url text, voice_url text,           -- bucket paths
  voice_duration int,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  service_request_id uuid not null unique references public.service_requests on delete cascade,
  client_id uuid not null references public.profiles,
  mechanic_id uuid not null references public.profiles,
  client_name text, mechanic_name text,
  rating numeric not null check (rating between 1 and 5),
  comment text,
  created_at timestamptz not null default now()
);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  service_request_id uuid references public.service_requests on delete set null,
  client_id uuid not null references public.profiles,
  mechanic_id uuid references public.profiles,
  amount numeric not null,
  payment_method text not null default 'cash',
  transaction_id text,
  status text not null default 'completed'
    check (status in ('pending','completed','failed','refunded')),
  metadata jsonb not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ============================================================ indexes

create index on public.profiles using gist (shop_location);
create index on public.profiles (user_type, approval_status);
create index on public.service_requests (status);
create index on public.service_requests (client_id);
create index on public.service_requests (mechanic_id);
create index on public.service_requests (target_mechanic_id);
create index on public.service_requests using gist (location);
create index on public.fares (client_id);
create index on public.fares (mechanic_id);
create index on public.chat_participants (user_id);
create index on public.messages (chat_id, created_at);
create index on public.reviews (mechanic_id);
create index on public.payments (client_id, created_at);
create index on public.payments (mechanic_id, created_at);

create trigger set_updated_at before update on public.profiles for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.profile_private for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.service_requests for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.fares for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.chats for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.payments for each row execute function public.set_updated_at();

-- ============================================================ access helpers

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and user_type = 'admin');
$$;

create or replace function public.is_approved_mechanic() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles
    where id = auth.uid() and user_type = 'mechanic' and approval_status = 'approved');
$$;

create or replace function public.is_chat_member(p_chat_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from chat_participants where chat_id = p_chat_id and user_id = auth.uid());
$$;

-- ============================================================ guard triggers

-- Profiles: the app can't pick admin, approve itself or edit totals/ratings.
create or replace function public.guard_profile() returns trigger
language plpgsql set search_path = public as $$
begin
  if current_user <> 'authenticated' or is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    if new.user_type not in ('client','mechanic') then
      raise exception 'user_type must be client or mechanic';
    end if;
    new.approval_status := case when new.user_type = 'mechanic' then 'pending' else 'approved' end;
    new.approved_by := null; new.approved_at := null; new.firebase_uid := null;
    new.total_spent := 0; new.total_earnings := 0; new.rating := 0; new.total_reviews := 0;
  elsif new.user_type is distinct from old.user_type
     or new.approval_status is distinct from old.approval_status
     or new.approved_by is distinct from old.approved_by
     or new.approved_at is distinct from old.approved_at
     or new.firebase_uid is distinct from old.firebase_uid
     or new.total_spent is distinct from old.total_spent
     or new.total_earnings is distinct from old.total_earnings
     or new.rating is distinct from old.rating
     or new.total_reviews is distinct from old.total_reviews then
    raise exception 'these profile fields can only be changed by an admin';
  end if;
  return new;
end $$;
create trigger guard_profile before insert or update on public.profiles
  for each row execute function public.guard_profile();

-- Requests: mechanics are assigned only by accept_request, completion only by
-- complete_request. Clients may cancel; the assigned mechanic moves the job along.
create or replace function public.guard_service_request() returns trigger
language plpgsql set search_path = public as $$
begin
  if current_user <> 'authenticated' or is_admin() then return new; end if;
  if new.client_id is distinct from old.client_id
     or new.mechanic_id is distinct from old.mechanic_id
     or new.target_mechanic_id is distinct from old.target_mechanic_id
     or new.final_cost is distinct from old.final_cost
     or new.accepted_at is distinct from old.accepted_at
     or new.completed_at is distinct from old.completed_at
     or new.reviewed is distinct from old.reviewed then
    raise exception 'field can not be changed directly';
  end if;
  if new.status is distinct from old.status then
    if auth.uid() = old.client_id then
      if new.status <> 'cancelled' or old.status in ('completed','cancelled') then
        raise exception 'client can only cancel an open request';
      end if;
    elsif auth.uid() = old.mechanic_id then
      if new.status not in ('accepted','on_the_way','arrived','in_progress')
         or old.status in ('completed','cancelled') then
        raise exception 'use complete_request to finish a job';
      end if;
    end if;
  end if;
  return new;
end $$;
create trigger guard_service_request before update on public.service_requests
  for each row execute function public.guard_service_request();

-- Fares: each side can only set its own confirmation; changing the amount
-- clears the other side's confirmation; confirmed_at is set when both agree.
create or replace function public.guard_fare() returns trigger
language plpgsql set search_path = public as $$
begin
  if current_user = 'authenticated' and not is_admin() then
    if tg_op = 'INSERT' then
      new.client_confirmed := auth.uid() = new.client_id;
      new.mechanic_confirmed := auth.uid() = new.mechanic_id;
    else
      if auth.uid() = old.client_id then
        if new.mechanic_confirmed and not old.mechanic_confirmed then
          raise exception 'only the mechanic can confirm for the mechanic';
        end if;
        if new.amount is distinct from old.amount then new.mechanic_confirmed := false; end if;
      elsif auth.uid() = old.mechanic_id then
        if new.client_confirmed and not old.client_confirmed then
          raise exception 'only the client can confirm for the client';
        end if;
        if new.amount is distinct from old.amount then new.client_confirmed := false; end if;
      end if;
    end if;
  end if;
  new.confirmed_at := case when new.client_confirmed and new.mechanic_confirmed
    then coalesce(new.confirmed_at, now()) end;
  return new;
end $$;
create trigger guard_fare before insert or update on public.fares
  for each row execute function public.guard_fare();

-- New message → chat preview + order.
create or replace function public.on_message_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update chats set
    last_message = case new.type
      when 'image' then '📷 Photo'
      when 'voice' then '🎤 Voice message'
      when 'system' then '💡 ' || coalesce(new.message, '')
      else new.message end
  where id = new.chat_id;
  return new;
end $$;
create trigger on_message_insert after insert on public.messages
  for each row execute function public.on_message_insert();

-- New review → mark request reviewed, refresh mechanic rating.
create or replace function public.on_review_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update service_requests set reviewed = true where id = new.service_request_id;
  update profiles p set
    rating = r.avg, total_reviews = r.cnt
  from (select coalesce(avg(rating), 0) avg, count(*) cnt
        from reviews where mechanic_id = new.mechanic_id) r
  where p.id = new.mechanic_id;
  return new;
end $$;
create trigger on_review_insert after insert on public.reviews
  for each row execute function public.on_review_insert();

-- ============================================================ row level security

alter table public.profiles enable row level security;
alter table public.profile_private enable row level security;
alter table public.service_requests enable row level security;
alter table public.fares enable row level security;
alter table public.chats enable row level security;
alter table public.chat_participants enable row level security;
alter table public.messages enable row level security;
alter table public.reviews enable row level security;
alter table public.payments enable row level security;

-- profiles
create policy "read profiles" on public.profiles for select to authenticated using (true);
create policy "create own profile" on public.profiles for insert to authenticated
  with check (id = auth.uid());
create policy "update own profile" on public.profiles for update to authenticated
  using (id = auth.uid() or is_admin()) with check (id = auth.uid() or is_admin());

-- profile_private
create policy "own private data" on public.profile_private for all to authenticated
  using (id = auth.uid() or is_admin()) with check (id = auth.uid() or is_admin());

-- service_requests
create policy "read requests" on public.service_requests for select to authenticated using (
  client_id = auth.uid() or mechanic_id = auth.uid() or target_mechanic_id = auth.uid()
  or (status = 'pending' and mechanic_id is null and target_mechanic_id is null and is_approved_mechanic())
  or is_admin());
create policy "client creates request" on public.service_requests for insert to authenticated
  with check (
    client_id = auth.uid() and final_cost is null and not reviewed
    and (status = 'pending' and mechanic_id is null
         or status = 'chat' and mechanic_id is not null));
create policy "parties update request" on public.service_requests for update to authenticated
  using (client_id = auth.uid() or mechanic_id = auth.uid() or is_admin());

-- fares
create policy "parties read fare" on public.fares for select to authenticated
  using (client_id = auth.uid() or mechanic_id = auth.uid() or is_admin());
create policy "parties propose fare" on public.fares for insert to authenticated with check (
  (client_id = auth.uid() or mechanic_id = auth.uid())
  and exists (select 1 from service_requests r where r.id = service_request_id
              and r.client_id = fares.client_id and r.mechanic_id = fares.mechanic_id));
create policy "parties update fare" on public.fares for update to authenticated
  using (client_id = auth.uid() or mechanic_id = auth.uid());
revoke update on public.fares from authenticated;
grant update (amount, description, currency, mechanic_confirmed, client_confirmed, updated_at)
  on public.fares to authenticated;

-- chats (created only through get_or_create_chat)
create policy "members read chat" on public.chats for select to authenticated
  using (is_chat_member(id) or is_admin());
create policy "members delete chat" on public.chats for delete to authenticated
  using (is_chat_member(id));
create policy "members read participants" on public.chat_participants for select to authenticated
  using (is_chat_member(chat_id) or is_admin());

-- messages
create policy "members read messages" on public.messages for select to authenticated
  using (is_chat_member(chat_id) or is_admin());
create policy "members send messages" on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and is_chat_member(chat_id));
create policy "members mark read" on public.messages for update to authenticated
  using (is_chat_member(chat_id));
revoke update on public.messages from authenticated;
grant update (is_read) on public.messages to authenticated;

-- reviews: public within the app; one per completed request, by its client
create policy "read reviews" on public.reviews for select to authenticated using (true);
create policy "client reviews completed job" on public.reviews for insert to authenticated with check (
  client_id = auth.uid()
  and exists (select 1 from service_requests r where r.id = service_request_id
              and r.client_id = auth.uid() and r.mechanic_id = reviews.mechanic_id
              and r.status = 'completed'));

-- payments: written only by complete_request
create policy "parties read payments" on public.payments for select to authenticated
  using (client_id = auth.uid() or mechanic_id = auth.uid() or is_admin());

-- ============================================================ RPCs

-- Approved mechanics near a point, nearest first.
create or replace function public.nearby_mechanics(
  p_lat double precision, p_lng double precision, p_radius_km double precision default 30)
returns table (
  id uuid, name text, shop_name text, profile_image text, address text, phone text,
  skills text[], experience_years int, offers_cargo boolean, is_available boolean,
  rating numeric, total_reviews int, latitude double precision, longitude double precision,
  distance_km double precision, is_online boolean, last_seen timestamptz)
language sql stable security invoker set search_path = public, extensions as $$
  select p.id, p.name, p.shop_name, p.profile_image, p.address, p.phone,
         p.skills, p.experience_years, p.offers_cargo, p.is_available,
         p.rating, p.total_reviews, p.latitude, p.longitude,
         st_distance(p.shop_location, st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography) / 1000,
         coalesce(p.last_seen > now() - interval '10 minutes', false),
         p.last_seen
  from profiles p
  where p.user_type = 'mechanic' and p.approval_status = 'approved'
    and st_dwithin(p.shop_location, st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography,
                   p_radius_km * 1000)
  order by 15;
$$;

-- Jobs a mechanic can take: open requests near their shop + direct requests to them.
create or replace function public.nearby_requests(p_radius_km double precision default 30)
returns setof public.service_requests
language sql stable security invoker set search_path = public, extensions as $$
  select r.* from service_requests r, profiles me
  where me.id = auth.uid() and me.user_type = 'mechanic'
    and me.approval_status = 'approved' and me.is_available
    and r.status = 'pending' and r.mechanic_id is null
    and (r.target_mechanic_id = me.id
         or (r.target_mechanic_id is null
             and st_dwithin(r.location, me.shop_location, p_radius_km * 1000)))
  order by r.created_at desc;
$$;

-- Who to notify for a new request, nearest shop first (used in Phase 6).
create or replace function public.nearby_mechanics_for_request(p_request_id uuid)
returns table (mechanic_id uuid, distance_km double precision)
language sql stable security definer set search_path = public, extensions as $$
  select p.id, st_distance(p.shop_location, r.location) / 1000
  from service_requests r
  join profiles p on p.user_type = 'mechanic' and p.approval_status = 'approved' and p.is_available
  where r.id = p_request_id
    and (r.client_id = auth.uid() or is_admin())
    and (p.id = r.target_mechanic_id
         or (r.target_mechanic_id is null
             and st_dwithin(p.shop_location, r.location, least(p.max_distance_km, 30) * 1000)))
  order by 2;
$$;

-- First come, first served: true if this mechanic got the job.
create or replace function public.accept_request(p_request_id uuid, p_estimated_cost numeric default null)
returns boolean
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not is_approved_mechanic() then raise exception 'only approved mechanics can accept jobs'; end if;
  update service_requests set
    mechanic_id = auth.uid(), status = 'accepted', accepted_at = now(),
    estimated_cost = coalesce(p_estimated_cost, estimated_cost)
  where id = p_request_id and status = 'pending' and mechanic_id is null
    and (target_mechanic_id is null or target_mechanic_id = auth.uid());
  get diagnostics n = row_count;
  return n = 1;
end $$;

-- Assigned mechanic finishes the job: status, payment and totals in one go.
create or replace function public.complete_request(
  p_request_id uuid, p_final_cost numeric, p_payment_method text default 'cash')
returns void
language plpgsql security definer set search_path = public as $$
declare r service_requests;
begin
  select * into r from service_requests where id = p_request_id for update;
  if r.id is null or r.mechanic_id is distinct from auth.uid() then
    raise exception 'not your job';
  end if;
  if r.status not in ('accepted','on_the_way','arrived','in_progress') then
    raise exception 'job is %', r.status;
  end if;
  if p_final_cost is null or p_final_cost < 0 then raise exception 'invalid final cost'; end if;

  update service_requests set status = 'completed', completed_at = now(), final_cost = p_final_cost
  where id = r.id;
  if p_final_cost > 0 then
    insert into payments (service_request_id, client_id, mechanic_id, amount, payment_method)
    values (r.id, r.client_id, r.mechanic_id, p_final_cost, p_payment_method);
    update profiles set total_spent = total_spent + p_final_cost where id = r.client_id;
    update profiles set total_earnings = total_earnings + p_final_cost where id = r.mechanic_id;
  end if;
end $$;

-- Admin approves or rejects a mechanic.
create or replace function public.set_mechanic_approval(p_mechanic_id uuid, p_status text)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'admins only'; end if;
  if p_status not in ('pending','approved','rejected') then raise exception 'invalid status'; end if;
  update profiles set approval_status = p_status,
    approved_by = case when p_status = 'approved' then auth.uid() end,
    approved_at = case when p_status = 'approved' then now() end
  where id = p_mechanic_id and user_type = 'mechanic';
  if not found then raise exception 'mechanic not found'; end if;
end $$;

-- The chat between me and another user (reused, like the Firebase app).
create or replace function public.get_or_create_chat(p_other_user_id uuid, p_service_request_id uuid default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare v_chat uuid;
begin
  if auth.uid() is null or p_other_user_id = auth.uid()
     or not exists (select 1 from profiles where id = p_other_user_id) then
    raise exception 'invalid chat partner';
  end if;
  select a.chat_id into v_chat
  from chat_participants a join chat_participants b on b.chat_id = a.chat_id
  where a.user_id = auth.uid() and b.user_id = p_other_user_id
  limit 1;
  if v_chat is null then
    insert into chats (service_request_id) values (p_service_request_id) returning id into v_chat;
    insert into chat_participants values (v_chat, auth.uid()), (v_chat, p_other_user_id);
  elsif p_service_request_id is not null then
    update chats set service_request_id = p_service_request_id where id = v_chat;
  end if;
  return v_chat;
end $$;

-- Only signed-in users may call anything.
do $$
declare f text;
begin
  for f in select p.oid::regprocedure::text from pg_proc p
           where p.pronamespace = 'public'::regnamespace loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated, service_role', f);
  end loop;
end $$;
revoke all on all tables in schema public from anon;

-- ============================================================ realtime

alter publication supabase_realtime add table
  public.profiles, public.service_requests, public.fares,
  public.chats, public.messages, public.payments;

-- ============================================================ storage

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('mechaline', 'mechaline', false, 10485760, array['image/*','audio/*'])
on conflict (id) do nothing;

-- Paths: profile_images/{userId}/…, service_requests/{requestId}/…,
--        chat_images/{chatId}/…, chat_voices/{chatId}/…
-- Subqueries run as the caller, so service_requests RLS decides who sees request photos.
create policy "mechaline read" on storage.objects for select to authenticated using (
  bucket_id = 'mechaline' and (
    (storage.foldername(name))[1] = 'profile_images'
    or ((storage.foldername(name))[1] = 'service_requests'
        and exists (select 1 from public.service_requests r
                    where r.id::text = (storage.foldername(name))[2]))
    or ((storage.foldername(name))[1] in ('chat_images','chat_voices')
        and exists (select 1 from public.chat_participants cp
                    where cp.chat_id::text = (storage.foldername(name))[2] and cp.user_id = auth.uid()))));

create policy "mechaline upload" on storage.objects for insert to authenticated with check (
  bucket_id = 'mechaline' and (
    ((storage.foldername(name))[1] = 'profile_images'
     and (storage.foldername(name))[2] = auth.uid()::text)
    or ((storage.foldername(name))[1] = 'service_requests'
        and exists (select 1 from public.service_requests r
                    where r.id::text = (storage.foldername(name))[2] and r.client_id = auth.uid()))
    or ((storage.foldername(name))[1] in ('chat_images','chat_voices')
        and exists (select 1 from public.chat_participants cp
                    where cp.chat_id::text = (storage.foldername(name))[2] and cp.user_id = auth.uid()))));

create policy "mechaline replace own profile image" on storage.objects for update to authenticated
  using (bucket_id = 'mechaline' and (storage.foldername(name))[1] = 'profile_images'
         and (storage.foldername(name))[2] = auth.uid()::text);
create policy "mechaline delete own profile image" on storage.objects for delete to authenticated
  using (bucket_id = 'mechaline' and (storage.foldername(name))[1] = 'profile_images'
         and (storage.foldername(name))[2] = auth.uid()::text);
