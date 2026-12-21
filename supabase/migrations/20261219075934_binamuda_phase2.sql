-- Hari libur nasional SKB 2026 dan 2027, tanpa cuti bersama.
create function public.holiday_dates(p_year integer) returns date[]
language sql immutable security invoker set search_path = '' as $$
  select case p_year
    when 2026 then '{2026-01-01,2026-01-16,2026-02-17,2026-03-19,2026-03-21,2026-03-22,2026-04-03,2026-04-05,2026-05-01,2026-05-14,2026-05-27,2026-05-31,2026-06-01,2026-06-16,2026-08-17,2026-08-25,2026-12-25}'::date[]
    when 2027 then '{2027-01-01,2027-01-05,2027-02-06,2027-03-08,2027-03-10,2027-03-11,2027-03-26,2027-03-28,2027-05-01,2027-05-06,2027-05-17,2027-05-20,2027-06-01,2027-06-06,2027-08-15,2027-08-17,2027-12-25,2027-12-26}'::date[]
    else '{}'::date[] end
$$;
revoke all on function public.holiday_dates(integer) from public, anon;
grant execute on function public.holiday_dates(integer) to authenticated;

-- One proof per submission. Retries return the original booking.
create unique index bookings_proof_idx on public.bookings(payment_proof_url)
where payment_proof_url is not null;

