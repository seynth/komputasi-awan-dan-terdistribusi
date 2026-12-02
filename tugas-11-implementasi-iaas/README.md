# Tugas 11 (Pekan 11) — Implementasi IaaS

**Materi terkait:** Infrastructure as a Service (IaaS).

## Studi Kasus

Sebuah perusahaan butuh **server Linux kustom** untuk menjalankan script otomasi internal (mis. backup rutin, pembersihan log, health check) dengan **biaya minimal**.

## Kenapa Docker, Bukan AWS/Azure Free Tier?

Materi IaaS biasanya diajarkan dengan provisioning VM sungguhan di AWS EC2/Azure Free Tier. Di kelas ini, kita **sengaja mengganti dengan Docker container** sebagai simulasi VM, supaya:
- Tidak ada risiko tidak sengaja kena biaya (VM cloud tetap bisa menagih walau "free tier" jika lupa dimatikan, kena data transfer, dsb).
- Tidak perlu kartu kredit/verifikasi identitas untuk daftar akun cloud.
- Semua bisa dikerjakan offline di laptop, kapan saja, tanpa kuota internet besar.

**Konsekuensi yang harus kalian sadari dan analisis** (bagian penting dari penilaian tugas ini): container Docker **bukan virtualisasi penuh** seperti VM sungguhan — container berbagi kernel dengan host, sedangkan VM (baik on-premise via VirtualBox maupun di cloud) punya kernel sendiri yang terisolasi penuh lewat hypervisor. Ini akan kalian bahas di bagian analisis.

## Tugas Kelompok

1. Buat `Dockerfile` yang mensimulasikan "VM Linux kustom" — mulai dari base image OS penuh (bukan `-slim`/`-alpine`), lalu install tools yang dibutuhkan skrip otomasi kalian (mis. `cron`, `rsync`, `curl`).
2. Tulis `provision.sh` — script Bash otomasi **perusahaan** yang benar-benar berguna, pilih salah satu skenario (atau buat versi kalian sendiri, jelaskan di README):
   - **Backup otomatis**: mem-backup sebuah folder ke folder lain terjadwal (pakai `cron`).
   - **Log rotation & cleanup**: menghapus/mengompres log lebih dari N hari.
   - **Health check**: mengecek periodik apakah sebuah service (mis. port tertentu) masih hidup, dan mencatat ke file log jika mati.
3. `Dockerfile` harus meng-copy `provision.sh` ke dalam image dan menjalankannya sebagai bagian dari startup container (simulasi: begitu "VM" menyala, otomasi langsung aktif — seperti *user data script* di EC2).
4. Buktikan otomasi benar-benar berjalan di dalam container (mis. tunjukkan file backup baru muncul, atau log rotation terjadi, atau health check mendeteksi service mati) — screenshot/log di `bukti/`.

## Cara Menjalankan

```bash
docker build -t foodgo-custom-vm .
docker run --rm -it foodgo-custom-vm
```

Tanpa argumen, container langsung menjalankan `/opt/provision/provision.sh`, seperti skrip user data yang jalan saat VM pertama kali menyala. Perintah yang ditulis setelah nama image dijalankan sebagai pengganti `provision.sh`, dan ini berguna untuk validasi atau debugging:

```bash
docker run --rm foodgo-custom-vm which cron   # cek tools, hasilnya /usr/sbin/cron
docker run --rm -it foodgo-custom-vm bash     # masuk ke shell "VM"
```

## Analisis yang Wajib Ditulis di `README.md`

1. Jelaskan mengapa skenario ini termasuk **IaaS** (bukan PaaS/SaaS) — kaitkan dengan siapa yang bertanggung jawab mengelola apa (OS, runtime, aplikasi) di model IaaS.
2. Jelaskan **perbedaan Docker container vs VM sungguhan** (isolasi kernel, overhead, use case mana yang lebih cocok untuk container vs VM) — dan kapan simulasi Docker ini **tidak cukup** merepresentasikan IaaS asli (mis. jika perusahaan butuh kernel Linux custom atau OS berbeda dari host).
3. Estimasi kasar: jika ini benar-benar di-deploy ke VM cloud (mis. AWS EC2 t2.micro Free Tier), instance seperti apa yang dibutuhkan dan berapa biayanya jika keluar dari batas free tier?

