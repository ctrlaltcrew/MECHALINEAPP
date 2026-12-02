-- Phase 2 security gate. Paste into Supabase → SQL Editor → Run.
-- Creates throwaway users, tries every forbidden action, then ROLLS BACK (nothing is saved).
-- Success = the last result says ALL CHECKS PASSED. Any failure stops with "FAIL: ...".

begin;

-- ---------------------------------------------------------------- fixtures (as postgres)
insert into auth.users (id, email, aud, role) values
  ('00000000-0000-0000-0000-0000000000a1', 'test-a@example.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000000b1', 'test-b@example.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000000c1', 'test-m1@example.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000000c2', 'test-m2@example.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000000c3', 'test-m3@example.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000000d1', 'test-admin@example.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000000e1', 'test-new@example.test', 'authenticated', 'authenticated');

-- A, B clients; M1, M2 approved mechanics in Lahore; M3 pending; admin.
insert into public.profiles (id, user_type, name, approval_status, latitude, longitude) values
  ('00000000-0000-0000-0000-0000000000a1', 'client',   'Client A', 'approved', null, null),
  ('00000000-0000-0000-0000-0000000000b1', 'client',   'Client B', 'approved', null, null),
  ('00000000-0000-0000-0000-0000000000c1', 'mechanic', 'Mech 1',   'approved', 31.5204, 74.3587),
  ('00000000-0000-0000-0000-0000000000c2', 'mechanic', 'Mech 2',   'approved', 31.5300, 74.3500),
  ('00000000-0000-0000-0000-0000000000c3', 'mechanic', 'Mech 3',   'pending',  31.5204, 74.3587),
  ('00000000-0000-0000-0000-0000000000d1', 'admin',    'Admin',    'approved', null, null);

insert into public.service_requests (id, client_id, title, latitude, longitude) values
  ('00000000-0000-0000-0000-00000000f001', '00000000-0000-0000-0000-0000000000a1', 'Open job', 31.52, 74.36);
insert into public.service_requests (id, client_id, title, latitude, longitude, target_mechanic_id) values
  ('00000000-0000-0000-0000-00000000f002', '00000000-0000-0000-0000-0000000000a1', 'Direct to M2', 31.52, 74.36,
   '00000000-0000-0000-0000-0000000000c2');

insert into public.chats (id) values ('00000000-0000-0000-0000-00000000c4a7');
insert into public.chat_participants values
  ('00000000-0000-0000-0000-00000000c4a7', '00000000-0000-0000-0000-0000000000a1'),
  ('00000000-0000-0000-0000-00000000c4a7', '00000000-0000-0000-0000-0000000000c1');
insert into public.messages (chat_id, sender_id, message) values
  ('00000000-0000-0000-0000-00000000c4a7', '00000000-0000-0000-0000-0000000000a1', 'private hello');

insert into storage.objects (bucket_id, name) values
  ('mechaline', 'chat_images/00000000-0000-0000-0000-00000000c4a7/x.jpg'),
  ('mechaline', 'cnic/00000000-0000-0000-0000-0000000000c3/front.jpg');
update public.profiles set is_available = false where id = '00000000-0000-0000-0000-0000000000c3';

-- ---------------------------------------------------------------- signed out
set local role anon;
do $$ declare ok boolean := false; begin
  begin perform 1 from public.profiles; exception when others then ok := true; end;
  if not ok and exists (select 1 from public.profiles) then raise exception 'FAIL: signed-out user read profiles'; end if;
  ok := false;
  begin perform 1 from storage.objects where bucket_id = 'mechaline'; exception when others then ok := true; end;
  if not ok and exists (select 1 from storage.objects where bucket_id = 'mechaline') then
    raise exception 'FAIL: signed-out user listed bucket files'; end if;
end $$;
reset role;

