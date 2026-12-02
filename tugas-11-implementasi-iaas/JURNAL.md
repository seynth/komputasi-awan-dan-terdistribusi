# Jurnal Proses — Tugas 11

## Pemilihan skenario otomasi
- Skenario dipilih & alasan: Backup otomatis (`/data` ke `/backup`) dengan *timestamp* dan *error handling*, karena merepresentasikan kebutuhan otomasi operasional server IaaS yang paling umum dan hasilnya mudah diverifikasi secara langsung melalui file backup dan log.

## Penjelasan Fungsi Tiap Bagian `provision.sh`
- `set -uo pipefail`: Mencegah variabel yang belum didefinisikan digunakan diam-diam dan memastikan kegagalan pada *pipe* terdeteksi.
- Fungsi `log()`: Menambahkan *timestamp* pada setiap pesan dan menyimpannya ke `/var/log/automation.log` menggunakan `tee -a`. Jika baris ini dihapus, proses tetap berjalan namun tidak ada jejak audit di file log.
- Pengecekan `if [ ! -d "$SOURCE_DIR" ]`: Menangani kondisi ketika folder `/data` tidak ada. Jika baris validasi ini dihapus, perintah `rsync`/`cp` akan langsung gagal dengan pesan *error* mentah tanpa catatan terstruktur di log.
- Perintah `rsync -a` (dengan *fallback* `cp -a`): Menyalin isi `/data` ke folder baru `/backup/backup-<timestamp>` agar backup lama tidak tertimpa.
- Modul scheduler (fungsi `setup_logrotate`, `setup_cron`, `start_cron`, `keep_alive`, `shutdown`, `acquire_lock`, `detect_mode`): lihat bagian "Penjelasan modul scheduler dan uji hapus baris (Anggota 3)" di bawah.

## Bukti otomasi berjalan
- Ringkasan hasil (detail lengkap di folder `bukti/bukti-modul-inti.png`):
  - **Uji Error Handling:** Saat `/data` belum ada, log mencatat `[ERROR] Folder sumber /data tidak ditemukan. Backup dibatalkan.`
  - **Uji Backup Sukses:** Setelah `/data` diisi file contoh dan `bash /opt/provision/provision.sh` dijalankan, folder `/backup/backup-<timestamp>` terbentuk lengkap dengan salinan file, dan `/var/log/automation.log` mencatat status `[SUCCESS]`.

## Kendala saat build/run
- Anggota 1 (Dockerfile): dengan ENTRYPOINT bawaan skeleton (`["./provision.sh"]`), tes wajib `docker run --rm foodgo-custom-vm which cron` tidak pernah selesai. Argumen `which cron` diabaikan, `provision.sh` jalan, lalu container tertahan di `tail -f` (uji E13). ENTRYPOINT kami sekarang memeriksa argumen lebih dulu: tanpa argumen ia menjalankan `provision.sh`, dengan argumen ia menjalankan perintah itu.
- Anggota 1 (Dockerfile): job cron mencatat jam dalam UTC walaupun image sudah punya `ENV TZ=Asia/Jakarta`, karena cron tidak meneruskan environment container ke job-nya (uji E04). Kami mengarahkan `/etc/localtime` ke `Asia/Jakarta`, sehingga shell biasa dan job cron sama-sama memakai WIB.
- Anggota 1 (Dockerfile): dua dugaan kami salah saat diuji. Menghapus `cron` dari daftar paket tidak membuat `cron` hilang, karena `logrotate` ikut menariknya sebagai dependency (E02). Menghapus `DEBIAN_FRONTEND` juga tidak membuat build macet (E03). Komentar di Dockerfile sudah kami sesuaikan dengan hasil uji.
- Anggota 1 (Dockerfile): saat uji E03 diulang, pertanyaan tzdata tidak muncul lagi di log build. Ternyata BuildKit memakai layer dari cache build sebelumnya (log hanya menulis `CACHED`), walaupun image hasil uji pertama sudah dihapus. Cache build disimpan terpisah dari image, jadi uji yang perlu membaca output build harus memakai `docker build --no-cache`. Perbandingan build E03 dengan dan tanpa cache ada di bagian E03 pada `bukti/anggota1-uji-hapus-baris.log`.
- Anggota 3 (scheduler): `provision.sh` harus melayani tiga pemanggil: `ENTRYPOINT` saat boot, cron setiap menit, dan uji manual `bash /opt/provision/provision.sh` milik Anggota 2. Kalau tanpa argumen skrip selalu masuk mode boot, uji manual Anggota 2 akan tertahan di `tail -F` dan cron akan menumpuk proses yang tidak pernah selesai. Solusinya: mode `boot`/`run` lewat argumen, dan tanpa argumen skrip memilih `boot` hanya jika ia PID 1. Job cron tetap memanggil `run` secara eksplisit.
- Anggota 3 (scheduler): contoh di instruction.md (`echo "* * * * * root /provision.sh"` dan `CMD service cron start && tail -f ...`) tidak cocok dengan image kami: skripnya ada di `/opt/provision/provision.sh`, dan `CMD` akan dianggap perintah pengganti oleh ENTRYPOINT Anggota 1. Jadwal cron ditulis oleh `provision.sh` sendiri saat boot, memakai path absolut dari `readlink -f "$0"`, dan penjaga container (`tail -F`) ada di akhir skrip.
- Anggota 3 (scheduler): pada versi pertama, pesan "Sinyal stop diterima" tercetak dua kali di output. Penyebabnya, `log()` menulis ke layar lewat `tee` dan `tail -F` yang masih hidup ikut mencetak baris yang sama dari file log. Sekarang `shutdown` mematikan `tail` lebih dulu, dan pesan "VM siap" ditulis sebelum `tail` dimulai.
- Anggota 3 (scheduler): dengan `docker run --init`, PID 1 adalah `docker-init` (tini) dan `provision.sh` hanya anaknya, sehingga deteksi "saya PID 1" gagal dan container akan keluar setelah satu kali backup. `detect_mode` sekarang juga memilih `boot` bila induknya PID 1 dan PID 1 bernama `docker-init` atau `tini`.
- ...