## Analisis 1: Mengapa skenario ini termasuk IaaS? (Anggota 1)

### Definisi yang kami pakai

NIST SP 800-145 (Mell & Grance, 2011) membedakan model layanan cloud dari lapisan mana yang masih dipegang konsumen. Pada IaaS, konsumen bisa menyediakan sendiri daya pemrosesan, storage, jaringan, dan sumber daya komputasi dasar lain, lalu menjalankan perangkat lunak apa saja di atasnya, termasuk sistem operasi. Konsumen tidak mengelola infrastruktur cloud di bawahnya, tetapi mengendalikan sistem operasi, storage, dan aplikasi yang di-deploy, ditambah kendali terbatas atas sebagian komponen jaringan seperti firewall host. Di PaaS, sistem operasi sudah dipegang provider, dan konsumen hanya mengatur aplikasi beserta lingkungan hosting-nya. Konsumen SaaS tinggal memakai aplikasi milik provider dan paling jauh mengubah pengaturan aplikasi untuk akunnya sendiri.

Shared Responsibility Model milik AWS memakai pembagian yang sama. Keamanan "of the cloud" ditanggung AWS, yaitu semua komponen dari host OS dan lapisan virtualisasi sampai keamanan fisik fasilitasnya, sedangkan keamanan "in the cloud" ditanggung pelanggan. Karena EC2 digolongkan sebagai IaaS, pelanggan EC2 wajib mengelola guest OS (termasuk update dan patch keamanannya), aplikasi dan utilitas yang ia pasang di instance, serta konfigurasi firewall bawaan AWS yang disebut security group.

### Pembagian tanggung jawab per lapisan

| Lapisan | On-premise | IaaS (EC2, simulasi ini) | PaaS | SaaS |
|---|---|---|---|---|
| Data: isi `/data`, hasil backup, log | Kami | Kami | Kami | Kami |
| Aplikasi: skrip otomasi `provision.sh` | Kami | Kami | Kami | Provider |
| Runtime dan tools: `cron`, `curl`, `rsync`, `logrotate` | Kami | Kami | Provider | Provider |
| Sistem operasi: Ubuntu 22.04, user, zona waktu, patch | Kami | Kami | Provider | Provider |
| Virtualisasi (hypervisor) | Kami | Provider | Provider | Provider |
| Server, storage, dan jaringan fisik | Kami | Provider | Provider | Provider |
| Gedung data center, listrik, pendingin | Kami | Provider | Provider | Provider |

Pada IaaS, batasnya ada di antara sistem operasi dan virtualisasi. Provider menyerahkan mesin virtual berisi image OS yang dipilih pelanggan, dan sejak mesin itu menyala, semua yang berjalan di atas hypervisor menjadi urusan pelanggan.

### Pekerjaan lapisan OS di Dockerfile kami

| Pekerjaan | Kalau di EC2 | Di simulasi ini |
|---|---|---|
| Memilih sistem operasi | Memilih AMI Ubuntu 22.04 | `FROM ubuntu:22.04` |
| Memasang runtime dan tools | `apt install` lewat SSH atau user data | `apt-get install cron curl rsync logrotate ca-certificates tzdata` |
| Mengatur zona waktu | `timedatectl set-timezone Asia/Jakarta` | symlink `/etc/localtime` ke `Asia/Jakarta` |
| Membuat akun dan direktori | `adduser`, `mkdir` | `useradd foodgo`, `mkdir -p /data /backup` |
| Mengatur hak akses | `chown`, `chmod`, sudoers | `provision.sh` milik root (mode 755); `/data` dan `/backup` milik `foodgo` |
| Menjalankan otomasi saat mesin menyala | Skrip user data (cloud-init) | `ENTRYPOINT` yang menjalankan `provision.sh` |
| Membuka port ke luar | Aturan security group | Opsi `-p` saat `docker run`; image ini tidak membuka port apa pun |

Provider dalam simulasi ini adalah Docker Engine dan laptop yang menjalankannya. Keduanya menyediakan CPU, memori, disk, jaringan, dan isolasi proses; tidak satu pun diatur di Dockerfile kami.

### Mengapa bukan PaaS atau SaaS