-- ---------------------------------------------------------------- M3 (pending mechanic)
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c3","role":"authenticated"}', true);
set local role authenticated;
do $$ declare ok boolean := false; begin
  begin update public.profiles set approval_status = 'approved' where id = auth.uid();
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: mechanic approved themselves'; end if;

  ok := false;
  begin perform public.set_mechanic_approval(auth.uid(), 'approved'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: non-admin called set_mechanic_approval'; end if;

  ok := false;
  begin update public.profile_private set total_earnings = 999999 where id = auth.uid(); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: user edited own earnings'; end if;

  if exists (select 1 from public.service_requests) then raise exception 'FAIL: pending mechanic sees jobs'; end if;

  ok := false;
  begin perform public.accept_request('00000000-0000-0000-0000-00000000f001'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: pending mechanic accepted a job'; end if;

  -- normal profile edits still work
  update public.profiles set bio = 'hello' where id = auth.uid();
end $$;

-- ---------------------------------------------------------------- new user signing up
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}', true);
do $$ declare ok boolean := false; begin
  begin insert into public.profiles (id, user_type) values (auth.uid(), 'admin'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: user signed up as admin'; end if;

  insert into public.profiles (id, user_type, approval_status) values (auth.uid(), 'mechanic', 'approved');
  if (select approval_status from public.profiles where id = auth.uid()) <> 'pending' then
    raise exception 'FAIL: new mechanic was not pending'; end if;

  ok := false;
  begin insert into public.profiles (id, user_type) values ('00000000-0000-0000-0000-0000000000b1', 'client');
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: created a profile for someone else'; end if;
end $$;

-- ---------------------------------------------------------------- B (other client)
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
do $$ declare ok boolean := false; begin
  if exists (select 1 from public.messages) or exists (select 1 from public.chats) then
    raise exception 'FAIL: B read A''s chat'; end if;
  if exists (select 1 from storage.objects where bucket_id = 'mechaline') then
    raise exception 'FAIL: B read A''s chat files'; end if;
  begin insert into public.messages (chat_id, sender_id, message)
        values ('00000000-0000-0000-0000-00000000c4a7', auth.uid(), 'intruder');
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: B wrote into A''s chat'; end if;
  if exists (select 1 from public.service_requests) then raise exception 'FAIL: B sees A''s requests'; end if;
  if exists (select 1 from public.profile_private where id <> auth.uid()) then raise exception 'FAIL: B read private data'; end if;
  if exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-0000000000a1') then
    raise exception 'FAIL: B read client A''s profile'; end if;
  if exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-0000000000c3') then
    raise exception 'FAIL: B read a pending mechanic''s profile'; end if;
  if not exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-0000000000c1') then
    raise exception 'FAIL: B cannot see an approved mechanic'; end if;
  ok := false;
  begin perform public.get_or_create_chat('00000000-0000-0000-0000-0000000000a1'); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: B opened a chat with a stranger'; end if;
  perform public.get_or_create_chat('00000000-0000-0000-0000-0000000000c1');
  delete from public.chats;
  if not exists (select 1 from public.chats) then raise exception 'FAIL: a member deleted a chat for both sides'; end if;
  ok := false;
  begin insert into public.service_requests (client_id, title, mechanic_id, status)
        values (auth.uid(), 'x', '00000000-0000-0000-0000-0000000000c1', 'chat');
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: client assigned a mechanic on insert'; end if;
end $$;

-- ---------------------------------------------------------------- M1 / M2: first come, first served
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
do $$ declare ok boolean := false; begin
  begin insert into public.service_requests (client_id, title, latitude, longitude)
        values (auth.uid(), 'my own job', 31.52, 74.36); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: mechanic created a request for themselves'; end if;
  if not exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-0000000000a1') then
    raise exception 'FAIL: mechanic cannot see the client of an open job'; end if;
  if (select count(*) from public.nearby_requests()) <> 1 then
    raise exception 'FAIL: M1 should see exactly the 1 open nearby job'; end if;
  if exists (select 1 from public.service_requests where id = '00000000-0000-0000-0000-00000000f002') then
    raise exception 'FAIL: M1 sees M2''s direct request'; end if;
  if public.accept_request('00000000-0000-0000-0000-00000000f002') then
    raise exception 'FAIL: M1 accepted M2''s direct request'; end if;
  if not public.accept_request('00000000-0000-0000-0000-00000000f001', 1200) then
    raise exception 'FAIL: M1 could not accept open job'; end if;
end $$;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c2","role":"authenticated"}', true);
do $$ begin
  if public.accept_request('00000000-0000-0000-0000-00000000f001') then
    raise exception 'FAIL: M2 took a job M1 already had'; end if;
  if not exists (select 1 from public.service_requests where id = '00000000-0000-0000-0000-00000000f002') then
    raise exception 'FAIL: M2 cannot see own direct request'; end if;
end $$;

-- ---------------------------------------------------------------- fare between A and M1
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
insert into public.fares (service_request_id, client_id, mechanic_id, amount)
values ('00000000-0000-0000-0000-00000000f001', '00000000-0000-0000-0000-0000000000a1',
        '00000000-0000-0000-0000-0000000000c1', 1000);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$ declare ok boolean := false; begin
  update public.fares set client_confirmed = true where service_request_id = '00000000-0000-0000-0000-00000000f001';
  if (select confirmed_at from public.fares) is null then raise exception 'FAIL: fare not confirmed by both'; end if;

  update public.fares set amount = 800 where service_request_id = '00000000-0000-0000-0000-00000000f001';
  if (select mechanic_confirmed from public.fares) then
    raise exception 'FAIL: changing the amount kept the mechanic''s confirmation'; end if;
  if not (select client_confirmed from public.fares) then
    raise exception 'FAIL: a counter-offer did not confirm for the side that made it'; end if;

  begin update public.fares set amount = 1000001; exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: fare above the maximum'; end if;
  ok := false;

  begin update public.fares set mechanic_confirmed = true; exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: client confirmed for the mechanic'; end if;

  ok := false;
  begin update public.service_requests set mechanic_id = auth.uid() where id = '00000000-0000-0000-0000-00000000f001';
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: client reassigned the mechanic'; end if;

  ok := false;
  begin update public.service_requests set status = 'completed' where id = '00000000-0000-0000-0000-00000000f001';
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: client completed the job'; end if;

  ok := false;
  begin insert into public.payments (client_id, amount) values (auth.uid(), 1); exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: client inserted a payment'; end if;

  ok := false;
  begin insert into public.reviews (service_request_id, client_id, mechanic_id, rating)
        values ('00000000-0000-0000-0000-00000000f001', auth.uid(), '00000000-0000-0000-0000-0000000000c1', 5);
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: reviewed a job that is not completed'; end if;
end $$;

-- ---------------------------------------------------------------- no cancelling once the mechanic is there
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
update public.service_requests set status = 'arrived' where id = '00000000-0000-0000-0000-00000000f001';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$ declare ok boolean := false; begin
  begin update public.service_requests set status = 'cancelled' where id = '00000000-0000-0000-0000-00000000f001';
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: client cancelled after the mechanic arrived'; end if;
end $$;

-- ---------------------------------------------------------------- M1 completes
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
do $$ declare ok boolean := false; begin
  update public.service_requests set status = 'in_progress' where id = '00000000-0000-0000-0000-00000000f001';
  begin update public.service_requests set status = 'completed' where id = '00000000-0000-0000-0000-00000000f001';
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: mechanic completed without complete_request'; end if;
  perform public.complete_request('00000000-0000-0000-0000-00000000f001', 1500);
  if (select total_earnings from public.profile_private where id = auth.uid()) <> 1500 then
    raise exception 'FAIL: earnings not updated'; end if;
end $$;

-- ---------------------------------------------------------------- A reviews, payment visibility
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$ declare ok boolean := false; begin
  if (select count(*) from public.payments) <> 1 then raise exception 'FAIL: client cannot see own payment'; end if;
  if (select total_spent from public.profile_private where id = auth.uid()) <> 1500 then raise exception 'FAIL: total_spent not updated'; end if;
  insert into public.reviews (service_request_id, client_id, mechanic_id, rating, comment)
  values ('00000000-0000-0000-0000-00000000f001', auth.uid(), '00000000-0000-0000-0000-0000000000c1', 4, 'good');
  if (select rating from public.profiles where id = '00000000-0000-0000-0000-0000000000c1') <> 4 then
    raise exception 'FAIL: mechanic rating not updated'; end if;
  if not (select reviewed from public.service_requests where id = '00000000-0000-0000-0000-00000000f001') then
    raise exception 'FAIL: request not marked reviewed'; end if;
  begin insert into public.reviews (service_request_id, client_id, mechanic_id, rating)
        values ('00000000-0000-0000-0000-00000000f001', auth.uid(), '00000000-0000-0000-0000-0000000000c1', 5);
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL: reviewed the same job twice'; end if;
end $$;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
do $$ begin
  if exists (select 1 from public.payments) then raise exception 'FAIL: B sees A''s payment'; end if;
end $$;

-- ---------------------------------------------------------------- admin approves M3
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d1","role":"authenticated"}', true);
select public.set_mechanic_approval('00000000-0000-0000-0000-0000000000c3', 'approved');
do $$ begin
  if (select approval_status from public.profiles where id = '00000000-0000-0000-0000-0000000000c3') <> 'approved' then
    raise exception 'FAIL: admin could not approve'; end if;
  if not (select is_available from public.profiles where id = '00000000-0000-0000-0000-0000000000c3') then
    raise exception 'FAIL: approval did not make the mechanic available'; end if;
  if not exists (select 1 from storage.objects where name like 'cnic/%') then raise exception 'FAIL: admin cannot see CNIC photos'; end if;
end $$;

reset role;
select 'ALL CHECKS PASSED' as result;
rollback;
