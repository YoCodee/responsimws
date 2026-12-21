# BinaMuda Hoops — draf untuk persetujuan

Acuan [Planning.md.md](Planning.md.md) §01–07. Fase 1–3 wajib. Fase 4 melengkapi demo lima menit. Setiap fase dimulai setelah kriteria fase sebelumnya terpenuhi.

Target demo adalah pemain yang memesan lapangan dan admin yang mengelola jadwal serta pembayaran. Usulan alurnya menggunakan check-in lewat kode pada Fase 3 agar transaksi bisa diuji sampai pelunasan. Fase 4 menambahkan kamera sebagai cara memasukkan kode ke alur yang sama.

## Fase 1 — Backend dan data awal

1. Inisialisasi proyek Flutter setelah persetujuan. Terapkan [draf pubspec.yaml](pubspec.yaml.example), simpan pubspec.lock, lalu uji build Android kosong. Android diusulkan sebagai target demo pertama.
2. Siapkan migrasi Supabase untuk profiles, courts, addons, bookings, booking_addons dan court_blocks. Isi Court A, Court B dan empat add-on sesuai §04. Pastikan jam akhir sama dengan jam mulai ditambah durasi, dalam 07.00–22.00 WIB. Terapkan batas yang sama untuk blokir.
3. Hubungkan Auth dengan pembuatan profil berperan user. Siapkan satu akun pemain dan satu admin. Terapkan RLS agar pemain hanya membaca transaksi sendiri, tidak dapat mengubah peran atau memverifikasi DP. Sediakan informasi slot terisi tanpa membuka data pemesan lain.
4. Siapkan models_3d untuk aset dan payment_proofs privat untuk bukti. Simpan path bukti, batasi akses ke pemilik dan admin. Aktifkan Realtime untuk perubahan status booking.

**Lulus bila** data awal lengkap, kedua akun mendapat akses sesuai peran, pengujian lintas akun ditolak dan bukti DP tidak bisa dibaca publik.

## Fase 2 — API dan aturan bisnis

