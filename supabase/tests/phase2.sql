-- Run only in a disposable PostgreSQL database with Phase 1 test contracts.
insert into auth.users values ('10000000-0000-4000-8000-000000000001','{}'),
 ('10000000-0000-4000-8000-000000000002','{}');
update profiles set role='admin' where id='10000000-0000-4000-8000-000000000002';
create function test_reserve(kind text, d date, proof text, start_at int default 19, amount int default null)
returns uuid language plpgsql as $$
declare
  owner_id uuid := '10000000-0000-4000-8000-000000000001';
  path text := owner_id::text||'/'||proof;
  total int := coalesce(amount,case when kind='indoor' then 310000 else 220000 end);
begin
  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  if not exists(select 1 from storage.objects where name=path) then
    insert into storage.objects values ('payment_proofs',path);
  end if;
  return create_booking((select id from courts where type=kind),d,start_at,start_at+2,path,total/2,total,
    jsonb_build_object((select id from addons where stock=2),2),'test');
end;
$$;
create function test_block(d date) returns uuid language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
  return block_court((select id from courts where type='indoor'),d,18,20,'Latihan');
end;
$$;
do $$
declare original uuid;
begin
  original := test_reserve('indoor','2027-12-18','first');
  assert original = test_reserve('indoor','2027-12-18','first');
  perform test_reserve('indoor','2027-12-18','adjacent',17,290000);
  begin
    perform test_reserve('indoor','2027-12-18','overlap',18);
    raise exception 'overlap accepted';
  exception when others then if sqlerrm <> 'slot_unavailable' then raise; end if; end;
  update bookings set status='cancelled' where id=original;
  perform test_reserve('indoor','2027-12-18','replacement');
  perform test_block('2027-12-19');
  begin
    perform test_reserve('indoor','2027-12-19','blocked');
    raise exception 'block ignored';
  exception when others then if sqlerrm <> 'slot_unavailable' then raise; end if; end;
  begin
    perform test_reserve('indoor','2027-12-20','invalid',19,1);
    raise exception 'invalid price accepted';
  exception when others then if sqlerrm <> 'price_changed' then raise; end if; end;
  assert (select count(*) from bookings) = 3;
  assert (select count(*) from booking_addons) = 3;
end;
$$;
