# Jurnal Proses — Tugas 11

## Pemilihan skenario otomasi
- Skenario dipilih & alasan: Backup otomatis (`/data` ke `/backup`) dengan *timestamp* dan *error handling*, karena merepresentasikan kebutuhan otomasi operasional server IaaS yang paling umum dan hasilnya mudah diverifikasi secara langsung melalui file backup dan log.

## Penjelasan Fungsi Tiap Bagian `provision.sh`
- `set -uo pipefail`: Mencegah variabel yang belum didefinisikan digunakan diam-diam dan memastikan kegagalan pada *pipe* terdeteksi.
- Fungsi `log()`: Menambahkan *timestamp* pada setiap pesan dan menyimpannya ke `/var/log/automation.log` menggunakan `tee -a`. Jika baris ini dihapus, proses tetap berjalan namun tidak ada jejak audit di file log.
- Pengecekan `if [ ! -d "$SOURCE_DIR" ]`: Menangani kondisi ketika folder `/data` tidak ada. Jika baris validasi ini dihapus, perintah `rsync`/`cp` akan langsung gagal dengan pesan *error* mentah tanpa catatan terstruktur di log.
- Perintah `rsync -a` (dengan *fallback* `cp -a`): Menyalin isi `/data` ke folder baru `/backup/backup-<timestamp>` agar backup lama tidak tertimpa.

## Bukti otomasi berjalan
- Ringkasan hasil (detail lengkap di folder `bukti/bukti-modul-inti.png`):
  - **Uji Error Handling:** Saat `/data` belum ada, log mencatat `[ERROR] Folder sumber /data tidak ditemukan. Backup dibatalkan.`
  - **Uji Backup Sukses:** Setelah `/data` diisi file contoh dan `bash /opt/provision/provision.sh` dijalankan, folder `/backup/backup-<timestamp>` terbentuk lengkap dengan salinan file, dan `/var/log/automation.log` mencatat status `[SUCCESS]`.

## Kendala saat build/run
- Anggota 1 (Dockerfile): dengan ENTRYPOINT bawaan skeleton (`["./provision.sh"]`), tes wajib `docker run --rm foodgo-custom-vm which cron` tidak pernah selesai. Argumen `which cron` diabaikan, `provision.sh` jalan, lalu container tertahan di `tail -f` (uji E13). ENTRYPOINT kami sekarang memeriksa argumen lebih dulu: tanpa argumen ia menjalankan `provision.sh`, dengan argumen ia menjalankan perintah itu.
- Anggota 1 (Dockerfile): job cron mencatat jam dalam UTC walaupun image sudah punya `ENV TZ=Asia/Jakarta`, karena cron tidak meneruskan environment container ke job-nya (uji E04). Kami mengarahkan `/etc/localtime` ke `Asia/Jakarta`, sehingga shell biasa dan job cron sama-sama memakai WIB.
- Anggota 1 (Dockerfile): dua dugaan kami salah saat diuji. Menghapus `cron` dari daftar paket tidak membuat `cron` hilang, karena `logrotate` ikut menariknya sebagai dependency (E02). Menghapus `DEBIAN_FRONTEND` juga tidak membuat build macet (E03). Komentar di Dockerfile sudah kami sesuaikan dengan hasil uji.
- Anggota 1 (Dockerfile): saat uji E03 diulang, pertanyaan tzdata tidak muncul lagi di log build. Ternyata BuildKit memakai layer dari cache build sebelumnya (log hanya menulis `CACHED`), walaupun image hasil uji pertama sudah dihapus. Cache build disimpan terpisah dari image, jadi uji yang perlu membaca output build harus memakai `docker build --no-cache`. Perbandingan build E03 dengan dan tanpa cache ada di bagian E03 pada `bukti/anggota1-uji-hapus-baris.log`.
- ...

## Bukti otomasi berjalan
- Ringkasan hasil (detail lengkap di folder bukti/): ...
- Validasi image (Anggota 1): `which cron` menghasilkan `/usr/sbin/cron`, `curl` berhasil menghubungi https://example.com (HTTP 200), `rsync` menyalin `/data` ke folder backup bertimestamp, dan daemon `cron` menjalankan job uji di menit berikutnya. Log: `bukti/anggota1-build.log`, `bukti/anggota1-validasi-image.log`, `bukti/anggota1-uji-hapus-baris.log`.

