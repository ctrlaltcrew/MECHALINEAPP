-- In-app account deletion (Google Play requires it for apps with sign-up).
-- The app first removes the user's own files, then calls delete_my_account().

-- Lets a user remove their own CNIC photos and their own requests' photos.
create policy "cnic delete own" on storage.objects for delete to authenticated using (
  bucket_id = 'mechaline' and (storage.foldername(name))[1] = 'cnic'
  and (storage.foldername(name))[2] = auth.uid()::text);
create policy "request photos delete own" on storage.objects for delete to authenticated using (
  bucket_id = 'mechaline' and (storage.foldername(name))[1] = 'service_requests'
  and exists (select 1 from public.service_requests r
              where r.id::text = (storage.foldername(name))[2] and r.client_id = auth.uid()));

-- Deletes the signed-in user, every job they were part of (with its fare, review
-- and payment rows), and the messages they sent. The other side's chat stays.
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  rated uuid[];
begin
  if me is null then raise exception 'not signed in'; end if;

  -- mechanics who lose a review from this person get their rating recounted
  select array_agg(distinct mechanic_id) into rated from reviews
   where client_id = me or service_request_id in
     (select id from service_requests where client_id = me or mechanic_id = me);

  delete from service_requests
   where client_id = me or mechanic_id = me or target_mechanic_id = me;
  delete from reviews  where client_id = me or mechanic_id = me;
  delete from fares    where client_id = me or mechanic_id = me;
  delete from payments where client_id = me or mechanic_id = me;
  update chats set last_message = null
   where id in (select chat_id from messages where sender_id = me);
  delete from messages where sender_id = me;
  update profiles set approved_by = null where approved_by = me;

  update profiles p set rating = coalesce(r.avg, 0), total_reviews = coalesce(r.cnt, 0)
    from (select m.id, avg(v.rating) avg, count(v.id) cnt
            from unnest(rated) m(id) left join reviews v on v.mechanic_id = m.id
           group by m.id) r
   where p.id = r.id and p.id <> me;

  -- profiles, profile_private, chat_participants and device_tokens follow by cascade
  delete from auth.users where id = me;
end $$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
