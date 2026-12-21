CREATE TABLE public.profiles (
  id UUID REFERENCES auth.users(id) ON DELETE CASCADE PRIMARY KEY,
  full_name TEXT NOT NULL,
  phone TEXT,
  role TEXT DEFAULT 'user' CHECK (role IN ('user', 'admin')),
  avatar_url TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. Tabel Courts
CREATE TABLE public.courts (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  type TEXT NOT NULL CHECK (type IN ('indoor', 'outdoor')),
  hourly_rate INT NOT NULL,
  peak_rate INT NOT NULL,
  lighting_fee_per_hour INT DEFAULT 0,
  location_note TEXT,
  model_3d_url TEXT,
  image_url TEXT,
  is_active BOOLEAN DEFAULT TRUE
);

-- 3. Tabel Addons
CREATE TABLE public.addons (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  price INT NOT NULL,
  stock INT DEFAULT 10
);

-- 4. Tabel Bookings
CREATE TABLE public.bookings (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  booking_code TEXT UNIQUE NOT NULL,
  user_id UUID REFERENCES public.profiles(id) NOT NULL,
  court_id UUID REFERENCES public.courts(id) NOT NULL,
  booking_date DATE NOT NULL,
  start_hour INT NOT NULL CHECK (start_hour BETWEEN 7 AND 21),
  end_hour INT NOT NULL CHECK (end_hour BETWEEN 8 AND 22),
  duration_hours INT NOT NULL CHECK (duration_hours >= 1),
  is_peak_time BOOLEAN DEFAULT FALSE,
  lighting_fee INT DEFAULT 0,
  weather_note TEXT,
  total_price INT NOT NULL,
  dp_amount INT NOT NULL,
  remaining_balance INT NOT NULL,
  payment_proof_url TEXT,
  status TEXT DEFAULT 'pending_dp' CHECK (
    status IN ('pending_dp', 'dp_paid', 'checked_in', 'completed', 'cancelled')
  ),
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 5. Tabel Booking Addons
CREATE TABLE public.booking_addons (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  booking_id UUID REFERENCES public.bookings(id) ON DELETE CASCADE,
  addon_id UUID REFERENCES public.addons(id),
  qty INT NOT NULL CHECK (qty >= 1),
  subtotal INT NOT NULL
);

-- 6. Tabel Court Blocks
CREATE TABLE public.court_blocks (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  court_id UUID REFERENCES public.courts(id) ON DELETE CASCADE,
  block_date DATE NOT NULL,
  start_hour INT NOT NULL,
  end_hour INT NOT NULL,
  reason TEXT NOT NULL,
  created_by UUID REFERENCES public.profiles(id)
);

-- SEED DATA AWAL
INSERT INTO public.courts (name, type, hourly_rate, peak_rate, lighting_fee_per_hour, location_note) VALUES
('Bina Muda Court A (Utama)', 'indoor', 80000, 110000, 20000, 'Area Utama Bina Muda - Lantai Standar & Tribun'),
('Bina Muda Court B (Outdoor)', 'outdoor', 50000, 70000, 15000, 'Area Terbuka - Cocok Latihan & 3x3 (Peringatan Cuaca Aktif)');

INSERT INTO public.addons (name, price, stock) VALUES
('Sewa Bola Basket (Molten GG7X)', 15000, 8),
('Rompi Tim (1 Set / 5 pcs)', 20000, 6),
('Papan Skor & Shot Clock', 25000, 2),
('Air Mineral Galon + Gelas', 25000, 10);

alter table public.profiles alter column role set not null;
alter table public.courts
  add check (hourly_rate >= 0 and peak_rate >= 0 and lighting_fee_per_hour >= 0);
alter table public.addons add check (price >= 0 and stock >= 0);
alter table public.bookings
  alter column status set not null,
  add check (end_hour = start_hour + duration_hours),
  add check (total_price >= 0 and dp_amount between 0 and total_price
    and remaining_balance = total_price - dp_amount),
  add check (payment_proof_url is null or payment_proof_url like (user_id::text || '/%'));
alter table public.booking_addons
  alter column booking_id set not null,
  alter column addon_id set not null,
  add unique (booking_id, addon_id),
  add check (subtotal >= 0);
alter table public.court_blocks
  alter column created_by set not null,
  add check (start_hour >= 7 and end_hour <= 22 and start_hour < end_hour);

create index bookings_owner_idx on public.bookings (user_id);
create index bookings_court_date_idx on public.bookings (court_id, booking_date);
create index booking_addons_addon_idx on public.booking_addons (addon_id);
create index court_blocks_court_date_idx on public.court_blocks (court_id, block_date);
create index court_blocks_creator_idx on public.court_blocks (created_by);

-- Private helpers are outside the schemas exposed by the Data API.
create schema binamuda_private;
revoke all on schema binamuda_private from public;
grant usage on schema binamuda_private to authenticated;

create function binamuda_private.create_profile()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''), 'Pemain'));
  return new;
end;
$$;
revoke execute on function binamuda_private.create_profile() from public, anon, authenticated;

create trigger binamuda_create_profile
after insert on auth.users
for each row execute function binamuda_private.create_profile();

