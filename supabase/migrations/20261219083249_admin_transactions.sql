-- Preserve the recorded DP when the cashier clears the outstanding balance.
alter table public.bookings add column completed_at timestamptz;
do $$
declare balance_check name;
begin
  select conname into strict balance_check from pg_constraint
  where conrelid = 'public.bookings'::regclass and contype = 'c'
    and pg_get_constraintdef(oid) like '%remaining_balance%';
  execute format('alter table public.bookings drop constraint %I', balance_check);
end $$;
update public.bookings set remaining_balance = 0 where status='completed';
alter table public.bookings add constraint bookings_balance_valid check (
  total_price >= 0 and dp_amount between 0 and total_price
  and remaining_balance = case when status='completed' then 0 else total_price-dp_amount end
);

create function binamuda_private.review_booking(p_id uuid, p_action text, p_code text)
returns text language plpgsql security definer set search_path = '' as $$
declare b public.bookings%rowtype;
begin
  if auth.uid() is null or not binamuda_private.is_admin() then
    raise exception 'admin_required' using errcode='42501';
  end if;
  select * into b from public.bookings where id=p_id for update;
  if not found then raise exception 'booking_missing'; end if;

  case p_action
    when 'dp_paid' then
      if b.status <> 'pending_dp' then raise exception 'status_changed'; end if;
      if not exists (select 1 from storage.objects where bucket_id='payment_proofs'
                     and name=b.payment_proof_url) then raise exception 'proof_missing'; end if;
    when 'cancelled' then
      if b.status <> 'pending_dp' then raise exception 'status_changed'; end if;
    when 'checked_in' then
      if b.status <> 'dp_paid' then raise exception 'status_changed'; end if;
      if b.booking_date <> timezone('Asia/Jakarta',clock_timestamp())::date then
        raise exception 'wrong_day';
      end if;
      if trim(p_code) is distinct from b.booking_code then raise exception 'wrong_code'; end if;
    when 'completed' then
      if b.status <> 'checked_in' then raise exception 'status_changed'; end if;
    else raise exception 'invalid_action';
  end case;

  update public.bookings set status=p_action,
    remaining_balance=case when p_action='completed' then 0 else remaining_balance end,
    completed_at=case when p_action='completed' then clock_timestamp() end
  where id=p_id;
  return p_action;
end;
$$;
create function public.review_booking(p_id uuid, p_action text, p_code text default null)
returns text language sql security invoker set search_path = '' as $$
  select binamuda_private.review_booking(p_id,p_action,p_code);
$$;
revoke execute on function public.review_booking(uuid,text,text),
  binamuda_private.review_booking(uuid,text,text) from public, anon;
grant execute on function public.review_booking(uuid,text,text),
  binamuda_private.review_booking(uuid,text,text) to authenticated;