## Bukti otomasi berjalan
- Ringkasan hasil (detail lengkap di folder bukti/): ...
- Validasi image (Anggota 1): `which cron` menghasilkan `/usr/sbin/cron`, `curl` berhasil menghubungi https://example.com (HTTP 200), `rsync` menyalin `/data` ke folder backup bertimestamp, dan daemon `cron` menjalankan job uji di menit berikutnya. Log: `bukti/anggota1-build.log`, `bukti/anggota1-validasi-image.log`, `bukti/anggota1-uji-hapus-baris.log`.
- Scheduler: container dibiarkan berjalan tanpa perintah manual, dan cron memicu `provision.sh run` di awal setiap menit sehingga folder `/backup/backup-<timestamp>` bertambah satu per menit. Rotasi paksa `logrotate -f` menghasilkan `automation.log.1` dan pencatatan berlanjut di file baru, `flock` melewati giliran saat kunci dipegang proses lain, dan `docker stop` selesai dalam 0,3 detik dengan exit code 0. Waktu di kolom `ls -l /backup` sama semua karena `rsync -a` ikut menyalin waktu modifikasi folder `/data`; waktu backup dibaca dari nama foldernya. Container juga bisa di-restart dan cron menyala lagi seperti VM yang di-reboot. Log: `bukti/anggota3-uji-scheduler.log`, `bukti/anggota3-uji-hapus-baris.log` (dibuat oleh `bukti/anggota3-uji-scheduler.ps1`).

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

## Penjelasan modul scheduler dan uji hapus baris

### Fungsi tiap bagian

| Bagian `provision.sh` | Fungsi |
|---|---|
| Variabel `SCRIPT_PATH`, `CRON_FILE`, `CRON_SCHEDULE`, `ERR_LOG`, `LOGROTATE_CONF`, `LOCK_FILE` | Semua lokasi dan jadwal di satu tempat. `SCRIPT_PATH` memakai `readlink -f "$0"` agar crontab selalu berisi path absolut. `CRON_SCHEDULE` bisa diganti lewat `docker run -e`. |
| `acquire_lock` | Membuka file kunci di file descriptor 9 lalu `flock -n`. Kalau kunci sedang dipegang backup sebelumnya, run ini dicatat `[WARN]` dan dilewati. Kunci lepas sendiri saat proses selesai. |
| `setup_logrotate` | Menulis aturan rotasi untuk `automation.log` dan `automation-error.log`: harian atau saat lebih dari 1 MB, simpan 7 arsip, kompres arsip lama, lalu buat file kosong baru (`create`). |
| `setup_cron` | Memeriksa `CRON_SCHEDULE` berisi 5 kolom, lalu menulis `/etc/cron.d/foodgo-backup` berisi `SHELL`, `PATH`, job backup setiap menit (`provision.sh run`), dan job logrotate setiap jam. File dibuat milik root dengan mode 0644 sesuai syarat cron. |
| `start_cron` | Memastikan binary `cron` ada, tidak menyalakan dua kali kalau cron sudah jalan, membuang pidfile sisa `docker restart`, lalu menyalakan daemon cron. |
| `shutdown` | Handler sinyal: mematikan `tail` dan `cron`, mencatat pesan, lalu `exit 0`. |
| `keep_alive` | Memasang `trap shutdown TERM INT`, menjalankan `tail -n 0 -F` ke log otomasi di background, lalu `wait`. PID 1 tetap hidup selama `tail` hidup, dan `wait` membuat bash bisa langsung menjalankan trap saat sinyal datang. |
| `boot` | Urutan saat VM menyala: logrotate, cron, nyalakan cron, backup pertama (`provision.sh run` sebagai proses terpisah agar kuncinya lepas), lalu `keep_alive`. |
| `run_once` | Satu kali backup: ambil kunci, lalu `run_backup` milik Anggota 2. Exit code mengikuti hasil backup. |
| `detect_mode` dan `case` di akhir | Argumen `boot`/`run` dipakai kalau ada. Tanpa argumen: `boot` jika skrip ini PID 1 (atau anak dari `docker-init`/`tini`), selain itu `run`. |

