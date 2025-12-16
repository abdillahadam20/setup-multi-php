# Setup Multi PHP di Ubuntu (Nginx + PHP‑FPM + MySQL 8.4)

Script `multi-php.sh` memasang beberapa versi PHP sekaligus (8.0–8.4), menyiapkan Nginx + PHP‑FPM, memasang MySQL 8.4 LTS, serta membuat helper untuk mengganti versi PHP (CLI dan Nginx) dengan cepat. Cocok untuk workflow Laravel/Framework PHP modern di mesin pengembangan atau server uji.

> Catatan: Script akan membuat/menimpa konfigurasi Nginx pada path default yang disebutkan di bawah dan akan me-restart layanan terkait. Jalankan dengan tanggung jawab Anda.

## Apa yang Dipasang
- PHP 8.0, 8.1, 8.2, 8.3, 8.4 beserta ekstensi umum: `mysql`, `xml`, `curl`, `mbstring`, `zip`, `gd`, `intl`, `bcmath`, `soap`.
- Nginx dengan konfigurasi vhost sederhana yang ramah Laravel.
- MySQL Server 8.4 LTS (via Oracle APT repo).
- Helper:
  - `switch-php` untuk mengganti PHP CLI via `update-alternatives`.
  - `switch-php-web` untuk mengganti socket PHP‑FPM di config Nginx.

## Prasyarat
- Ubuntu 22.04/24.04 (disarankan) dengan akses `sudo` dan koneksi internet.
- Port 80 tidak dipakai layanan lain (atau siapkan untuk menyesuaikan port/Nginx).

## Penggunaan Cepat
1. Opsional: sesuaikan variabel pada bagian CONFIG di `multi-php.sh` (lihat bagian “Variabel yang Bisa Disesuaikan”).
2. Jalankan script:
   ```bash
   chmod +x multi-php.sh
   ./multi-php.sh
   ```
3. Setelah selesai:
   - Ganti versi PHP CLI:
     ```bash
     switch-php 8.4
     php -v
     ```
   - Ganti versi PHP‑FPM di Nginx (socket):
     ```bash
     switch-php-web 8.4
     sudo nginx -t && sudo systemctl reload nginx
     ```
   - Cek HTTP:
     ```bash
     curl -I http://localhost
     ```

## Variabel yang Bisa Disesuaikan (di awal script)
- `PHP_VERSIONS` — daftar versi yang dipasang. Default: `8.0 8.1 8.2 8.3 8.4`.
- `EXTENSIONS` — daftar ekstensi umum yang dipasang untuk tiap versi PHP.
- `APP_ROOT` — path root project/web. Default: `/var/www/app` (akan dibuat `public/index.php` jika belum ada).
- `SERVER_NAME` — nilai `server_name` untuk Nginx. Default: `_` (menerima semua host). Ubah ke domain Anda, misalnya `example.com`.
- `NGINX_SITE` — path file site Nginx yang dihasilkan. Default: `/etc/nginx/sites-available/app.conf`.
- `NGINX_SITE_LINK` — symlink ke `sites-enabled`. Default: `/etc/nginx/sites-enabled/app.conf`.

> Catatan: Konfigurasi Nginx awal menunjuk ke socket PHP‑FPM 8.3. Gunakan `switch-php-web <versi>` untuk menggantinya ke versi yang diinginkan.

## Yang Dikerjakan Script
- Menambah PPA Ondřej untuk PHP dan memperbarui paket APT.
- Memasang tiap versi PHP beserta PHP‑FPM dan ekstensi umum.
- Mendaftarkan semua versi PHP CLI ke `update-alternatives` agar mudah diganti.
- Memasang Nginx, membuat root app (jika belum ada), dan mengatur permission dasar (`$USER:www-data` dengan 775/664).
- Menghasilkan file site Nginx dan membuat symlink ke `sites-enabled`.
- Memasang MySQL 8.4 LTS, meng-enable dan menjalankan servicenya.
- Mengaktifkan dan menjalankan semua service PHP‑FPM, serta me-restart Nginx.
- Membuat helper `switch-php` (CLI) dan `switch-php-web` (Nginx PHP‑FPM).

## Perintah Bantu
- `switch-php <8.0|8.1|8.2|8.3|8.4>`
  - Mengatur `php` (CLI) agar menunjuk ke versi yang dipilih menggunakan `update-alternatives`.
  - Contoh:
    ```bash
    switch-php 8.2
    php -v
    ```

- `switch-php-web <8.0|8.1|8.2|8.3|8.4> [site_path]`
  - Mengganti baris `fastcgi_pass` pada config Nginx agar memakai socket FPM versi yang dipilih.
  - Default `site_path`: `/etc/nginx/sites-available/app.conf`.
  - Contoh:
    ```bash
    switch-php-web 8.1                      # ubah socket ke php8.1-fpm
    switch-php-web 8.4 /path/to/site.conf   # ubah di file site tertentu
    sudo nginx -t && sudo systemctl reload nginx
    ```

## Verifikasi
- PHP CLI:
  ```bash
  php -v
  ```
- PHP‑FPM/Nginx:
  ```bash
  sudo nginx -t
  systemctl status nginx
  curl -I http://localhost
  ```
- MySQL:
  ```bash
  systemctl status mysql
  mysql --version
  ```

## File & Service yang Dibuat/Diubah
- Nginx:
  - Config vhost: `/etc/nginx/sites-available/app.conf`
  - Symlink: `/etc/nginx/sites-enabled/app.conf`
- Web root:
  - `APP_ROOT/public/index.php` (phpinfo awal bila belum ada)
- Helper:
  - `/usr/local/bin/switch-php`
  - `/usr/local/bin/switch-php-web`
- Services:
  - `php*-fpm` di-enable & start
  - `nginx` di-enable & restart
  - `mysql` di-enable & start

## Troubleshooting
- PPA Ondřej gagal ditambahkan atau APT error:
  - Pastikan `software-properties-common` terpasang (dipasang otomatis oleh script) dan coba `sudo apt update` ulang.
- Socket FPM tidak ditemukan saat `switch-php-web`:
  - Pastikan layanan `php<versi>-fpm` aktif: `systemctl status php8.2-fpm`.
- `nginx -t` error setelah ganti versi:
  - Jalankan kembali `switch-php-web <versi-lain>` lalu `sudo nginx -t` dan `sudo systemctl reload nginx`.
- Port 80 terpakai:
  - Hentikan layanan lain (mis. Apache) atau ubah port Nginx.

## Keamanan & Catatan Produksi
- Permission web root diatur ke `$USER:www-data` (775/664). Sesuaikan kebutuhan produksi (umumnya lebih ketat dan CI/CD terkontrol).
- Untuk domain publik, set `server_name` yang sesuai dan tambahkan TLS (mis. Certbot/Let’s Encrypt).
- URL paket MySQL APT bisa berubah di masa depan—sesuaikan bila perlu.

## Lisensi
Gunakan bebas. Harap sertakan atribusi link repo bila dibagikan ulang.

