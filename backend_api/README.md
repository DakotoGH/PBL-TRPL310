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
   tabel `user_tag_history`. Hak hapus karya dan notifikasi diberikan terpisah
   oleh script pada langkah berikutnya.
5. Untuk menampilkan role akun dan fitur hapus karya Admin dari aplikasi,
   jalankan `database/grant_mobile_admin_actions.sql` sebagai admin MySQL.
   Script ini memberi API hak baca role, hapus karya, dan membuat notifikasi.
   Endpoint tetap memverifikasi token Firebase dan role `admin` sebelum
   menghapus karya. Pastikan relasi anak pada tabel `works` memakai
   `ON DELETE CASCADE` agar relasi karya ikut dibersihkan.
6. Jalankan `database/admin_website_booths.sql` sebagai admin MySQL. Website
   menyediakan tujuh program studi; booth tiap program dibuat admin melalui
   website, masing-masing berkapasitas 16 karya. Script menyiapkan tabel booth,
   tabel penempatan, tiket login sekali pakai, dan
   sesi admin web. Script juga memberi hak API untuk membaca antrean, membuat
   booth, menyetujui dan menghapus karya, serta mengirim notifikasi alasannya.
   Jika setup booth versi lama sudah dijalankan, jalankan ulang file terbaru ini
   untuk mengizinkan beberapa booth per program studi. Booth contoh lama yang
   belum dipakai akan dibersihkan; booth yang sudah memiliki karya tetap disimpan.
   Saat menyetujui karya, admin memilih booth program studi yang sesuai secara
   manual. Booth kosong dapat dihapus dari website; booth yang masih berisi
   karya harus dikosongkan dahulu agar karya tidak ikut terhapus. Karya yang
   dihapus mengosongkan slotnya.
7. Buka `backend_api/config.local.php` dan isi password akun `vex_catalog` serta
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

Website Admin tersedia di `http://127.0.0.1:8000/admin/`. Masuk dengan akun
Firebase yang role-nya `admin` pada tabel `users`. Website memverifikasi role
lagi di setiap endpoint. Jika dibuka dari Profil admin, aplikasi memakai tiket
sekali pakai yang berlaku 60 detik; tiket tidak berisi password atau token
Firebase. Login langsung di website tetap tersedia sebagai jalur cadangan.

Tombol **Website Admin** pada Profil admin membuka alamat tersebut. Untuk
Flutter Web di komputer, alamat lokal bawaan sudah sesuai. Untuk membuka dari
ponsel di jaringan Wi-Fi yang sama, jalankan PHP dengan bind `0.0.0.0` seperti
perintah Android di bawah, lalu jalankan aplikasi dengan alamat IPv4 komputer:

```powershell
flutter run -d <perangkat> --dart-define=API_BASE_URL=http://192.168.1.20:8000 --dart-define=ADMIN_WEB_URL=http://192.168.1.20:8000/admin/
```

Ganti `192.168.1.20` dengan IPv4 komputer yang menjalankan PHP. Website Admin
versi awal ini menangani antrean karya, persetujuan, penghapusan dengan alasan,
dan penempatan booth. Penempatan booth tersimpan sekarang; pratinjau 3D belum
termasuk di tahap ini.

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