### Uji hapus baris

Setiap uji memakai salinan `provision.sh` dengan satu perubahan, dibangun sebagai image `foodgo-a3exp:*`, diisi dua file contoh di `/data`, lalu dibiarkan berjalan sekitar 130 detik bersama container pembanding (provision.sh asli). Perintah dan output lengkapnya ada di `bukti/anggota3-uji-hapus-baris.log`. S03 dan S04 juga sudah dicoba lebih dulu di luar Docker dengan `unshare --pid` (bash sebagai PID 1 di namespace baru), dan perilakunya sama.

| Uji | Yang dihapus atau diubah | Dugaan awal | Hasil |
|---|---|---|---|
| S01 | `chmod 0644` diganti `chmod 0664` (file cron group-writable) | Cron tetap jalan | Dugaan meleset. Cron menolak file jadwal yang group-writable, jadi hanya ada 1 `[SUCCESS]` (backup saat boot) dan tidak ada backup dari cron. Tidak ada pesan error sama sekali, karena cron melapor ke syslog yang tidak ada di container. |
| S01b | Baris `chmod 0644` dihapus | Cron menolak file | Dugaan meleset. File tetap bermode `-rw-r--r--` karena umask bawaan 022 sudah membuang izin tulis group/other, jadi cron tetap jalan. `chmod` dipertahankan sebagai pengaman kalau umask berbeda. |
| S02 | `start_cron \|\| exit 1` | Tidak ada backup otomatis | `pgrep -a cron` tidak menemukan apa pun (exit 1). File jadwal ada dan container tetap hidup, tapi hanya ada 1 backup (saat boot). Kegagalan ini tidak kelihatan dari `docker ps`. |
| S03 | `keep_alive` di fungsi `boot` | Container berhenti | Container `Exited (0)` sesaat setelah backup pertama. Saat PID 1 keluar, kernel mematikan semua proses lain di namespace, termasuk daemon cron, jadi tidak ada giliran cron sama sekali. |
| S04 | `trap shutdown TERM INT` | `docker stop` lambat | Backup otomatis tetap jalan normal (3 `SUCCESS`). Saat dihentikan, `docker stop` butuh 3,2 detik. `docker events` menunjukkan SIGTERM dikirim pukul 21:34:02,12 dan diabaikan PID 1, lalu SIGKILL dikirim tepat 3 detik kemudian dan container mati dengan exit code 137; pesan shutdown tidak muncul di log. Dengan trap, container mati 0,2 detik setelah SIGTERM dengan exit code 0, tanpa SIGKILL. Dokumentasi Docker menyebut masa tunggu default 10 detik, tapi di Docker Desktop kami terukur 3 detik. |
| S05 | Job cron memanggil `provision.sh boot`, bukan `run` | Proses menumpuk | Setelah dua giliran cron sudah ada 3 proses `tail` (1 dari boot + 1 per giliran cron). Setiap giliran menjalankan boot ulang yang berakhir di `tail -F` dan tidak pernah selesai, jadi jumlahnya terus naik satu per menit. |
| S06 | Baris `SHELL=` dan `PATH=` di file cron | Job gagal karena perintah tidak ditemukan | Dugaan meleset. Backup tetap berjalan, karena PATH bawaan cron (`/usr/bin:/bin`) sudah memuat `flock`, `rsync`, dan `tail`, sedangkan `logrotate` dipanggil dengan path absolut. Baris itu tetap dipertahankan supaya job tidak bergantung pada default cron. |
| S07 | `acquire_lock \|\| exit 0` | Backup bentrok tidak dicegah | Kunci dipegang proses lain selama uji, tapi backup tetap jalan setiap menit tanpa `[WARN]`. Di container pembanding, kondisi yang sama menghasilkan `[WARN] Backup sebelumnya masih berjalan` (bagian 5 log scheduler). |

