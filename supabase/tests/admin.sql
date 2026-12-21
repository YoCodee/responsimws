-- Disposable database after phase2.sql. Keep live bookings untouched.
begin;
insert into bookings (booking_code,user_id,court_id,booking_date,start_hour,end_hour,
 duration_hours,total_price,dp_amount,remaining_balance,payment_proof_url)
select 'TEST-'||h,'10000000-0000-4000-8000-000000000001',id,
 timezone('Asia/Jakarta',now())::date,h,h+1,1,80000,40000,40000,
 '10000000-0000-4000-8000-000000000001/'||h
from courts cross join generate_series(7,8) h where type='indoor';
insert into storage.objects select 'payment_proofs',payment_proof_url from bookings where booking_code='TEST-7';
set local role authenticated;
do $$
declare a uuid; b uuid;
begin
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  select id into strict a from bookings where booking_code='TEST-7';
  select id into strict b from bookings where booking_code='TEST-8';
  begin
    perform review_booking(a,'dp_paid');
    raise exception 'player approval accepted';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
  begin
    perform review_booking(b,'dp_paid');
    raise exception 'missing proof accepted';
  exception when others then if sqlerrm <> 'proof_missing' then raise; end if; end;
  perform review_booking(b,'cancelled');
  assert not exists(select 1 from bookings x cross join lateral occupied_slots(x.court_id,x.booking_date) s
    where x.id=b and s.start_hour=8);
  perform review_booking(a,'dp_paid');
  begin
    perform review_booking(a,'cancelled');
    raise exception 'stale action accepted';
  exception when others then if sqlerrm <> 'status_changed' then raise; end if; end;
  begin
    perform review_booking(a,'checked_in','wrong');
    raise exception 'incorrect code accepted';
  exception when others then if sqlerrm <> 'wrong_code' then raise; end if; end;
  perform review_booking(a,'checked_in','TEST-7');
  perform review_booking(a,'completed');
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  assert exists(select 1 from bookings where id=a and remaining_balance=0 and dp_amount=40000
    and completed_at is not null and status='completed');
  assert exists(select 1 from bookings where id=b and status='cancelled');
  -- The club block created by phase2.sql is visible only as occupied time.
  select id into strict a from courts where type='indoor';
  assert exists(select 1 from occupied_slots(a,'2027-12-19') where start_hour=18);
  delete from court_blocks where court_id=a and block_date='2027-12-19';
  assert not found;
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
  delete from court_blocks where court_id=a and block_date='2027-12-19';
  assert found;
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  assert not exists(select 1 from occupied_slots(a,'2027-12-19') where start_hour=18);
  update courts set hourly_rate=0 where id=a;
  assert not found;
  update addons set stock=0;
  assert not found;
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
  insert into courts(name,type,hourly_rate,peak_rate) values('Test','indoor',60000,70000) returning id into a;
  insert into addons(name,price,stock) values('Test',12000,3) returning id into b;
  update courts set is_active=false, location_note='Tribun' where id=a;
  assert found;
  update addons set stock=0 where id=b;
  assert found;
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  assert not exists(select 1 from courts where id=a);
  assert not exists(select 1 from addons where id=b and stock>0);
end $$;
rollback;
