# BinaMuda Hoops — Planning & Architecture (Flutter + Supabase)

## Metadata Proyek
| Atribut | Detail Spesifikasi |
| :--- | :--- |
| **Nama Aplikasi** | BinaMuda Hoops — Smart Basketball Court Booking |
| **Studi Kasus Lokasi** | Lapangan Basket Bina Muda, Pangkalpinang, Kepulauan Bangka Belitung |
| **Koordinat Cuaca Lokal** | Latitude: `-2.1316`, Longitude: `106.1169` (Timezone: `Asia/Jakarta` / WIB) |
| **Tujuan** | Responsi Mata Kuliah Pemrograman Mobile (Flutter) |
| **Tech Stack Utama** | Flutter (Dart), Riverpod, Supabase (PostgreSQL, Auth, Storage, Realtime) |
| **External API (Gratis)** | Open-Meteo Weather API, Nager.Date API (ID), QR Server API (Tanpa API Key) |
| **Hak Akses (RBAC)** | `user` (Pemain / Komunitas) & `admin` (Pengelola Lapangan Bina Muda) |
| **Karakter Visual** | Modern Streetball / Dark Hardwood, 3D Court Viewer (`.glb`), 2.5D E-Ticket Tilt |

---

## 01. Konteks Lokal & Aturan Bisnis
1. **Koordinat Cuaca Presisi:** Request ke Open-Meteo dikunci ke Pangkalpinang (`-2.1316, 106.1169`, `Asia/Jakarta`). Jika lapangan `outdoor` dan peluang hujan `> 60%`, munculkan peringatan & saran pindah ke `indoor`.
2. **Skema Tarif Dinamis (3 Kondisi):**
   - **Pagi/Siang / Happy Hour (07.00–15.00 WIB):** Tarif normal (`hourly_rate`).
   - **Sore/Malam / Prime Time (16.00–22.00 WIB):** Otomatis menambahkan `lighting_fee_per_hour` untuk setiap jam main yang jatuh pada rentang `>= 18.00 WIB`.
   - **Akhir Pekan & Hari Libur Nasional:** Dideteksi otomatis via Nager.Date API (atau Sabtu/Minggu) untuk menerapkan `peak_rate`.
3. **Blokir Jadwal Klub & Turnamen:** Admin dapat memblokir jam tertentu di tabel `court_blocks` (latihan klub, turnamen, maintenance) sehingga slot terkunci di sisi User.
4. **Patungan Komunitas:** Slider Patungan Tim (5–15 orang) menghitung biaya per kepala secara instan + tombol salin ringkasan untuk dibagikan ke WhatsApp.

---

## 02. Desain UI/UX (Modern Streetball / Dark Hardwood)

### A. Sistem Warna & Tipografi
| Elemen UI | Kode Hex | Fungsi & Penerapan |
| :--- | :--- | :--- |
| **Background Utama** | `#0F1115` | Latar gelap matte agar kartu, grafik, dan objek 3D menonjol |
| **Surface / Card** | `#1A1D24` | Kartu glassmorphism gelap dengan border tipis `#2A2F3A` & elevasi halus |
| **Primary Accent** | `#FF5E1A` | Oranye bola basket untuk CTA utama, slot terpilih, dan highlight |
| **Status Aman / Happy Hour** | `#22C55E` | Badge cuaca cerah, slot hemat pagi/siang, DP Lunas, Checked-In |
| **Status Peringatan / Peak** | `#F59E0B` | Peringatan hujan (`>60%` Outdoor), Tarif Libur/Malam, Menunggu DP |
| **Status Terkunci / Batal** | `#EF4444` | Slot terisi/diblokir klub, transaksi dibatalkan, error validasi |
| **Tipografi** | `Outfit` / `Plus Jakarta Sans` | ExtraBold/Bold untuk judul, harga, jam; Medium/Regular untuk deskripsi |

### B. Elemen Interaktif 3D & Depth (2.5D)
- **Interactive 3D Court Viewer (`.glb`):** Di halaman Detail Lapangan menggunakan `flutter_3d_controller` (rotasi 360°, zoom, tombol preset kamera: *Ring A*, *Half Court*, *Full View*). File `.glb` di-host di Supabase Storage.
- **Parallax Court Cards:** Kartu lapangan berlapis di Home dengan badge Indoor/Outdoor dan jumlah slot tersisa hari ini.
- **Interactive 2.5D E-Ticket:** Efek miring perspektif 3D (`Transform` + `Matrix4`) saat disentuh/digeser, potongan gerigi tiket di sisi kiri-kanan, dan QR Code unik.
- **Visual Time-Slot Grid:** Grid pemilihan jam interaktif dengan haptic feedback dan pembedaan warna tegas (tersedia, Happy Hour, dipilih, terkunci).

---

