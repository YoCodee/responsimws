# Supabase Fase 1

Terapkan [migrasi Fase 1](../supabase/migrations/20261219074544_binamuda_phase1.sql) sekali pada proyek Supabase khusus BinaMuda Hoops. Migrasi mencakup enam tabel, dua lapangan, empat add-on, RLS, pembuatan profil Auth, Storage, dan Realtime booking.

## Akun demo

Jalankan `node supabase/create_demo_accounts.mjs` dari mesin tepercaya setelah migrasi. Set `SUPABASE_URL`, `SUPABASE_SECRET_KEY`, `DEMO_USER_EMAIL`, `DEMO_USER_PASSWORD`, `DEMO_ADMIN_EMAIL`, dan `DEMO_ADMIN_PASSWORD` melalui lingkungan proses. Gunakan dua email demo terpisah dan simpan kunci server serta kata sandi di luar repo. Skrip membuat akun Auth yang sudah dikonfirmasi melalui Admin API. Trigger memberi profil baru peran `user`, lalu skrip mempromosikan profil admin yang baru dibuat. Jika eksekusi berhenti setelah pembuatan akun, periksa akun yang sudah tercipta sebelum menjalankannya lagi. [Admin API](https://supabase.com/docs/reference/javascript/auth-admin-createuser)

## Akses aplikasi

- Pemain melihat transaksi sendiri. Admin melihat seluruh transaksi dan bukti DP. Perubahan profil oleh pemain terbatas pada nama, telepon, dan avatar.
- `occupied_slots(p_court_id, p_date)` memberi pengguna terautentikasi jam terisi dan jam blokir tanpa identitas, alasan blokir, atau detail pembayaran. Penulisan booking, detail add-on booking, dan blokir menunggu RPC transaksi fase berikutnya.
- `models_3d` dapat diunduh melalui URL publik dan dikelola oleh admin. `payment_proofs` privat. Unggah JPEG, PNG, atau WebP ke `<uid>/<nama-file>` dan simpan path tersebut pada booking. Bukti yang sudah terhubung ke booking tidak dapat dihapus oleh pemain. [Kontrol akses Storage](https://supabase.com/docs/guides/storage/security/access-control)
- `bookings` terdaftar dalam publikasi `supabase_realtime`. [Postgres Changes](https://supabase.com/docs/guides/realtime/postgres-changes)

## Verifikasi

`verify_phase1.mjs` menerima path absolut ke `@electric-sql/pglite/dist/index.js`. Pengujian menggunakan PostgreSQL lokal dan skema minimal untuk meniru kontrak Supabase. Setelah deploy, verifikasi login kedua akun, akses lintas pengguna, respons Storage untuk bukti DP tanpa autentikasi, dan event Realtime dari proyek tujuan.