## Penjelasan modul reporting dan uji hapus baris (Anggota 4)

### Fungsi tiap bagian

| Bagian `provision.sh` | Fungsi |
|---|---|
| Variabel `REPORT_FILE`, `FAIL_COUNT_FILE`, `ALERT_THRESHOLD`, `LAST_ERROR` | Menentukan lokasi file laporan alert (`/var/log/alert_report.txt`), file penyimpanan counter gagal beruntun (`/run/foodgo-fail.count`), ambang eskalasi kritis (default `3` kali), dan penampung alasan error terakhir. |
| Pengisian `LAST_ERROR` di `run_backup()` | Menyimpan penyebab spesifik kegagalan (folder `/data` tidak ditemukan, `/data` kosong, `mkdir -p` gagal, atau `rsync`/`cp` gagal) sebelum mengembalikan exit code `1`. |
| Pembaruan `setup_logrotate()` | Menambahkan `${REPORT_FILE}` ke daftar file yang dirotasi agar `/var/log/alert_report.txt` ikut terkompresi dan dibatasi maksimal 7 arsip seperti `automation.log`. |
| `write_report()` | Memastikan direktori laporan tersedia lalu menambahkan entri baru ber-timestamp WIB ke `/var/log/alert_report.txt` menggunakan mode append (`>>`). |
| `handle_reporting()` | Membaca angka gagal sebelumnya dari `/run/foodgo-fail.count`. Jika backup gagal, menaikkan counter `+1`, menulis `[ALERT]` beserta alasan error, dan menulis `[CRITICAL]` bila mencapai `ALERT_THRESHOLD`. Jika backup kembali berhasil setelah sebelumnya gagal, menulis `[RECOVERY]` dan me-reset counter ke `0`. |
| `check_status()` & mode `status` | Membaca log otomasi, file laporan alert, dan file counter untuk mencetak ringkasan status terakhir (`SUKSES` atau `GAGAL`), total eksekusi sukses/error, serta 5 baris alert terakhir lewat `provision.sh status`. |
| Pemanggilan di `run_once()` | Memeriksa hasil eksekusi `run_backup()` dan meneruskan status `0` atau `1` ke `handle_reporting()` sehingga reporting aktif baik saat boot, cron otomatis, maupun uji manual. |

### Uji hapus baris

Setiap uji memakai salinan `provision.sh` dengan satu perubahan di dalam container sementara (`docker run --rm`), lalu dibandingkan terhadap `BASELINE` (`provision.sh` asli: 3x gagal menghasilkan `1x`, `2x`, `3x`, `[CRITICAL]`, dan 1x sukses menghasilkan `[RECOVERY]` dengan status akhir `SUKSES`). Perintah, diff, dan output lengkap tersimpan di `bukti/anggota4-uji-hapus-baris.log`.