## 03. Integrasi API & Alur IPO (Input → Proses → Transaksi → Output)

### External APIs (Tanpa API Key)
- **Open-Meteo Weather API:**
  `https://api.open-meteo.com/v1/forecast?latitude=-2.1316&longitude=106.1169&hourly=temperature_2m,precipitation_probability&timezone=Asia/Jakarta`
- **Nager.Date API:**
  `https://date.nager.at/api/v3/PublicHolidays/{year}/ID`
- **QR Server API:**
  `https://api.qrserver.com/v1/create-qr-code/?size=300x300&data={booking_code}`

### Rumus & Alur IPO
1. **INPUT:** Pilih lapangan, tanggal, jam mulai (`07`–`21`), durasi, add-on, jumlah pemain (slider patungan), dan foto bukti transfer DP.
2. **PROSES:**
   - Cek Anti-Double Booking (`bookings` dengan `status != 'cancelled'` dan `court_blocks`).
   - Cek Nager.Date API / weekend → pilih `hourly_rate` atau `peak_rate`.
   - Hitung Lighting Fee: `(Jumlah jam main >= 18.00 WIB) * lighting_fee_per_hour`.
   - Cek Open-Meteo API → simpan catatan cuaca ke `weather_note`.
   - **Kalkulasi:**
     - `Grand Total = (Tarif Lapangan * Durasi) + Lighting Fee + Total Add-on`
     - `Minimal DP = 50% * Grand Total`
     - `Sisa Bayar = Grand Total - DP`
     - `Patungan = Grand Total / Jumlah Pemain`
3. **TRANSAKSI:**
   - User submit → simpan ke `bookings` (`pending_dp`) & `booking_addons`; upload bukti ke Supabase Storage.
   - Admin verifikasi bukti → status `dp_paid`.
   - Hari-H: Admin scan QR → status `checked_in`.
   - Pelunasan kasir → status `completed`. Jika ditolak/batal → `cancelled` (slot terbuka kembali).
4. **OUTPUT:**
   - **User:** E-Ticket 2.5D + QR Code, sisa bayar, teks patungan siap share ke WA, status real-time.
   - **Admin:** Dashboard omzet harian/bulanan, grafik okupansi 7 hari (`fl_chart`), jadwal hari ini, rekap transaksi.

---

## 04. Database Supabase (6 Tabel) & Skrip SQL

### Logika Anti-Double Booking
```sql
-- Parameter: tanggal = :D, jam mulai = :S, durasi = :H (end_hour = S + H)
SELECT id FROM public.bookings
WHERE court_id = :court_id
  AND booking_date = :D
  AND status != 'cancelled'
  AND start_hour < (:S + :H)
  AND end_hour > :S;
-- Cek juga irisan yang sama pada tabel public.court_blocks.
-- Jika baris > 0, slot dinyatakan BENTROK / TERKUNCI.
```

### Skrip SQL Setup & Seed Data
```sql
-- 1. Tabel Profiles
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
```

---

## 05. Spesifikasi Halaman (Screen-by-Screen)

### A. Sisi User (`role = 'user'`)
1. **Auth & Role Router:** Login/Register via Supabase Auth. Membaca `profiles.role` untuk routing otomatis ke User Home atau Admin Dashboard.
2. **Home Dashboard:** Widget cuaca live Pangkalpinang (Open-Meteo), filter Indoor/Outdoor, Parallax Court Cards, shortcut booking aktif, dan jumlah slot tersisa hari ini.
3. **Detail Lapangan 3D:** 3D Court Viewer (`.glb`) 360° + preset kamera (*Ring A*, *Half Court*, *Full View*), spesifikasi lantai, fasilitas, dan daftar harga.
4. **Smart Booking (3 Langkah):**
   - *Step 1:* Pilih tanggal & jam (Visual Time-Slot Grid anti-bentrok + haptic).
   - *Step 2:* Cek Nager.Date & Open-Meteo, hitung lighting fee, pilih add-on.
   - *Step 3:* Rincian Grand Total, DP 50%, Slider Patungan Tim, dan upload bukti transfer DP ke Supabase Storage.
5. **E-Ticket 2.5D & Riwayat:** Kartu tiket miring 3D (`Transform` + `Matrix4`), gerigi tiket, QR Code (`booking_code`), sisa bayar, status real-time, dan tombol *Copy Info Patungan* ke WhatsApp.