create function binamuda_private.reserve_slot(
  p_court_id uuid, p_date date, p_start integer, p_end integer,
  p_reason text, p_proof text, p_deposit integer, p_total integer,
  p_addons jsonb, p_weather text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  court public.courts%rowtype;
  existing public.bookings%rowtype;
  item record;
  result_id uuid;
  peak boolean;
  holidays date[];
  lighting integer;
  total integer;
  requested integer := 0;
begin
  if actor is null then raise exception 'login_required'; end if;
  if p_court_id is null or p_date is null or p_start is null or p_end is null
     or p_start < 7 or p_end > 22 or p_start >= p_end then
    raise exception 'invalid_slot';
  end if;
  if p_reason is not null and (not binamuda_private.is_admin() or trim(p_reason) = '') then
    raise exception 'admin_and_reason_required';
  end if;

  -- Both booking and club blocks serialize on exactly the same court/day.
  perform pg_advisory_xact_lock(hashtext(p_court_id::text), p_date - date '2000-01-01');
  if p_reason is null then
    if p_proof is null or split_part(p_proof,'/',1) <> actor::text then
      raise exception 'invalid_proof';
    end if;
    select * into existing from public.bookings where payment_proof_url = p_proof;
    if found then
      if existing.user_id = actor and existing.court_id = p_court_id
         and existing.booking_date = p_date and existing.start_hour = p_start
         and existing.end_hour = p_end and existing.dp_amount = p_deposit
         and existing.total_price = p_total and existing.status <> 'cancelled'
         and coalesce((select jsonb_object_agg(addon_id, qty) from public.booking_addons
                       where booking_id = existing.id), '{}'::jsonb) = p_addons then
        return existing.id;
      end if;
      raise exception 'proof_already_used';
    end if;
  end if;
  if p_date + make_time(p_start,0,0) <= timezone('Asia/Jakarta',clock_timestamp()) then
    raise exception 'slot_in_past';
  end if;
  select * into court from public.courts where id = p_court_id and is_active for share;
  if not found then raise exception 'court_unavailable'; end if;
  if exists (select 1 from binamuda_private.occupied_slots(p_court_id,p_date)
             where start_hour < p_end and end_hour > p_start) then
    raise exception 'slot_unavailable';
  end if;
  if p_reason is not null then
    insert into public.court_blocks(court_id,block_date,start_hour,end_hour,reason,created_by)
      values(p_court_id,p_date,p_start,p_end,trim(p_reason),actor) returning id into result_id;
    return result_id;
  end if;
  perform 1 from storage.objects where bucket_id='payment_proofs' and name=p_proof;
  if not found then raise exception 'proof_missing'; end if;
  holidays := public.holiday_dates(extract(year from p_date)::integer);
  peak := extract(isodow from p_date) >= 6;
  if not peak and cardinality(holidays) = 0 then raise exception 'calendar_unavailable'; end if;
  peak := peak or p_date = any(holidays);
  lighting := greatest(0,p_end-greatest(p_start,18))*coalesce(court.lighting_fee_per_hour,0);
  total := (case when peak then court.peak_rate else court.hourly_rate end)*(p_end-p_start)+lighting;
  if jsonb_typeof(p_addons) is distinct from 'object' then raise exception 'invalid_addons'; end if;
  -- Lock shared inventory in stable order before counting concurrent rentals per hour.
  for item in
    select a.*, (p_addons->>a.id::text)::integer as qty from public.addons a
    where p_addons ? a.id::text order by a.id for update
  loop
    requested := requested + 1;
    if item.qty is null or item.qty < 1 or jsonb_typeof(p_addons->item.id::text) <> 'number'
       or item.qty > coalesce(item.stock,0) then raise exception 'invalid_quantity'; end if;
    if exists (
      select h from generate_series(p_start,p_end-1) h
      join public.bookings b on b.booking_date=p_date and b.status <> 'cancelled'
        and b.start_hour <= h and b.end_hour > h
      join public.booking_addons ba on ba.booking_id=b.id and ba.addon_id=item.id
      group by h having sum(ba.qty)+item.qty > item.stock
    ) then raise exception 'insufficient_stock'; end if;
    total := total + item.price*item.qty;
  end loop;
  if requested <> (select count(*) from jsonb_object_keys(p_addons)) then
    raise exception 'unknown_addon';
  end if;
  if p_total is distinct from total then raise exception 'price_changed'; end if;
  if p_deposit is null or p_deposit < ceil(total/2.0) or p_deposit > total then
    raise exception 'invalid_deposit';
  end if;
  insert into public.bookings(booking_code,user_id,court_id,booking_date,start_hour,end_hour,
    duration_hours,is_peak_time,lighting_fee,weather_note,total_price,dp_amount,
    remaining_balance,payment_proof_url)
  values ('BM-'||gen_random_uuid(),actor,p_court_id,p_date,p_start,p_end,p_end-p_start,
    peak,lighting,left(p_weather,500),total,p_deposit,total-p_deposit,p_proof)
  returning id into result_id;
  insert into public.booking_addons(booking_id,addon_id,qty,subtotal)
    select result_id,a.id,x.value::integer,a.price*x.value::integer
    from jsonb_each_text(p_addons) x join public.addons a on a.id::text=x.key;
  return result_id;
end;
$$;

create function public.create_booking(
  p_court_id uuid,p_date date,p_start integer,p_end integer,p_proof text,
  p_deposit integer,p_total integer,p_addons jsonb,p_weather text
) returns uuid language sql security invoker set search_path = '' as $$
  select binamuda_private.reserve_slot(p_court_id,p_date,p_start,p_end,null,
    p_proof,p_deposit,p_total,p_addons,p_weather)
$$;
create function public.block_court(p_court_id uuid,p_date date,p_start integer,p_end integer,p_reason text)
returns uuid language sql security invoker set search_path = '' as $$
  select binamuda_private.reserve_slot(p_court_id,p_date,p_start,p_end,coalesce(p_reason,''),
    null,null,null,null,null)
$$;
revoke execute on function binamuda_private.reserve_slot(uuid,date,int,int,text,text,int,int,jsonb,text),
  public.create_booking(uuid,date,int,int,text,int,int,jsonb,text),
  public.block_court(uuid,date,int,int,text) from public, anon;
grant execute on function binamuda_private.reserve_slot(uuid,date,int,int,text,text,int,int,jsonb,text),
  public.create_booking(uuid,date,int,int,text,int,int,jsonb,text),
  public.block_court(uuid,date,int,int,text) to authenticated;
