-- The import script may keep a row's real updated_at (BUG-67: imported chats
-- looked as if they were used on the day of the import). Everyone else gets now().
create or replace function public.set_updated_at() returns trigger
language plpgsql set search_path = public as $$
begin
  if current_user = 'service_role' and new.updated_at is distinct from old.updated_at then
    return new;
  end if;
  new.updated_at := now();
  return new;
end $$;