### B. Sisi Admin (`role = 'admin'`)
1. **Admin Dashboard:** Kartu KPI (Omzet Hari Ini, Omzet Bulan Ini, Booking Aktif), grafik okupansi 7 hari (`fl_chart`), dan timeline jadwal hari ini.
2. **Verifikasi Transaksi:** Tab status (*Menunggu DP*, *DP Lunas*, *Selesai*, *Batal*), viewer foto bukti transfer, aksi *Verifikasi DP*, *Tandai Lunas*, atau *Tolak* (buka slot).
3. **QR Check-In Scanner:** Kamera fullscreen (`mobile_scanner`) + bottom sheet detail booking (nama, lapangan, jam, add-on, sisa bayar) + tombol *Konfirmasi Check-In*.
4. **Kelola Lapangan & Blokir:** Form CRUD lapangan/add-on (tarif, stok, URL `.glb`) + kalender blokir slot latihan klub (`court_blocks`).

---

## 06. Tech Stack, Packages & Struktur Folder

### Dependencies (`pubspec.yaml`)
- `supabase_flutter: ^2.8.0`
- `flutter_riverpod: ^2.6.1`
- `flutter_3d_controller: ^2.0.2`
- `http: ^1.2.2`
- `image_picker: ^1.1.2`
- `mobile_scanner: ^6.0.2`
- `fl_chart: ^0.69.0`
- `intl: ^0.19.0`
- `google_fonts: ^6.2.1`

### Struktur Folder (Feature-First)
```text
lib/
├── main.dart                         # Inisialisasi Supabase, Locale ID & ProviderScope
├── core/
│   ├── theme/app_theme.dart          # Palet Dark Hardwood, Glassmorphism & Typography
│   ├── constants/bina_muda_loc.dart  # Koordinat Pangkalpinang (-2.1316, 106.1169)
│   ├── services/
│   │   ├── weather_service.dart      # Integrasi Open-Meteo API (Per Jam)
│   │   ├── holiday_service.dart      # Integrasi Nager.Date API (Libur Nasional ID)
│   │   └── qr_service.dart           # Generator URL QR Server API
│   └── utils/
│       ├── pricing_calculator.dart   # Logika Peak Rate, Lighting Fee & Patungan
│       └── currency_helper.dart      # Formatter Rupiah
└── features/
    ├── auth/                         # Login, Register & Role Router (User/Admin)
    ├── user_home/                    # Live Weather Banner, Parallax Court Cards
    ├── court_detail/                 # Interactive 3D Viewer (.glb), Fasilitas, Tarif
    ├── booking/                      # Slot Grid Anti-Bentrok, Add-on, Patungan, Upload DP
    ├── ticket/                       # E-Ticket 2.5D Tilt, QR Code, Share WA, Riwayat
    └── admin/
        ├── dashboard/                # KPI Omzet & Grafik Okupansi (fl_chart)
        ├── transactions/             # Daftar Transaksi, Preview Bukti DP & Verifikasi
        ├── qr_scanner/               # Scanner Check-In (mobile_scanner)
        └── manage_courts/            # CRUD Lapangan, Add-on & Blokir Jadwal Klub
```

---

## 07. Fase Eksekusi & Checklist Demo (5 Menit)

### Strategi Pengerjaan (Core First, Polish Second)
- **Fase 1 (Wajib) — Backend & Seed:** Setup Supabase, jalankan SQL 6 tabel, buat bucket Storage (`models_3d` & `payment_proofs`), siapkan 2 akun (User & Admin).
- **Fase 2 (Wajib) — API & Core Logic:** Bangun `weather_service`, `holiday_service`, `qr_service`, validasi anti-bentrok, dan `pricing_calculator`.
- **Fase 3 (Wajib) — Alur Inti User & Admin:** Bangun Home, Booking Flow + Upload DP, E-Ticket + QR, Verifikasi Admin, dan Dashboard Omzet.
- **Fase 4 (Polish) — 3D, 2.5D & Fitur Plus:** Integrasikan 3D Viewer (`.glb`) + preset kamera, efek 2.5D Tilt E-Ticket, QR Check-In Scanner, dan Blokir Jadwal Klub.

### Checklist Skenario Demo Responsi
1. **User — Visual & 3D (1 Menit):** Login User → tunjukkan cuaca live Pangkalpinang & Parallax Court Card → buka Court B (Outdoor) → putar model 3D 360°.
2. **IPO & 3 API (1,5 Menit):** Pilih tanggal weekend/libur & jam malam (19.00–21.00) → tunjukkan Peak Rate (Nager.Date), Lighting Fee, info cuaca (Open-Meteo), tambah bola, geser Slider Patungan 10 orang.
3. **Anti-Bentrok & E-Ticket (1 Menit):** Upload bukti DP → konfirmasi → tunjukkan E-Ticket 2.5D Tilt & QR Code → coba booking ulang jam sama untuk buktikan slot terkunci.
4. **Admin — Verifikasi, QR Scan & Omzet (1,5 Menit):** Login Admin → cek bukti transfer & Verifikasi DP → scan QR Check-In hingga `checked_in` → tunjukkan grafik omzet (`fl_chart`) & fitur Blokir Jadwal Klub.