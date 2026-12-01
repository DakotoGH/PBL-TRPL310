# API V-EduMatch

API PHP kecil ini menjadi perantara Flutter dan MySQL. Flutter tidak menyimpan
password database. Endpoint `GET /api/works` hanya membaca karya berstatus
`approved` dari view publik.

## Persiapan satu kali

1. Pastikan database `virtual_exhibition` sudah diimpor ke MySQL.
2. Jika akun layanan API belum dibuat, salin dulu password contoh di
   `database/create_vex_catalog.example.sql` dengan password lokal yang kuat,
   lalu jalankan file itu. Jika akun `vex_catalog` sudah ada, pertahankan
   password yang sudah dipakai.
3. Di phpMyAdmin, jalankan `database/v_app_home_works.sql` dari root proyek.
   Ini memberi akun `vex_catalog` hak `SELECT` hanya pada view publik tersebut.
4. Jalankan `database/grant_user_tag_history.sql` di phpMyAdmin sebagai admin.
   Script itu mengatur presisi waktu riwayat dan memberi API akses terbatas ke
   tabel `user_tag_history`; akun API tetap tidak dapat mengubah data karya.
5. Buka `backend_api/config.local.php` dan isi password akun `vex_catalog` serta
   `firebase_web_api_key` dari bagian `FirebaseOptions.web` di
   `mobile_flutter/lib/firebase_options.dart`.
   File lokal tersebut sudah dikecualikan dari Git. Jangan memasukkan password
   ke kode Flutter atau mengirimkannya lewat chat.

Jika akun `vex_catalog` belum ada, buat akun layanan API di MySQL dan berikan hak
`SELECT` hanya pada `virtual_exhibition.v_app_home_works`, lalu jalankan grant
riwayat di atas. Jangan gunakan akun `root` untuk endpoint ini.

Endpoint `GET /api/tag-history` dan `POST /api/tag-history` mewajibkan Firebase
ID token. Server memverifikasi token ke Firebase Authentication dan memakai UID
hasil verifikasi untuk membaca/menyimpan maksimal lima tag terbaru milik akun
tersebut. PHP Laragon perlu mengaktifkan ekstensi cURL agar verifikasi dapat
menghubungi Firebase.

## Menjalankan di Windows

Buka terminal Laragon/XAMPP yang menyediakan PHP, pindah ke root proyek, lalu
jalankan:

```powershell
php -S 127.0.0.1:8000 -t backend_api/public backend_api/router.php
```

Biarkan terminal itu tetap terbuka. Endpoint bisa dibuka di Edge pada:

```text
http://127.0.0.1:8000/api/works
```

Jalankan aplikasi Flutter di terminal kedua:

```powershell
cd mobile_flutter
flutter run -d edge --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

Beranda mengambil ulang data setiap 30 detik dan tombol panah melingkar memuat
ulang saat itu juga. Ini pembaruan berkala (polling), bukan koneksi push langsung.

## Menguji di ponsel Android pada Wi-Fi yang sama

Untuk ponsel, jalankan API dengan bind `0.0.0.0` agar bisa dijangkau lewat LAN:

```powershell
php -S 0.0.0.0:8000 -t backend_api/public backend_api/router.php
```

Gunakan alamat IPv4 laptop, bukan `127.0.0.1`, sebagai `API_BASE_URL`, misalnya
`http://192.168.1.20:8000`. Izinkan akses jaringan lokal pada Windows Firewall
untuk port 8000. Android debug mengizinkan HTTP untuk pengembangan; rilis
publikasi sebaiknya memakai HTTPS.

Kolom poster menerima URL gambar penuh atau jalur relatif yang tersedia di
`backend_api/public`. Jalur relatif disajikan melalui endpoint media yang hanya
mengizinkan file gambar di dalam folder publik itu. Jika `poster_path` hanya
menunjuk lokasi file di komputer lain, salin/hosting file itu ke folder publik
atau gunakan URL gambar yang bisa dijangkau browser.
