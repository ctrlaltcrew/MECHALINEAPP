-- Mechanic price list shown on their workshop page: [{"service": "Oil change", "price": 1500}, ...]
alter table public.profiles add column price_list jsonb not null default '[]'::jsonb
  check (jsonb_typeof(price_list) = 'array' and jsonb_array_length(price_list) <= 30);
