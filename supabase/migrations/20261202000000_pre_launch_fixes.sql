-- Fixes from the pre-production test run (BUG numbers are in TEST_PLAN.md).
set search_path = public, extensions;

-- ============================================================ BUG-39: private fields
-- Email and money totals move to profile_private (owner and admins only).
alter table public.profile_private
  add column email text,
  add column total_spent numeric not null default 0,
  add column total_earnings numeric not null default 0;

insert into public.profile_private (id, email, total_spent, total_earnings)
select id, email, total_spent, total_earnings from public.profiles
on conflict (id) do update set
  email = excluded.email, total_spent = excluded.total_spent, total_earnings = excluded.total_earnings;

-- Every profile has a private row; the email comes from the account itself.
create or replace function public.create_profile_private() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profile_private (id, email)
  values (new.id, (select email from auth.users where id = new.id))
  on conflict (id) do nothing;
  return null;
end $$;
create trigger create_profile_private after insert on public.profiles
  for each row execute function public.create_profile_private();

create or replace function public.guard_profile_private() returns trigger
language plpgsql set search_path = public as $$
begin
  if current_user <> 'authenticated' or is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    new.email := auth.jwt() ->> 'email'; new.total_spent := 0; new.total_earnings := 0;
  elsif new.email is distinct from old.email
     or new.total_spent is distinct from old.total_spent
     or new.total_earnings is distinct from old.total_earnings then
    raise exception 'these profile fields can only be changed by the server';
  end if;
  return new;
end $$;
create trigger guard_profile_private before insert or update on public.profile_private
  for each row execute function public.guard_profile_private();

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
    new.rating := 0; new.total_reviews := 0;
  elsif new.user_type is distinct from old.user_type
     or new.approval_status is distinct from old.approval_status
     or new.approved_by is distinct from old.approved_by
     or new.approved_at is distinct from old.approved_at
     or new.firebase_uid is distinct from old.firebase_uid
     or new.rating is distinct from old.rating
     or new.total_reviews is distinct from old.total_reviews then
    raise exception 'these profile fields can only be changed by an admin';
  end if;
  return new;
end $$;

alter table public.profiles drop column email, drop column total_spent, drop column total_earnings;