insert into public.profiles (id, full_name)
select id, coalesce(nullif(btrim(raw_user_meta_data ->> 'full_name'), ''), 'Pemain')
from auth.users;

create function binamuda_private.is_admin()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.profiles where id = (select auth.uid()) and role = 'admin'
  );
$$;
revoke execute on function binamuda_private.is_admin() from public, anon, authenticated;
grant execute on function binamuda_private.is_admin() to authenticated;

create function binamuda_private.occupied_slots(p_court_id uuid, p_date date)
returns table (start_hour integer, end_hour integer)
language sql stable security definer set search_path = ''
as $$
  select b.start_hour, b.end_hour from public.bookings b
  where (select auth.uid()) is not null and b.court_id = p_court_id
    and b.booking_date = p_date and b.status <> 'cancelled'
  union
  select x.start_hour, x.end_hour from public.court_blocks x
  where (select auth.uid()) is not null and x.court_id = p_court_id and x.block_date = p_date;
$$;
revoke execute on function binamuda_private.occupied_slots(uuid, date) from public, anon, authenticated;
grant execute on function binamuda_private.occupied_slots(uuid, date) to authenticated;

create function public.occupied_slots(p_court_id uuid, p_date date)
returns table (start_hour integer, end_hour integer)
language sql stable security invoker set search_path = ''
as $$
  select * from binamuda_private.occupied_slots(p_court_id, p_date);
$$;
revoke execute on function public.occupied_slots(uuid, date) from public, anon, authenticated;
grant execute on function public.occupied_slots(uuid, date) to authenticated;

alter table public.profiles enable row level security;
alter table public.courts enable row level security;
alter table public.addons enable row level security;
alter table public.bookings enable row level security;
alter table public.booking_addons enable row level security;
alter table public.court_blocks enable row level security;

revoke all on public.profiles, public.courts, public.addons, public.bookings,
  public.booking_addons, public.court_blocks from public, anon, authenticated;
grant select on public.profiles, public.courts, public.addons, public.bookings,
  public.booking_addons, public.court_blocks to authenticated;
grant update (full_name, phone, avatar_url) on public.profiles to authenticated;
grant insert, update on public.courts, public.addons to authenticated;
grant select, update (role) on public.profiles to service_role;

create policy profiles_read on public.profiles for select to authenticated
using (id = (select auth.uid()) or (select binamuda_private.is_admin()));
create policy profiles_edit_self on public.profiles for update to authenticated
using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy courts_read on public.courts for select to authenticated
using (is_active or (select binamuda_private.is_admin()));
create policy courts_admin_insert on public.courts for insert to authenticated
with check ((select binamuda_private.is_admin()));
create policy courts_admin_update on public.courts for update to authenticated
using ((select binamuda_private.is_admin())) with check ((select binamuda_private.is_admin()));
create policy addons_read on public.addons for select to authenticated
using ((select auth.uid()) is not null);
create policy addons_admin_insert on public.addons for insert to authenticated
with check ((select binamuda_private.is_admin()));
create policy addons_admin_update on public.addons for update to authenticated
using ((select binamuda_private.is_admin())) with check ((select binamuda_private.is_admin()));

-- Transaction writes are reserved for the later booking and admin RPCs.
create policy bookings_read on public.bookings for select to authenticated
using (user_id = (select auth.uid()) or (select binamuda_private.is_admin()));
create policy booking_addons_read on public.booking_addons for select to authenticated
using (exists (select 1 from public.bookings b where b.id = booking_id));
create policy court_blocks_admin_read on public.court_blocks for select to authenticated
using ((select binamuda_private.is_admin()));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('models_3d', 'models_3d', true, 52428800, array['model/gltf-binary', 'application/octet-stream']),
  ('payment_proofs', 'payment_proofs', false, 10485760, array['image/jpeg', 'image/png', 'image/webp']);

create policy models_admin_insert on storage.objects for insert to authenticated
with check (bucket_id = 'models_3d' and (select binamuda_private.is_admin()));
create policy models_admin_read on storage.objects for select to authenticated
using (bucket_id = 'models_3d' and (select binamuda_private.is_admin()));
create policy models_admin_update on storage.objects for update to authenticated
using (bucket_id = 'models_3d' and (select binamuda_private.is_admin()))
with check (bucket_id = 'models_3d' and (select binamuda_private.is_admin()));
create policy models_admin_delete on storage.objects for delete to authenticated
using (bucket_id = 'models_3d' and (select binamuda_private.is_admin()));

create policy proofs_owner_insert on storage.objects for insert to authenticated
with check (bucket_id = 'payment_proofs'
  and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy proofs_owner_or_admin_read on storage.objects for select to authenticated
using (bucket_id = 'payment_proofs' and (
  (storage.foldername(name))[1] = (select auth.uid())::text
  or (select binamuda_private.is_admin())
));
create policy proofs_owner_delete_unattached on storage.objects for delete to authenticated
using (bucket_id = 'payment_proofs'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and not exists (
    select 1 from public.bookings b
    where b.user_id = (select auth.uid()) and b.payment_proof_url = name
  ));

alter publication supabase_realtime add table public.bookings;
