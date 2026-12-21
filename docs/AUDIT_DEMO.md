# BinaMuda Hoops · Demo lima menit

Acuan [bagian 07](Planning.md.md#07-fase-eksekusi--checklist-demo-5-menit). Gunakan akun demo pada dua perangkat agar tiket pemain tetap terlihat saat admin memindai QR.

## 0.00–1.00 · Lapangan

Masuk sebagai pemain. Periksa cuaca Pangkalpinang dan pintasan tiket aktif. Pilih filter Outdoor, lihat sisa slot hari ini, buka **Detail 3D** pada Court B dan coba rotasi, zoom, Ring A, Half Court serta Full View. Bandingkan ilustrasi dengan tab Foto. Jika jaringan terputus setelah daftar lapangan termuat, viewer mencoba model lokal.

## 1.00–2.30 · Harga dan patungan

Pilih akhir pekan, pukul 19.00 WIB dan durasi dua jam. Tambahkan satu bola, lalu pilih 10 pemain. Tarif contoh Court B menghasilkan Rp140.000 sewa, Rp30.000 lampu, Rp15.000 bola. Total Rp185.000, DP Rp92.500 dan Rp18.500 per pemain.

Akhir pekan dihitung langsung. Untuk menunjukkan pengecekan Nager.Date, pilih hari libur pada hari kerja. Kalender server tetap dipakai saat API tidak tersedia. Prakiraan Open-Meteo hanya tampil untuk jam yang tersedia.

## 2.30–3.30 · Tiket

Unggah bukti DP uji. Gerakkan tiket, lepaskan hingga datar, lalu salin patungan. Tempel di WhatsApp tanpa mengirim. Pastikan kode tiket tidak ikut tersalin. Buka jadwal yang sama dan cek kedua jam terkunci.

## 3.30–5.00 · Admin

Periksa bukti dan verifikasi DP. Pantau status pemain tanpa refresh. Untuk check-in gunakan tiket DP lunas **bertanggal hari ini WIB**. Siapkan tiket terpisah bila simulasi harga memakai tanggal lain. Jika kamera atau QR gagal, gunakan kode manual.

Cocokkan pemain, lapangan, waktu, tambahan dan sisa bayar sebelum konfirmasi. Check-in saja belum menambah omzet. Tandai lunas hanya setelah kasir menerima sisa bayar. Buka grafik omzet dan okupansi tujuh hari. Blokir jam kosong, muat ulang jadwal pemain, lalu buka blokir dan cek ulang.

## Batas verifikasi

- Widget test mencakup tampilan kecil, perubahan status, salinan patungan dan check-in manual. Uji kamera, keterbacaan QR dan interaksi WebView 3D tetap memerlukan HP.
- Uji cloud dengan dua akun berhasil. Pemain melihat slot terkunci dan tidak bisa melepas blokir. Admin membuka blokir uji. Pemain melihat slot kosong setelah membaca ulang jadwal.
- Pada tab Katalog, admin dapat menambah, mengedit, menonaktifkan dan mengaktifkan kembali lapangan. Untuk menyembunyikan add-on, isi stok nol. Pulihkan dengan stok positif. Tarik beranda pemain ke bawah untuk memuat ulang perubahan.
