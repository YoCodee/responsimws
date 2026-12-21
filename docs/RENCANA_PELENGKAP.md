# Pelengkap BinaMuda Hoops

Acuan [spesifikasi halaman](Planning.md.md#05-spesifikasi-halaman-screen-by-screen) dan [demo](AUDIT_DEMO.md).

1. **Akun pemain.** Tambahkan daftar dari layar masuk. Validasi nama, email dan kata sandi. Kirim nama ke Supabase Auth, biarkan trigger membuat profil pemain. Dukung konfirmasi email dan sesi otomatis.
2. **Beranda.** Pertahankan Dark Hardwood dan Outfit. Prioritaskan tiket aktif terdekat, cuaca Pangkalpinang dan kartu lapangan dengan filter. Hitung slot satu jam yang belum lewat atau terisi pada hari ini WIB. Buka jadwal pada lapangan yang dipilih.
3. **Detail.** Tampilkan lantai, fasilitas, tarif, foto dan model. Gunakan catatan lokasi yang sudah ada. Tandai informasi yang belum tersedia.
4. **Katalog admin.** Tambahkan tab Katalog. Gunakan formulir berlabel untuk tarif, fasilitas, URL model, harga dan stok. Arsipkan lapangan dengan is_active dan keluarkan add-on dari pilihan dengan stok nol. Pertahankan referensi transaksi. Sediakan pemulihan melalui editor.
5. **Verifikasi.** Uji validasi, filter, sisa slot, pintasan tiket dan pengelolaan katalog pada layar kecil. Jalankan analisis, tes Flutter dan build APK. Pisahkan bukti pengujian lokal dari hasil cloud. Pastikan pembukaan blokir hanya untuk admin dan pemain melihat perubahan ketersediaan.