| Uji | Yang dihapus atau diubah | Dugaan awal | Hasil |
|---|---|---|---|
| R01 | Hapus `echo "$new_count" > "$FAIL_COUNT_FILE"` di `handle_reporting()` | Counter gagal tidak tersimpan antar-proses | Terbukti. File `/run/foodgo-fail.count` tidak pernah dibuat (`No such file or directory`, exit 2). Ketiga kegagalan beruntun tercatat `(gagal berturut-turut: 1x)` semua dan `[CRITICAL]` tidak pernah terpicu. |
| R02 | Hapus `echo 0 > "$FAIL_COUNT_FILE"` (reset counter saat sukses) | Status tidak kembali normal setelah backup pulih | Terbukti. Setelah 2x gagal lalu 2x sukses, pesan `[RECOVERY]` tercetak berulang di setiap eksekusi sukses, dan `provision.sh status` tetap keliru melaporkan `Status Terakhir : GAGAL (gagal berturut-turut: 2x)` walau `Total Backup Sukses: 2`. |
| R03 | Hapus semua baris pengisian `LAST_ERROR="..."` di `run_backup()` | Alert tetap tercatat tapi tanpa alasan spesifik | Terbukti. Counter tetap naik (`1x`, `2x`), tetapi isi alert jatuh ke nilai fallback `Penyebab tidak diketahui` untuk skenario `/data` kosong maupun `/data` dihapus. |
| R04 | Hapus pemanggilan `handle_reporting 1` di `run_once()` | Kegagalan backup tidak masuk ke laporan alert | Terbukti. `automation.log` tetap mencatat 2 `[WARN]`, tetapi `/var/log/alert_report.txt` tidak pernah terbuat (exit 2) dan `provision.sh status` menampilkan `Status Terakhir : BELUM ADA EKSEKUSI`. |
| R05 | Ubah append `>>` menjadi overwrite `>` di `write_report()` | Riwayat alert sebelumnya tertimpa | Terbukti. Setelah 3x gagal, hanya tersisa 1 baris (`[CRITICAL]`) di `/var/log/alert_report.txt` (`wc -l` = 1), sehingga jejak 3 baris `[ALERT]` beserta penyebab errornya hilang. |
| R06 | Hapus cabang `status) check_status ;;` di `case "$MODE"` | Perintah `provision.sh status` ditolak | Terbukti. Menjalankan `provision.sh status` gagal dengan pesan `Pemakaian: /opt/provision/provision.sh [boot\|run\|status]` dan exit code `2`. |
| R07 | Hapus `${REPORT_FILE}` dari konfigurasi `setup_logrotate()` \vert{} `alert_report.txt` tidak ikut dirotasi \vert{} Terbukti. Saat `logrotate -f` dijalankan, `automation.log` terotasi menjadi `automation.log.1` (759 B), sementara `alert_report.txt` tetap utuh (96 B) tanpa arsip `.1`. Pada baseline, keduanya terotasi menjadi file baru 0 B dan arsip `.1`. \vert{}  ### Bukti & kendala pengujian (Anggota 4)  - **Kendala simulasi gagal tujuan `/backup`:** Menghapus folder `/backup` (`rm -rf /backup`) tidak memicu kegagalan karena `run_backup()` menjalankan `mkdir -p "$target_dir"` yang otomatis membuat ulang `/backup` sebagai root. Solusinya, simulasi disk penuh diuji dengan me-mount `tmpfs` berkapasitas 4 KB pada `/backup` (`--mount type=tmpfs,destination=/backup,tmpfs-size=4096`) dan menyalin file 10 KB sehingga `rsync` gagal dengan error `No space left on device (28)` dan tertangkap oleh modul reporting.
- **Ringkasan bukti (`bukti/anggota4-uji-reporting.log`):**
  1. Saat boot awal dan cron menit berikutnya dengan `/data` kosong, `alert_report.txt` mencatat `[ALERT]` beruntun hingga memicu `[CRITICAL] Backup gagal 3x berturut-turut!`.
  2. Setelah `/data` dihapus (`rm -rf /data`), eksekusi berikutnya mencatat `[ALERT] Backup Gagal: Folder sumber /data tidak ditemukan (gagal berturut-turut: 4x)` beserta `[CRITICAL]`.
  3. Pada uji `tmpfs` 4 KB di `/backup`, kegagalan `rsync` tercatat sebagai `[ALERT] Backup Gagal: Proses rsync gagal saat menyalin ke /backup/backup-...`.
  4. Setelah `/data` dibuat kembali dan diisi `/data/order.txt`, eksekusi berikutnya mencatat `[RECOVERY] Backup kembali normal setelah 4x gagal berturut-turut.` dan `provision.sh status` menampilkan `Status Terakhir : SUKSES`.

---

### Catatan untuk anggota lain

- Anggota 4 (reporting): panggil fungsi reporting dari `run_once`, sesudah `run_backup`, memakai exit code-nya. Jangan menaruhnya di `boot`, karena `boot` hanya berjalan sekali. Kalau ingin `alert_report.txt` ikut dirotasi, tambahkan path-nya ke baris pertama blok di `setup_logrotate`.
- Uji manual tetap `bash /opt/provision/provision.sh` (otomatis mode `run`). Untuk memaksa, pakai `provision.sh run` atau `provision.sh boot`.
- Uji cron tidak perlu membangun ulang image untuk mengganti jadwal: `docker run -d -e CRON_SCHEDULE="*/2 * * * *" foodgo-custom-vm`.

## Log Penggunaan AI (Level 2)

> Wajib diisi sesuai kebijakan Level 2 di [`../RUBRIK-UMUM.md`](../RUBRIK-UMUM.md). Tulis "Tidak memakai AI" pada baris pertama jika memang tidak dipakai. Hanya untuk brainstorming ide/outline — bukan untuk kode/analisis/teks akhir.

| Tanggal | Tool AI | Prompt yang diberikan | Ringkasan saran/ide AI | Bagaimana diolah jadi tulisan/kode sendiri |
|---|---|---|---|---|
| ... | ... | ... | ... | ... |