## Penjelasan Dockerfile dan uji hapus baris (Anggota 1)

### Fungsi tiap bagian

| Bagian Dockerfile | Fungsi |
|---|---|
| `FROM ubuntu:22.04` | Base OS penuh. Padanannya di cloud: memilih AMI Ubuntu 22.04 saat membuat instance. |
| `LABEL` | Nama dan deskripsi image, terlihat lewat `docker image inspect`. |
| `ARG DEBIAN_FRONTEND=noninteractive` | Mencegah apt dan debconf bertanya selama build. Ditulis sebagai `ARG` agar tidak ikut ke container yang berjalan. |
| `ENV TZ=Asia/Jakarta` | Zona waktu untuk shell dan proses yang mewarisi environment container. |
| `apt-get update` | Mengunduh daftar paket. Image ubuntu:22.04 tidak membawa daftar ini sama sekali. |
| `apt-get install -y --no-install-recommends ...` | Memasang `cron`, `curl`, `rsync`, `logrotate`, `ca-certificates`, dan `tzdata` tanpa paket rekomendasi. |
| `ln -snf ... /etc/localtime` dan `/etc/timezone` | Menjadikan WIB sebagai zona waktu sistem, yang juga dipakai job cron walaupun cron tidak membaca `ENV TZ`. |
| `rm -rf /var/lib/apt/lists/*` | Membuang daftar paket (79 MB) yang tidak dibutuhkan lagi setelah instalasi. |
| `useradd ... foodgo`, `mkdir -p /data /backup`, `chown` | Membuat akun operator dan folder kerja untuk skenario backup. |
| `WORKDIR /opt/provision` | Folder tujuan `provision.sh`; perintah sesudahnya berjalan dari folder ini. |
| `COPY provision.sh .` | Menyalin skrip otomasi dari repo ke image. |
| `sed -i 's/\r$//'` dan `chmod +x` | Membuang CRLF dan memberi bit executable pada skrip. |
| `ENTRYPOINT [...]` | Tanpa argumen, menjalankan `provision.sh` saat container start. Dengan argumen, menjalankan argumen itu, misalnya `which cron` atau `bash`. |

### Uji hapus baris

Setiap uji memakai salinan Dockerfile dengan satu perubahan, dibangun sebagai image `foodgo-exp:*`, lalu dijalankan. Perintah dan output lengkapnya ada di `bukti/anggota1-uji-hapus-baris.log`.

