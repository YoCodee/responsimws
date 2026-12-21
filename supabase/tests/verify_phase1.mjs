// Pass the resolved @electric-sql/pglite ESM entry point as the first argument.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';

const { PGlite } = await import(pathToFileURL(process.argv[2]).href);
const db = new PGlite();
const player = '10000000-0000-4000-8000-000000000001';
const other = '10000000-0000-4000-8000-000000000002';
const admin = '10000000-0000-4000-8000-000000000003';
const migration = await readFile(new URL(
  '../migrations/20261219074544_binamuda_phase1.sql', import.meta.url,
), 'utf8');

async function become(role, user = '') {
  await db.exec('reset role');
  await db.query("select set_config('request.jwt.claim.sub', $1, false)", [user]);
  await db.exec(`set role ${role}`);
}

try {
  // Minimal Supabase contracts for SQL-only verification.
  await db.exec(`
    create role anon;
    create role authenticated;
    create role service_role bypassrls;
    create schema auth;
    create schema storage;
    create table auth.users (id uuid primary key, raw_user_meta_data jsonb);
    create function auth.uid() returns uuid language sql stable
    as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    create table storage.buckets (
      id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]
    );
    create table storage.objects (bucket_id text references storage.buckets, name text);
    alter table storage.objects enable row level security;
    create function storage.foldername(text) returns text[] language sql immutable
    as $$ select parts[1:cardinality(parts)-1] from (select string_to_array($1, '/') parts) s $$;
    grant usage on schema auth, storage to anon, authenticated;
    grant select, insert, update, delete on storage.objects to anon, authenticated;
    create publication supabase_realtime;
  `);
  await db.exec(migration);
  for (const id of [player, other, admin]) {
    await db.query('insert into auth.users values ($1, $2)', [
      id, JSON.stringify({ full_name: 'Demo', role: 'admin' }),
    ]);
  }
  assert.equal((await db.query("select * from public.profiles where role = 'user'")).rows.length, 3);
  await db.query("update public.profiles set role = 'admin' where id = $1", [admin]);
  const { rows: [court] } = await db.query("select id from public.courts where type = 'indoor'");
  await db.exec(`
    insert into public.bookings
      (booking_code, user_id, court_id, booking_date, start_hour, end_hour,
       duration_hours, total_price, dp_amount, remaining_balance, payment_proof_url)
    values ('A', '${player}', '${court.id}', '2027-01-01', 8, 9, 1, 80000, 40000, 40000, '${player}/dp.jpg'),
           ('B', '${other}', '${court.id}', '2027-01-01', 9, 10, 1, 80000, 40000, 40000, null);
    insert into public.booking_addons (booking_id, addon_id, qty, subtotal)
    select b.id, a.id, 1, a.price from public.bookings b
    cross join (select * from public.addons where name like 'Sewa Bola%') a;
    insert into public.court_blocks (court_id, block_date, start_hour, end_hour, reason, created_by)
    values ('${court.id}', '2027-01-01', 10, 11, 'Latihan', '${admin}');
  `);
  await become('authenticated', player);
  assert.equal((await db.query('select * from public.courts')).rows.length, 2);
  assert.equal((await db.query('select * from public.addons')).rows.length, 4);
  assert.equal((await db.query('select booking_code from public.bookings')).rows[0].booking_code, 'A');
  assert.equal((await db.query('select * from public.booking_addons')).rows.length, 1);
  assert.equal((await db.query('select * from public.court_blocks')).rows.length, 0);
  const slots = await db.query("select * from public.occupied_slots($1, '2027-01-01') order by start_hour", [court.id]);
  assert.deepEqual(slots.rows, [8, 9, 10].map(hour => ({ start_hour: hour, end_hour: hour + 1 })));
  await assert.rejects(db.exec("update public.profiles set role = 'admin'"), /permission denied/);
  await assert.rejects(db.exec("update public.bookings set status = 'dp_paid'"), /permission denied/);
  await db.query("insert into storage.objects values ('payment_proofs', $1)", [player + '/dp.jpg']);
  await assert.rejects(
    db.query("insert into storage.objects values ('payment_proofs', $1)", [other + '/dp.jpg']),
    /row-level security/,
  );
  await db.exec("delete from storage.objects where bucket_id = 'payment_proofs'");
  assert.equal((await db.query('select * from storage.objects')).rows.length, 1);
  await become('authenticated', other);
  assert.equal((await db.query('select * from storage.objects')).rows.length, 0);
  await become('authenticated', admin);
  assert.equal((await db.query('select * from public.bookings')).rows.length, 2);
  assert.equal((await db.query('select * from storage.objects')).rows.length, 1);
  await db.exec("insert into storage.objects values ('models_3d', 'court.glb')");
  await become('anon');
  assert.equal((await db.query('select * from storage.objects')).rows.length, 0);
  await assert.rejects(db.query("select * from public.occupied_slots($1, '2027-01-01')", [court.id]), /permission denied/);
  await db.exec('reset role');
  assert.deepEqual((await db.query('select public from storage.buckets order by id')).rows,
    [{ public: true }, { public: false }]);
  assert.equal((await db.query("select * from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'bookings'")).rows.length, 1);
  console.log('Phase 1 SQL, seed, Auth trigger, RLS, Storage policies and publication passed.');
} finally {
  await db.close();
}