Di PaaS, provider yang memilih dan mem-patch sistem operasi serta runtime, dan tugas terjadwal biasanya memakai layanan bawaan platform, misalnya `cron.yaml` di Google App Engine atau add-on Heroku Scheduler. Pelanggan cukup mengunggah kode. Tugas ini meminta kami mengerjakan lapisan OS sendiri: memasang paket dengan `apt-get`, menjalankan daemon `cron`, membuat user Linux, dan mengatur zona waktu. Di antara tiga model layanan cloud, hanya IaaS yang menyerahkan pekerjaan semacam itu kepada pelanggan.

Dengan SaaS, kami tidak perlu menulis skrip sama sekali. Backup cukup memakai layanan sinkronisasi seperti Google Drive, dan health check cukup mendaftarkan URL ke layanan pemantau seperti UptimeRobot. Yang tersisa di sisi pelanggan hanya data dan pengaturan akun.

### Konsekuensinya bagi tim

Base image `ubuntu:22.04` yang kami pakai dibuat 17 November 2026, dan saat diuji pada 30 November 2026 sudah ada 4 paket di image kami (pustaka Kerberos seperti `libkrb5-3`) yang punya versi baru di repositori `jammy-security`. Memasang patch itu tugas kami: di VM sungguhan lewat `apt upgrade` berkala, di simulasi ini dengan membangun ulang image. Dukungan standar Ubuntu 22.04 berakhir pada 2027, jadi rencana pindah ke 24.04 pun harus kami susun sendiri.

Daemon `cron` butuh root, jadi container berjalan sebagai root, sama seperti pelanggan EC2 yang memegang akses root lewat `sudo`. Karena skrip di `/opt/provision` nantinya dieksekusi root lewat cron, kami membuatnya milik root dengan mode 755. Saat diuji, `su foodgo -c "echo tambahan >> /opt/provision/provision.sh"` ditolak dengan `Permission denied`, sehingga akun `foodgo` tidak bisa menyisipkan perintah ke skrip yang dijalankan root.

Di EC2, AWS memantau kesehatan hardware dan instance lewat status check, tapi tidak memeriksa apakah skrip kami berhasil. Kalau daemon `cron` berhenti atau backup gagal karena disk penuh, hanya sistem yang kami pasang sendiri yang bisa memberi tahu. Di proyek ini, tugas itu dipegang modul reporting buatan Anggota 4.

### Batas analogi: kernel berpindah ke sisi provider

Di EC2, guest OS mencakup kernel, jadi pelangganlah yang memasang update kernel lalu me-reboot instance. Image Docker hanya berisi userland Ubuntu, sedangkan kernelnya milik host. Di laptop yang kami pakai, `uname -r` dari dalam container menampilkan `7.3.6-3-cachyos`, yaitu kernel laptop itu sendiri, padahal `/etc/os-release` di container menyebut Ubuntu 22.04.5 LTS yang kernel bawaannya seri 5.15. Dalam simulasi ini, garis tanggung jawab bergeser satu lapis ke atas: update kernel dipegang pemilik host, sedangkan di IaaS sungguhan update kernel adalah tugas pelanggan. Perbedaan container dan VM dibahas lebih rinci di analisis Anggota 3.

Sumber dan bukti:
- Mell, P. & Grance, T. (2011). *The NIST Definition of Cloud Computing* (NIST SP 800-145). https://doi.org/10.6028/NIST.SP.800-145
- Amazon Web Services. *Shared Responsibility Model*. https://aws.amazon.com/compliance/shared-responsibility-model/
- Hasil uji image (tools, hak akses, zona waktu, kernel, paket yang menunggu patch): `bukti/anggota1-validasi-image.log`

## Struktur Submission

```
tugas-11-implementasi-iaas/
├── README.md      # Analisis IaaS + perbedaan Docker vs VM
├── JURNAL.md
├── Dockerfile
├── provision.sh
└── bukti/          # Bukti otomasi berjalan (log, screenshot)
```

## Rubrik Penilaian (Tugas 11)

| Komponen | Bobot | Kriteria |
|---|---|---|
| `Dockerfile` valid & ter-build | 20% | Image berhasil dibangun dari base OS penuh |
| Script otomasi benar-benar berfungsi | 35% | Bukti nyata (log/screenshot) otomasi berjalan sesuai skenario dipilih |
| Analisis IaaS & keterbatasan simulasi Docker | 30% | Paham perbedaan container vs VM, bukan sekadar definisi |
| Proses & kontribusi kelompok | 15% | `JURNAL.md`, commit history |

