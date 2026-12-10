-- Demo accounts for Google Play reviewers, who may be anywhere in the world.
-- A demo client sees and reaches only demo mechanics, at any distance; real
-- users never see demo mechanics, and demo requests never reach real mechanics.
create table public.demo_accounts (id uuid primary key references public.profiles on delete cascade);
alter table public.demo_accounts enable row level security; -- no policies: only SQL/admin writes

create or replace function public.is_demo(p_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from demo_accounts where id = p_id);
$$;
revoke all on function public.is_demo(uuid) from public, anon;
grant execute on function public.is_demo(uuid) to authenticated;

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
    and case when is_demo(auth.uid()) then is_demo(p.id)
             else not is_demo(p.id)
                  and st_dwithin(p.shop_location, st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography,
                                 p_radius_km * 1000) end
  order by 15;
$$;

create or replace function public.nearby_requests(p_radius_km double precision default 30)
returns setof public.service_requests
language sql stable security invoker set search_path = public, extensions as $$
  select r.* from service_requests r, profiles me
  where me.id = auth.uid() and me.user_type = 'mechanic'
    and me.approval_status = 'approved' and me.is_available
    and r.status = 'pending' and r.mechanic_id is null
    and (r.target_mechanic_id = me.id
         or (r.target_mechanic_id is null
             and case when is_demo(me.id) then is_demo(r.client_id)
                      else not is_demo(r.client_id)
                           and st_dwithin(r.location, me.shop_location, p_radius_km * 1000) end))
  order by r.created_at desc;
$$;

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
             and case when is_demo(r.client_id) then is_demo(p.id)
                      else not is_demo(p.id)
                           and st_dwithin(p.shop_location, r.location, least(p.max_distance_km, 30) * 1000) end))
  order by 2;
$$;

-- The two Play review accounts (created 2026-12-11); the mechanic is approved for review.
insert into public.demo_accounts (id) values
  ('e8b593cb-0b63-4ffe-b804-3b735992d256'),  -- demo.client@mechaline.pk
  ('c1b00d2d-35fa-47ac-88ff-b81504ce0a40');  -- demomechanic@mechaline.pk
update public.profiles set approval_status = 'approved', approved_at = now(), is_available = true
 where id = 'c1b00d2d-35fa-47ac-88ff-b81504ce0a40';