1. Ambil prakiraan Open-Meteo per jam di (-2.1316, 106.1169), Asia/Jakarta. Simpan weather_note. Jika salah satu jam main outdoor memiliki peluang hujan >60%, sarankan indoor. Uji 60% dan 61%. Jika prakiraan belum tersedia, tampilkan keterangan tanpa menganggap cuaca cerah.
2. Ambil hari libur ID dari [Nager.Date](https://date.nager.at/api/v3/AvailableCountries) per tahun, simpan cache dan cocokkan tanggal WIB. Sabtu, Minggu atau libur memakai peak_rate sekali. Jika API dan cache gagal pada hari kerja, tunda konfirmasi harga sampai kalender tersedia. QR Server hanya menerima booking_code unik yang di-encode. Sediakan kode teks jika gambar gagal.
3. Hitung total dari tarif × durasi, biaya lampu per jam mulai pukul 18.00 dan jumlah harga × kuantitas add-on. Hitung DP minimal 50%, sisa dari DP aktual dan patungan 5–15 pemain. Usulan untuk rupiah ganjil, bulatkan DP minimum ke atas dan bagikan sisa pembagian patungan agar jumlahnya tepat.
4. Grid membaca booking selain cancelled dan court_blocks. Gunakan interval [mulai, selesai). Di Supabase, proses pemesanan dan blokir lewat transaksi yang mengunci lapangan dan tanggal yang sama sebelum cek ulang. Batasi penulisan langsung. Hitung ulang tarif dari data server dan kalender libur yang tervalidasi. Untuk add-on yang dipakai bersama lintas lapangan, kunci baris stok, lalu cek jumlah terpesan pada setiap jam yang diminta. Simpan booking dan add-on secara atomik.

**Lulus bila** 17–19 dikenai satu jam lampu, 21–22 valid, 21–23 ditolak, dua jadwal bersebelahan valid, hanya satu dari dua permintaan serentak untuk slot yang sama berhasil dan pembatalan membuka slot. Uji juga booking melawan blokir dan perebutan stok terakhir.

## Fase 3 — Alur utama pemain dan admin

1. Inisialisasi Supabase, locale Indonesia dan ProviderScope. Terapkan tema Dark Hardwood dan Outfit. Bangun registrasi, login, pemulihan sesi serta router berdasarkan profiles.role.
2. Home menampilkan cuaca, filter indoor/outdoor, sisa slot hari ini dan booking aktif. Detail awal memakai foto, fasilitas dan harga. Form admin mengelola lapangan, tarif, add-on dan stok. Nonaktifkan lapangan yang punya riwayat.
3. Booking tiga langkah mencakup tanggal, grid jam dan durasi, lalu cuaca, tarif dan add-on, terakhir ringkasan, slider patungan dan unggah bukti. Unggah privat sebelum finalisasi pending_dp. Jika gagal, pertahankan isian dan bersihkan file yatim setelah memastikan transaksi gagal.
4. Tampilkan riwayat, tiket QR, sisa bayar, status Realtime dan tombol salin ringkasan WhatsApp. Admin melihat bukti, memverifikasi DP atau menolak, melakukan check-in manual dengan kode dan mencatat pelunasan. Pemindaian kamera menyusul di Fase 4.
5. Dashboard memuat omzet harian dan bulanan, booking aktif, timeline hari ini dan grafik okupansi tujuh hari. Usulan omzet memakai total completed berdasarkan waktu pelunasan WIB. Tambahkan completed_at karena created_at hanya mencatat waktu pemesanan. Okupansi dihitung dari jam terpesan aktif dibagi jam yang dapat dijual setelah blokir.

**Lulus bila** dua sesi memperlihatkan pending_dp → dp_paid → checked_in → completed tanpa refresh manual. Uji penolakan ke cancelled, unggah gagal, QR salah, check-in ganda dan kecocokan omzet dengan transaksi lunas.

## Fase 4 — Visual, pemindai dan blokir klub

1. Tambahkan parallax, haptic grid, viewer .glb dari Storage dengan rotasi, zoom dan preset Ring A, Half Court, Full View. Pertahankan foto saat model gagal dimuat.
2. Tambahkan tilt 2.5D dan gerigi tiket. Pastikan QR mudah dipindai saat tiket diam.
3. Hubungkan mobile_scanner ke alur check-in. Tampilkan nama, lapangan, jam, add-on dan sisa bayar sebelum konfirmasi admin. Terima hanya dp_paid pada hari bermain. Pertahankan input manual bila izin kamera ditolak.
4. Tambahkan kalender blokir klub, turnamen dan pemeliharaan. Tolak konflik dengan booking aktif. Uji blokir dan pembukaan kembali dari sesi pemain.

**Lulus bila** demo pada perangkat fisik selesai dalam lima menit, termasuk uji kamera, keterbacaan QR dan cadangan ketika jaringan bermasalah.

## Patokan demo

- **0.00–1.00** — Login pemain, cuaca Pangkalpinang, kartu parallax dan model Court B.
- **1.00–2.30** — Akhir pekan 19–21 WIB, satu bola, sepuluh pemain. Rp140.000 + Rp30.000 + Rp15.000 = **Rp185.000**. DP minimum dan sisa masing-masing Rp92.500 jika membayar minimum. Patungan Rp18.500 per orang. Tunjukkan juga satu hari kerja yang tercatat libur oleh Nager.Date agar pemicu tarif libur terlihat.
- **2.30–3.30** — Unggah bukti, tampilkan tiket dan coba pesan ulang slot yang sama.
- **3.30–5.00** — Admin verifikasi, pindai tiket, catat pelunasan, cek omzet dan okupansi, lalu blokir slot kosong. Jika demo berlangsung pada hari kerja, gunakan tiket hari ini yang sudah disiapkan untuk scan dan pertahankan contoh akhir pekan untuk simulasi harga.

## Dependensi dan struktur

Draf lolos resolusi dart pub get --dry-run pada Flutter 3.44.6 / Dart 3.12.2. flutter_localizations mengunci intl 0.20.2, sehingga batas ^0.19.0 pada §06 disesuaikan. Versi hasil resolusi saat pemeriksaan berikut belum diuji lewat build.

| Kebutuhan | Paket terpilih |
|---|---|
| Backend dan state | supabase_flutter 2.18.5, flutter_riverpod 2.6.1 |
| API, rupiah dan font | http 1.7.0, intl 0.20.2, google_fonts 6.3.3 |
| Bukti DP dan grafik | image_picker 1.2.4, fl_chart 0.69.2 |
| Model dan kamera | flutter_3d_controller 2.4.0, mobile_scanner 6.0.11 |

Folder mengikuti §06. Nama file Dart di bawah hanya rencana. Pisahkan widget, provider Riverpod dan akses data di tiap fitur ketika diperlukan.

```text
lib/
  main.dart
  core/
    theme/          app_theme.dart
    constants/      bina_muda_loc.dart
    services/       weather_service.dart, holiday_service.dart, qr_service.dart
    utils/          pricing_calculator.dart, currency_helper.dart
  features/
    auth/
    user_home/
    court_detail/
    booking/
    ticket/
    admin/
      dashboard/
      transactions/
      qr_scanner/
      manage_courts/
```