## Batasan Penggunaan AI (Level 2)

Kebijakan **Level 2 (AI Assisted Idea Generation & Structuring)** berlaku — lihat [`../RUBRIK-UMUM.md`](../RUBRIK-UMUM.md). Boleh bertanya opsi skenario otomasi apa saja yang umum dipakai; **tidak boleh** meminta AI menuliskan isi `provision.sh` atau `Dockerfile` secara lengkap. Catat pemakaian AI di "Log Penggunaan AI" pada `JURNAL.md`.

- `JURNAL.md` wajib menjelaskan fungsi tiap bagian `provision.sh` yang kalian tulis, termasuk apa yang terjadi jika salah satu baris dihapus (coba sendiri dan catat hasilnya).

<br>

### Skenario Backup Otomatis (Modul Inti provision.sh)

#### 1. Alur Kerja Skrip Inti
Skenario otomasi yang diimplementasikan adalah backup otomatis terjadwal dengan menyalin isi direktori `/data` ke direktori `/backup/backup-<YYYYMMDD-HHMMSS>` serta mencatat setiap status eksekusi ke `/var/log/automation.log`:

1. **Inisialisasi & Logging (`log()`):** Menentukan variabel `SOURCE_DIR="/data"`, `BACKUP_DIR="/backup"`, dan `LOG_FILE="/var/log/automation.log"`. Setiap pesan dilengkapi *timestamp* dan dicetak ke terminal sekaligus disimpan ke file log (`tee -a`).
2. **Validasi & Error Handling (`if/else`):**
   - Mengecek keberadaan folder sumber (`if [ ! -d "$SOURCE_DIR" ]`). Jika tidak ada, skrip mencatat `[ERROR]` dan menghentikan eksekusi tanpa *crash* tak terkendali.
   - Mengecek apakah folder sumber kosong (`if [ -z "$(ls -A "$SOURCE_DIR")" ]`). Jika kosong, skrip mencatat `[WARN]`.
   - Memastikan direktori tujuan ber-*timestamp* berhasil dibuat (`mkdir -p "$target_dir"`).
3. **Eksekusi Penyalinan (`rsync` / `cp`):** Skrip menyalin file secara presisi beserta atributnya menggunakan `rsync -a` (dengan *fallback* `cp -a` bila `rsync` tidak tersedia), lalu mengecek *exit code* untuk mencatat status `[SUCCESS]` atau `[ERROR]` ke `/var/log/automation.log`.

#### 2. Bukti Eksekusi Manual di Dalam Container
Pengujian manual (`bash /opt/provision/provision.sh`) dilakukan dalam dua kondisi: saat folder `/data` belum ada (memvalidasi *error handling*) dan saat `/data` berisi file (memvalidasi terbentuknya folder `/backup/backup-<timestamp>` dan log sukses).

![Bukti Eksekusi Modul Inti](bukti/bukti-modul-inti.png)

### Modul Scheduler (provision.sh)
 
#### 1. Alur kerja
 
`provision.sh` punya dua mode. Mode dipilih dari argumen; tanpa argumen, skrip memakai mode `boot` kalau ia PID 1 (dijalankan `ENTRYPOINT`) dan mode `run` kalau dipanggil dari shell, sehingga uji manual `bash /opt/provision/provision.sh` milik Anggota 2 tetap hanya menjalankan satu kali backup.
 
```
docker run  -->  ENTRYPOINT  -->  provision.sh (PID 1, mode boot)
                                    1. setup_logrotate  tulis /etc/logrotate.d/foodgo-automation
                                    2. setup_cron       tulis /etc/cron.d/foodgo-backup (chmod 0644)
                                    3. start_cron       nyalakan daemon cron
                                    4. provision.sh run backup pertama saat VM menyala
                                    5. keep_alive       trap SIGTERM, tail -F log, wait
                                          |
cron, setiap menit  -->  provision.sh run  -->  acquire_lock (flock)  -->  run_backup
cron, setiap jam    -->  logrotate /etc/logrotate.d/foodgo-automation
docker stop (SIGTERM) -->  shutdown: matikan tail dan cron, exit 0
```
 