-- Other people's rows: approved mechanics (public shops), people I share a chat or
-- job with, and, for approved mechanics, clients who have an open request.
create or replace function public.can_see_profile(p_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p_id = auth.uid() or is_admin()
    or exists (select 1 from profiles
               where id = p_id and user_type = 'mechanic' and approval_status = 'approved')
    or exists (select 1 from chat_participants a join chat_participants b using (chat_id)
               where a.user_id = auth.uid() and b.user_id = p_id)
    or exists (select 1 from service_requests r
               where auth.uid() in (r.client_id, r.mechanic_id, r.target_mechanic_id)
                 and p_id in (r.client_id, r.mechanic_id, r.target_mechanic_id))
    or (is_approved_mechanic() and exists (
          select 1 from service_requests r
          where r.client_id = p_id and r.status = 'pending'
            and r.mechanic_id is null and r.target_mechanic_id is null));
$$;
drop policy "read profiles" on public.profiles;
create policy "read profiles" on public.profiles for select to authenticated
  using (id = auth.uid() or can_see_profile(id));

-- Opening a chat must not be a way around the rule above.
create or replace function public.get_or_create_chat(p_other_user_id uuid, p_service_request_id uuid default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare v_chat uuid;
begin
  if auth.uid() is null or p_other_user_id = auth.uid()
     or not exists (select 1 from profiles where id = p_other_user_id)
     or not can_see_profile(p_other_user_id) then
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

-- ============================================================ BUG-66: no self-dealing
alter table public.service_requests add constraint client_is_not_mechanic
  check (client_id is distinct from mechanic_id and client_id is distinct from target_mechanic_id);

create or replace function public.is_client() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and user_type = 'client');
$$;

drop policy "client creates request" on public.service_requests;
create policy "client creates request" on public.service_requests for insert to authenticated
  with check (
    client_id = auth.uid() and is_client() and status = 'pending'
    and mechanic_id is null and final_cost is null and not reviewed);

-- ============================================================ BUG-31: when a client may cancel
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
      if new.status <> 'cancelled' or old.status not in ('pending','accepted','on_the_way') then
        raise exception 'the request can not be cancelled any more';
      end if;
    elsif auth.uid() = old.mechanic_id then
      if new.status not in ('accepted','on_the_way','arrived','in_progress')
         or old.status not in ('accepted','on_the_way','arrived','in_progress') then
        raise exception 'use complete_request to finish a job';
      end if;
    end if;
  end if;
  return new;
end $$;

-- ============================================================ BUG-28, 45, 62: fares
-- Naming a price means agreeing to it. Whole rupees, with a sane maximum.
alter table public.fares add constraint amount_max check (amount <= 1000000) not valid;

create or replace function public.guard_fare() returns trigger
language plpgsql set search_path = public as $$
begin
  if current_user = 'authenticated' and not is_admin() then
    new.amount := round(new.amount);
    if tg_op = 'INSERT' then
      new.client_confirmed := auth.uid() = new.client_id;
      new.mechanic_confirmed := auth.uid() = new.mechanic_id;
    elsif auth.uid() = old.client_id then
      if new.mechanic_confirmed and not old.mechanic_confirmed then
        raise exception 'only the mechanic can confirm for the mechanic';
      end if;
      if new.amount is distinct from old.amount then
        new.mechanic_confirmed := false; new.client_confirmed := true;
      end if;
    elsif auth.uid() = old.mechanic_id then
      if new.client_confirmed and not old.client_confirmed then
        raise exception 'only the client can confirm for the client';
      end if;
      if new.amount is distinct from old.amount then
        new.client_confirmed := false; new.mechanic_confirmed := true;
      end if;
    end if;
  end if;
  new.confirmed_at := case when new.client_confirmed and new.mechanic_confirmed
    then coalesce(new.confirmed_at, now()) end;
  return new;
end $$;

create or replace function public.complete_request(
  p_request_id uuid, p_final_cost numeric, p_payment_method text default 'cash')
returns void
language plpgsql security definer set search_path = public as $$
declare r service_requests; v_cost numeric := round(p_final_cost);
begin
  select * into r from service_requests where id = p_request_id for update;
  if r.id is null or r.mechanic_id is distinct from auth.uid() then
    raise exception 'not your job';
  end if;
  if r.status not in ('accepted','on_the_way','arrived','in_progress') then
    raise exception 'job is %', r.status;
  end if;
  if v_cost is null or v_cost < 0 or v_cost > 1000000 then raise exception 'invalid final cost'; end if;

  update service_requests set status = 'completed', completed_at = now(), final_cost = v_cost
  where id = r.id;
  if v_cost > 0 then
    insert into payments (service_request_id, client_id, mechanic_id, amount, payment_method)
    values (r.id, r.client_id, r.mechanic_id, v_cost, p_payment_method);
    update profile_private set total_spent = total_spent + v_cost where id = r.client_id;
    update profile_private set total_earnings = total_earnings + v_cost where id = r.mechanic_id;
  end if;
end $$;

-- ============================================================ BUG-38: approval switches a mechanic on
create or replace function public.set_mechanic_approval(p_mechanic_id uuid, p_status text)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'admins only'; end if;
  if p_status not in ('pending','approved','rejected') then raise exception 'invalid status'; end if;
  update profiles set approval_status = p_status,
    is_available = case when p_status = 'approved' then true else is_available end,
    approved_by = case when p_status = 'approved' then auth.uid() end,
    approved_at = case when p_status = 'approved' then now() end
  where id = p_mechanic_id and user_type = 'mechanic';
  if not found then raise exception 'mechanic not found'; end if;
end $$;

-- ============================================================ BUG-67: chats are kept
drop policy "members delete chat" on public.chats;

-- ============================================================ BUG-68: CNIC photos
-- cnic/{userId}/front.jpg and back.jpg: only the owner and admins.
create policy "cnic read" on storage.objects for select to authenticated using (
  bucket_id = 'mechaline' and (storage.foldername(name))[1] = 'cnic'
  and ((storage.foldername(name))[2] = auth.uid()::text or public.is_admin()));
create policy "cnic upload" on storage.objects for insert to authenticated with check (
  bucket_id = 'mechaline' and (storage.foldername(name))[1] = 'cnic'
  and (storage.foldername(name))[2] = auth.uid()::text);
create policy "cnic replace" on storage.objects for update to authenticated using (
  bucket_id = 'mechaline' and (storage.foldername(name))[1] = 'cnic'
  and (storage.foldername(name))[2] = auth.uid()::text);

-- ============================================================ grants
do $$
declare f text;
begin
  foreach f in array array['can_see_profile(uuid)','is_client()','create_profile_private()','guard_profile_private()'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated, service_role', f);
  end loop;
end $$;