| Uji | Yang dihapus atau diubah | Dugaan awal | Hasil |
|---|---|---|---|
| E01 | `apt-get update` | Build gagal | Build gagal (exit 100): `E: Unable to locate package cron`. |
| E02 | `cron` dari daftar paket | `which cron` gagal | Dugaan meleset. `which cron` tetap menemukan `/usr/sbin/cron`, karena `logrotate` mewajibkan `cron \| anacron \| cron-daemon \| systemd-sysv` sehingga apt memasang `cron` otomatis. `which cron` baru gagal (exit 1) setelah `cron` dan `logrotate` sama-sama dihapus (E02b). |
| E03 | `ARG DEBIAN_FRONTEND=noninteractive` | Build macet menunggu input | Dugaan meleset. Build tetap selesai. debconf gagal membuka frontend Dialog dan Readline, jatuh ke Teletype, mencetak pertanyaan `Geographic area:` tanpa ada yang menjawab, lalu tzdata memakai default `'/UTC'`. Zona waktu akhir tetap WIB hanya karena baris `ln -snf` berjalan sesudahnya. |
| E04 | `ln -snf ... /etc/localtime` | Jam di log cron salah | Shell biasa tetap WIB berkat `ENV TZ`, tapi job cron mencetak jam UTC (7 jam di belakang WIB) karena `/etc/localtime` menunjuk `Etc/UTC` dan cron tidak meneruskan `TZ` ke job. |
| E05 | `rm -rf /var/lib/apt/lists/*` | Image membesar | `/var/lib/apt/lists` berisi 79 MB. Ukuran terkompresi image naik dari 34 MB ke 89,6 MB, dan pemakaian disk dari 139 MB ke 277 MB. |
| E06 | `--no-install-recommends` | Image jauh lebih besar | Efeknya kecil: hanya 3 paket tambahan (`libldap-common`, `libsasl2-modules`, `publicsuffix`), dan pemakaian disk naik dari 139 MB ke 140 MB. |
| E07 | `useradd` | Build gagal | Build gagal di `chown: invalid user: 'foodgo:foodgo'`. |
| E08 | `WORKDIR /opt/provision` | Skrip tidak ditemukan | `COPY` menaruh skrip di `/provision.sh` dan folder `/opt/provision` tidak pernah dibuat, jadi container berhenti dengan exit 127 (`No such file or directory`). |
| E09 | `COPY provision.sh .` | Build gagal | Build gagal di `sed: can't read provision.sh: No such file or directory`. |
| E10 | `chmod +x`, file di konteks build bermode 644 | Container gagal start | Container berhenti dengan exit 126 (`Permission denied`). Dengan file bermode 755 seperti di repo sekarang (E10b), container tetap jalan karena `COPY` mempertahankan mode file. `chmod` menjadi pengaman kalau bit executable hilang, misalnya pada skrip yang di-commit dari Windows. |
| E11 | Baris `sed`, file disimpan dengan CRLF | Error bad interpreter | Container berhenti dengan exit 126: `/bin/bash^M: bad interpreter`. Dengan baris `sed` (E11b), file CRLF yang sama berjalan normal. |
| E12 | Baris `ENTRYPOINT` | `provision.sh` tidak jalan | Image mewarisi `CMD ["/bin/bash"]` dari ubuntu. Tanpa terminal, bash langsung selesai (exit 0) dengan log kosong, jadi otomasi tidak pernah jalan. |
| E13 | ENTRYPOINT skeleton `["./provision.sh"]` | `which cron` tidak dieksekusi | Argumen `which cron` diabaikan. Container menjalankan provisioning lalu tertahan di `tail -f`. Dengan ENTRYPOINT kami, perintah yang sama langsung mencetak `/usr/sbin/cron` lalu keluar. |
| E14 | `FROM alpine:3.22` | Build gagal | Build gagal di `/bin/sh: apt-get: not found`, karena Alpine memakai `apk`. |

### Catatan untuk anggota lain

- Skrip ada di `/opt/provision/provision.sh`. Pakai path absolut ini di crontab; contoh di instruction.md memakai `/provision.sh`, yang tidak ada di image.
- Jangan menambah `CMD` di Dockerfile, termasuk contoh `CMD service cron start && tail -f ...` di spesifikasi Anggota 3. ENTRYPOINT kami menganggap argumen apa pun sebagai perintah pengganti, jadi `provision.sh` tidak akan jalan. Perintah penjaga container (`cron -f` atau `tail -f`) cukup ditaruh di akhir `provision.sh`, sesuai tabel pembagian tugas.
- `provision.sh` akan dipanggil dengan dua cara: sekali oleh ENTRYPOINT saat container menyala, lalu berulang oleh cron. Kalau cron memanggil file yang sama, bagian `tail -f` atau `cron -f` di akhir skrip harus dilewati saat dipanggil cron. Tanpa itu, setiap menit muncul satu proses baru yang tidak pernah selesai.
- `/backup` sengaja tidak dijadikan `VOLUME`. Folder yang menjadi titik mount tidak bisa dihapus dari dalam container (`rm: cannot remove '/backup': Device or resource busy`), padahal uji gagal Anggota 4 mungkin perlu menghapusnya. Di image kami, `rm -rf /backup` berhasil.
- Zona waktu sistem sudah WIB, termasuk untuk job cron, jadi `date` di skrip langsung menghasilkan jam WIB.
- Paket yang tersedia: `cron`, `curl`, `rsync`, `logrotate`, `ca-certificates`, `tzdata`, ditambah `ps`, `pgrep`, dan `service` bawaan ubuntu:22.04. Kalau skenario butuh paket lain, tambahkan ke daftar `apt-get install` yang sama.

## Log Penggunaan AI (Level 2)

> Wajib diisi sesuai kebijakan Level 2 di [`../RUBRIK-UMUM.md`](../RUBRIK-UMUM.md). Tulis "Tidak memakai AI" pada baris pertama jika memang tidak dipakai. Hanya untuk brainstorming ide/outline — bukan untuk kode/analisis/teks akhir.

| Tanggal | Tool AI | Prompt yang diberikan | Ringkasan saran/ide AI | Bagaimana diolah jadi tulisan/kode sendiri |
|---|---|---|---|---|
| ... | ... | ... | ... | ... |