- **Jadwal:** `* * * * *` (setiap menit) supaya mudah dibuktikan; bisa diganti lewat `-e CRON_SCHEDULE=...` tanpa build ulang. Format yang salah ditolak saat boot.
- **Log rotation:** `/var/log/automation.log` dan `/var/log/automation-error.log` dirotasi harian atau saat melewati 1 MB, disimpan 7 arsip, dan arsip lama dikompres gzip. Karena container tidak punya `logrotate.timer` dari systemd, logrotate dipicu cron setiap jam.
- **Pengaman tumpang tindih:** kalau backup menit sebelumnya belum selesai (misalnya `/data` sangat besar), `flock` membuat giliran berikutnya dilewati dengan catatan `[WARN]`, bukan berjalan bersamaan.
#### 2. Bukti
 
`bukti/anggota3-uji-scheduler.log` mencatat container yang dibiarkan berjalan tanpa perintah manual: cron memicu backup di awal setiap menit, folder `backup-<timestamp>` bertambah, rotasi log tidak memutus pencatatan, `flock` melewati giliran yang bentrok, dan `docker stop` selesai rapi. Log ini dibuat oleh `bukti/anggota3-uji-scheduler.ps1`.

<br>

### Modul Reporting & Alerting

#### 1. Alur Kerja
Modul reporting bertugas menangkap setiap kegagalan dari fungsi `run_backup()`, mencatatnya ke `/var/log/alert_report.txt`, melacak kegagalan berturut-turut antar-eksekusi `cron`, serta menyediakan ringkasan status melalui argumen `status`:

1. **Penangkapan Penyebab Error (`LAST_ERROR`):** Setiap cabang validasi maupun eksekusi gagal di `run_backup()` (folder `/data` tidak ditemukan, `/data` kosong, gagal membuat folder tujuan, atau `rsync`/`cp` gagal karena disk penuh) mengisi variabel `LAST_ERROR` sebelum mengembalikan *exit code* `1`.
2. **Pelacakan Kegagalan Beruntun (`handle_reporting()`):** Karena setiap eksekusi `cron` berjalan sebagai proses terpisah, jumlah kegagalan berturut-turut disimpan ke file state `/run/foodgo-fail.count`:
   - Saat backup gagal, nilai counter bertambah `+1` dan entri `[ALERT]` ditulis ke `/var/log/alert_report.txt` lengkap dengan *timestamp* dan penyebab spesifiknya.
   - Jika kegagalan mencapai ambang batas `ALERT_THRESHOLD` (default `3` kali berturut-turut), modul otomatis menambahkan entri eskalasi `[CRITICAL]`.
   - Saat backup kembali berhasil setelah sebelumnya gagal, modul mencatat `[RECOVERY]` ke `/var/log/alert_report.txt` dan me-reset counter ke `0`.
3. **Ringkasan Status (`provision.sh status`):** Fungsi `check_status()` membaca `/var/log/automation.log`, `/var/log/alert_report.txt`, dan `/run/foodgo-fail.count` untuk menampilkan status terakhir (`SUKSES` atau `GAGAL`), total eksekusi sukses/gagal, serta 5 baris alert terakhir.

#### 2. Bukti Pengujian Skenario Gagal
Pengujian dilakukan dengan memicu empat skenario beruntun pada container dan menyimpan hasilnya ke `bukti/anggota4-uji-reporting.log`:
- **Folder `/data` kosong (default saat boot & cron awal):** Mencatat `[ALERT]` secara otomatis hingga eskalasi `[CRITICAL]` pada kegagalan ke-3 berturut-turut.
- **Folder `/data` dihapus (`rm -rf /data`):** Mencatat `[ALERT] Backup Gagal: Folder sumber /data tidak ditemukan` dan eskalasi `[CRITICAL]` ke-4.
- **Simulasi disk penuh di `/backup` (`--mount type=tmpfs,destination=/backup,tmpfs-size=4096`):** Menangkap kegagalan `rsync` akibat `No space left on device (28)` ke `/var/log/alert_report.txt`.
- **Pemulihan (*Recovery*) & cek status:** Setelah `/data` diisi kembali, eksekusi berikutnya mencatat `[RECOVERY]` dan `provision.sh status` menampilkan `Status Terakhir : SUKSES`.

---

## Analisis 3: Estimasi Biaya VM Cloud — AWS EC2 (Anggota 4)

### 1. Pemilihan Spesifikasi Instance
Skrip otomasi `provision.sh` hanya menjalankan proses ringan berbasis Bash (`cron`, `rsync`, `logrotate`) tanpa layanan web berat maupun database. Pada skenario deployment nyata di AWS EC2, tipe instance kelas *burstable* terkecil sudah memadai:
- **`t3.micro` (2 vCPU, 1 GiB RAM, arsitektur AWS Nitro):** Pilihan utama karena lebih modern, performa burst CPU lebih tinggi, tersedia di region terdekat Indonesia (`ap-southeast-3` Jakarta maupun `ap-southeast-1` Singapura), serta tarif per jamnya sedikit lebih murah dibandingkan generasi sebelumnya.
- **`t2.micro` (1 vCPU, 1 GiB RAM):** Alternatif generasi lama yang umumnya menjadi default Free Tier di region lama (seperti `us-east-1`), dengan spesifikasi 1 vCPU yang juga masih mencukupi untuk workload ini.

### 2. Rincian Estimasi Biaya di Luar Batas Free Tier (24/7 — 720 Jam/Bulan)
Jika masa AWS Free Tier (12 bulan pertama untuk 750 jam/bulan `t2.micro`/`t3.micro` dan 30 GB EBS) telah habis dan server dijalankan penuh selama 30 hari (**24 jam × 30 hari = 720 jam/bulan**), estimasi biaya bulanan pada region Asia Pasifik (Singapura/Jakarta, asumsi kurs ~Rp16.000/USD) adalah sebagai berikut:

| Komponen Layanan AWS | Spesifikasi & Asumsi Penggunaan | Estimasi Tarif Satuan | Estimasi Biaya / Bulan (720 Jam) |
|---|---|---|---|
| **Compute: EC2 `t3.micro`** | Linux On-Demand, aktif 24/7 (720 jam) | ~$0,0132 / jam *(~$0,0104/jam di US East)* | **~$9,50** *(~Rp152.000)* |
| **Compute (Alternatif `t2.micro`)** | Linux On-Demand, aktif 24/7 (720 jam) | ~$0,0146 / jam *(~$0,0116/jam di US East)* | *~$10,51 (~Rp168.000)* |
| **Storage: Amazon EBS (`gp3`)** | 20 GB SSD (8 GB OS Ubuntu + 12 GB `/data`, `/backup`, log) | ~$0,096 / GB-bulan | **~$1,92** *(~Rp31.000)* |
| **Networking: Public IPv4** | 1 alamat IPv4 publik aktif untuk akses SSH (720 jam) | ~$0,005 / jam | **~$3,60** *(~Rp58.000)* |
| **Data Transfer Out (Egress)** | Backup lokal antar-folder di dalam instance (<100 GB/bulan) | $0,00 (100 GB pertama gratis) | **$0,00** *(Rp0)* |
| **Total Estimasi (`t3.micro`)** | **Instance + 20 GB EBS `gp3` + 1 Public IPv4** | — | **~$15,02 / bulan** *(~Rp240.000)* |

### 3. Strategi Optimasi Biaya di Lingkungan Produksi
- **Menghilangkan biaya Public IPv4 (~$3,60/bulan):** Menempatkan instance di *private subnet* dan mengakses server melalui **AWS Systems Manager (SSM) Session Manager** atau alamat IPv6 menekan total biaya menjadi sekitar **~$11,42/bulan (~Rp183.000)**.
- **Memindahkan arsip backup ke Amazon S3:** Menyimpan hasil `/backup` langsung ke **Amazon S3 Standard** (~$0,023–$0,025/GB-bulan) lebih hemat daripada terus menambah kapasitas volume EBS jika ukuran data membesar.
- **Komitmen jangka panjang atau arsitektur serverless:** Untuk server yang berjalan terus-menerus, penggunaan *EC2 Instance Savings Plans* 1 tahun umumnya memangkas biaya compute sekitar 30–40%. Sebaliknya, jika tugas otomasi hanya berjalan sesekali (misalnya per jam/harian) tanpa perlu server aktif 24 jam, memindahkan logika ke **AWS Lambda + Amazon EventBridge** membuat biaya komputasi mendekati nol.