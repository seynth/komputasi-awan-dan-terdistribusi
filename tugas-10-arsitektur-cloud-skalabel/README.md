# Tugas 10 (Pekan 10) — Arsitektur Cloud yang Skalabel

**Materi terkait:** Workload Distribution, Resource Pooling, Dynamic/Horizontal/Vertical Scalability, Load Balancing.

## Studi Kasus

Situs web tiket konser "TicketGo" **mogok total** karena tidak mampu menangani lonjakan **1 juta pengguna dalam 1 menit** saat penjualan tiket dibuka (fenomena *thundering herd*). Server tunggal mereka kehabisan koneksi dan CPU 100% dalam hitungan detik.

## Tugas Kelompok

Simulasikan (di laptop, memakai Docker Compose) sebuah arsitektur dengan **Load Balancer** di depan **beberapa instance aplikasi identik**, lalu buktikan dengan load test sederhana bahwa distribusi beban benar-benar terjadi.

### Yang Sudah Disediakan

- `app/app.py` — skeleton server HTTP super sederhana yang mengembalikan ID instance-nya sendiri (supaya kalian bisa melihat request mana ditangani instance mana).
- `nginx/nginx.conf` — skeleton konfigurasi Nginx sebagai Load Balancer, dengan 3 backend (`app1`, `app2`, `app3`).
- `docker-compose.yml` — skeleton yang menjalankan 3 instance `app` + 1 `nginx` sebagai LB.
- `load_test.py` — skeleton script pengirim request konkuren untuk menguji distribusi beban.

### Langkah Kerja

1. Lengkapi `# TODO` di `app/app.py` (kembalikan `INSTANCE_ID` dari environment variable di response).
2. Lengkapi `# TODO` di `nginx/nginx.conf` (buat `upstream` block berisi 3 backend, gunakan di `proxy_pass`).
3. Jalankan:
   ```bash
   docker compose up --build
   ```
4. Lengkapi `load_test.py` untuk mengirim **N request konkuren** (mis. 300 request, 30 thread) ke `http://localhost:8080/`, lalu hitung berapa kali masing-masing instance (`app1`/`app2`/`app3`) menangani request — buktikan beban **terdistribusi**, bukan selalu ke satu instance saja.
5. **Simulasikan scale-up manual**: tambah 1 instance lagi (`app4`) di `docker-compose.yml` + `nginx.conf`, restart, ulangi load test, bandingkan distribusi beban.
6. **Simulasikan Vertical Scaling** untuk perbandingan: jalankan **1 instance saja** tapi beri batas resource lebih besar (`docker run --cpus=2 --memory=1g ...` atau field `deploy.resources` di compose), lakukan load test yang sama, catat latensi/kegagalan dibanding skenario horizontal 3 instance.

## Analisis yang Wajib Ditulis di `README.md`

1. Bukti distribusi beban (angka request per instance) dari load test horizontal.
2. Perbandingan hasil **Horizontal Scaling (3-4 instance kecil)** vs **Vertical Scaling (1 instance besar)** — mana yang lebih tangguh untuk skenario *thundering herd* seperti TicketGo, dan kenapa.
3. Jelaskan **keterbatasan simulasi ini** dibanding *auto-scaling* cloud sungguhan (mis. AWS Auto Scaling Group): di sini kalian menambah instance **manual**, sedangkan cloud asli menambah/mengurangi instance **otomatis berdasarkan metrik** (CPU, jumlah request) tanpa campur tangan manusia. Jelaskan komponen apa yang dibutuhkan agar proses manual kalian bisa jadi otomatis (mis. metric collector + auto-scaler + health check).

## Struktur Submission

```
tugas-10-arsitektur-cloud-skalabel/
├── README.md
├── JURNAL.md
├── docker-compose.yml
├── app/
│   └── app.py
├── nginx/
│   └── nginx.conf
├── load_test.py
└── bukti/          # Output load test (horizontal vs vertical), screenshot docker compose ps
```

## Rubrik Penilaian (Tugas 10)

| Komponen | Bobot | Kriteria |
|---|---|---|
| LB & multi-instance berjalan | 30% | Nginx berhasil mendistribusikan request ke ≥3 instance berbeda |
| Load test & bukti distribusi | 25% | Angka konkret request per instance, bukan klaim tanpa data |
| Analisis Horizontal vs Vertical | 25% | Perbandingan berbasis hasil eksperimen sendiri, bukan teori generik |
| Analisis keterbatasan vs auto-scaling nyata | 10% | Paham perbedaan simulasi manual vs mekanisme otomatis di cloud asli |
| Proses & kontribusi kelompok | 10% | `JURNAL.md`, commit history |

## Batasan Penggunaan AI (Level 2)

Kebijakan **Level 2 (AI Assisted Idea Generation & Structuring)** berlaku — lihat [`../RUBRIK-UMUM.md`](../RUBRIK-UMUM.md). Boleh bertanya konsep umum load balancing ke AI; **tidak boleh** meminta AI menuliskan isi `# TODO` di `app/app.py`, `nginx/nginx.conf`, atau `load_test.py`. Catat pemakaian AI di "Log Penggunaan AI" pada `JURNAL.md`.

- `JURNAL.md` wajib mencatat apa yang terjadi jika satu instance `app` dimatikan saat load test berjalan (jalankan skenario ini dan catat hasilnya, jangan cuma diklaim tanpa data).

<br>

### 1. Analisis Vertical Scaling: Kerentanan terhadap *Thundering Herd* & *Single Point of Failure*

#### 1. Hasil Eksperimen Vertical Scaling (1 Instance Besar)
Pengujian dilakukan dengan menjalankan 1 instance aplikasi (`app1`) menggunakan batas resource besar (`cpus: 2.0`, `memory: 1G`) dan mengirim 300 request konkuren (`concurrency = 30`):

| Metrik | Nilai Hasil Tes |
| :--- | :--- |
| Konfigurasi Instance | 1 instance (`2.0 CPU`, `1 GB RAM`) |
| Total Request | 300 |
| Request Sukses | 300 |
| Request Gagal / Timeout | 0 |
| Total Durasi | 0,84 detik |
| Latensi Rata-rata (Avg) | 72,1 ms |
| Latensi Minimum / Maksimum | 54,1 ms / 165,9 ms |

*(Bukti pengujian: [`bukti/vertical-scaling.png`](bukti/vertical-scaling.png))*

#### 2. Mengapa Vertical Scaling Rentan terhadap *Thundering Herd* & *Single Point of Failure*
Pada skala uji kecil (300 request, 30 koneksi konkuren), 1 instance dengan resource besar memang masih mampu memproses seluruh request tanpa error dalam `0,84` detik. Namun, jika diperhatikan pada data latensinya, dengan beban buatan hanya 50 ms (`time.sleep(0.05)`), latensi rata-rata naik menjadi 72,1 ms dan latensi maksimum sudah melonjak lebih dari 3x lipat hingga 165,9 ms akibat antrean pemrosesan pada satu instance.

Pada skenario nyata TicketGo (1 juta pengguna dalam 1 menit), *Vertical Scaling* tetap akan gagal karena:
1. **Batas Fisik Perangkat Keras (*Hardware Ceiling*):** Baru pada 30 koneksi konkuren saja variasi latensi (*tail latency*) sudah naik ke `165,9 ms`. Ketika jutaan pengguna masuk bersamaan (*thundering herd*), antrean soket (*listen backlog*), *file descriptor*, *thread*, CPU, RAM, dan *bandwidth* satu server akan langsung jenuh sehingga request baru mengalami *timeout* atau *connection refused*.
2. **Bottleneck Internal Aplikasi:** Menambah CPU/RAM pada satu instance Python tidak meningkatkan *throughput* secara linear karena keterbatasan *Global Interpreter Lock (GIL)* dan kontensi *thread* di dalam satu proses tunggal.
3. **Single Point of Failure (SPOF):** Karena seluruh trafik hanya dilayani 1 instance (`app1`), jika proses aplikasi *crash*, kehabisan memori (*OOM*), atau perlu *restart* untuk *upgrade* hardware, maka 100% layanan langsung mati total tanpa ada cadangan (*failover*).
4. **Tidak Elastis & Mahal:** Menyediakan satu server berspesifikasi sangat tinggi hanya untuk menahan lonjakan 1 menit sangat boros saat trafik normal. Sebaliknya, Horizontal Scaling memecah beban ke banyak instance identik di belakang *Load Balancer* sekaligus menghilangkan *Single Point of Failure*.

<br>

### 2. Bukti distribusi beban pada 3 instance dan cara Nginx membaginya

#### 1. Konfigurasi load balancer
Semua request ke `http://localhost:8080/` diterima container `nginx`, lalu diteruskan lewat `proxy_pass http://app_backend;` ke salah satu backend di blok `upstream` berikut:

```nginx
upstream app_backend {
    zone app_backend 64k;
    server app1:8000 max_fails=3 fail_timeout=30s;
    server app2:8000 max_fails=3 fail_timeout=30s;
    server app3:8000 max_fails=3 fail_timeout=30s;
}
```

Backend memakai port 8000 karena `docker-compose.yml` mengisi `PORT=8000` untuk setiap app. Pengaturan lain di `nginx/nginx.conf`:

| Pengaturan | Gunanya |
| :--- | :--- |
| `max_fails=3 fail_timeout=30s` | *Health check* pasif. Backend yang gagal dihubungi 3 kali dalam 30 detik tidak diberi request selama 30 detik. |
| `proxy_next_upstream error timeout http_502 http_503 http_504` | Request yang gagal di satu backend dicoba lagi ke backend berikutnya. |
| `proxy_connect_timeout 2s` | Nginx berhenti menunggu backend yang tidak menjawab setelah 2 detik (bawaannya 60 detik). |
| `zone app_backend 64k` | Urutan giliran dan hitungan gagal disimpan di *shared memory*, jadi urutannya tetap satu walaupun jumlah worker Nginx dinaikkan. |
| `log_format lb_log` | Log akses ikut mencatat `$upstream_addr`, yaitu backend yang melayani setiap request. |
| `error_log ... warn` | Pesan `upstream server temporarily disabled` ikut tercatat saat Nginx menandai sebuah backend down. |

#### 2. Hasil load test 3 instance
Stack dijalankan dengan `docker compose up --build -d`. Load test mengirim 300 request ke `http://localhost:8080/` dengan 30 thread paralel dan timeout 5 detik, lalu diulang tiga kali di laptop Linux (Docker 29.10, Nginx 1.31.10):

| Run | app1 | app2 | app3 | Sukses / Gagal | Durasi | Latensi rata-rata (min / maks) |
| :---: | ---: | ---: | ---: | :---: | ---: | :--- |
| 1 | 100 | 100 | 100 | 300 / 0 | 0,66 detik | 61,2 ms (52,0 / 88,2 ms) |
| 2 | 100 | 100 | 100 | 300 / 0 | 0,65 detik | 60,7 ms (52,5 / 83,1 ms) |
| 3 | 100 | 100 | 100 | 300 / 0 | 0,65 detik | 61,4 ms (51,3 / 83,0 ms) |
| Total | 300 (33,3%) | 300 (33,3%) | 300 (33,3%) | 900 / 0 | | |

Saat pengujian dilakukan, `load_test.py` masih berupa skeleton, jadi angka di atas berasal dari skrip Python sementara dengan parameter yang sama. Isi skripnya terlihat utuh di screenshot.

*(Bukti pengujian: [`bukti/horizontal-3-instance.png`](bukti/horizontal-3-instance.png); log ketiga run: [`bukti/horizontal-3-instance.txt`](bukti/horizontal-3-instance.txt))*

#### 3. Validasi dari log server
Skrip load test menghitung distribusi dari isi response di sisi klien. Supaya angka itu bisa dicek dari sisi server, log setiap container dihitung ulang setelah ketiga run selesai (900 request):

| Sumber hitungan | app1 | app2 | app3 |
| :--- | ---: | ---: | ---: |
| Log aplikasi (baris `"GET /` di `docker compose logs appN`) | 300 | 300 | 300 |
| Log akses Nginx (`$upstream_addr`) | 300 (172.19.0.2) | 300 (172.19.0.3) | 300 (172.19.0.4) |

IP dipetakan ke nama service dengan `getent hosts app1 app2 app3` dari dalam container Nginx. Ke-900 baris log Nginx bernilai `upstream_status=200` dengan satu kali percobaan, artinya tidak ada request yang gagal lalu dialihkan ke backend lain.

*(Bukti: [`bukti/horizontal-3-instance-validasi.png`](bukti/horizontal-3-instance-validasi.png))*

#### 4. Cara Nginx membagi beban: round robin
Blok `upstream app_backend` tidak menyebut algoritma apa pun (`least_conn`, `ip_hash`, `hash`, atau `random`), jadi Nginx memakai algoritma bawaannya, *weighted round robin*. Tidak ada server yang diberi `weight`, sehingga bobot ketiganya sama dan Nginx tinggal menggilir: request pertama ke app1, kedua ke app2, ketiga ke app3, keempat kembali ke app1. Urutan itu terlihat saat enam request dikirim satu per satu:

```
$ for i in 1 2 3 4 5 6; do curl -s http://localhost:8080/; done
Ditangani oleh instance: app1
Ditangani oleh instance: app2
Ditangani oleh instance: app3
Ditangani oleh instance: app1
Ditangani oleh instance: app2
Ditangani oleh instance: app3
```

Dengan giliran seperti ini, 300 request terbagi tepat 100 per instance. Kalau jumlahnya tidak habis dibagi tiga (misalnya 301), selisihnya paling banyak satu request. Concurrency 30 tidak mengubah pembagian karena Nginx memilih backend saat setiap request masuk, tanpa memperhitungkan seberapa sibuk backend itu. Urutan gilirannya juga hanya satu, sebab Nginx berjalan dengan `worker_processes 1`.

Di aplikasi ini, jumlah request yang rata juga berarti beban kerja yang rata, karena setiap request sama beratnya (jeda 50 ms). Kalau berat request berbeda-beda, round robin tetap memberi jatah yang sama ke backend yang antreannya sedang panjang. Untuk kasus seperti itu, `least_conn` lebih cocok karena memilih backend dengan koneksi aktif paling sedikit.

Round robin juga tidak tahu apakah sebuah backend masih hidup. Nginx versi open source tidak punya health check aktif, jadi backend yang mati baru ketahuan saat koneksi ke sana gagal. Pada dua kali cek singkat dengan app2 dihentikan (`docker compose stop app2`), semua request berurutan tetap dijawab 200. Di setiap cek, tiga request yang jatuh pada giliran app2 tertahan 0,9 sampai 2,1 detik sampai koneksinya dinyatakan gagal, lalu dilayani app1 atau app3. Pada kegagalan ketiga, Nginx mencatat `upstream server temporarily disabled`, dan request berikutnya hanya dikirim ke app1 dan app3, masing-masing selesai dalam sekitar 52 ms. Setelah app2 dinyalakan lagi dan `fail_timeout` 30 detik lewat, Nginx mengirim satu request percobaan ke app2 dan menahan request lain ke app2 sampai percobaan itu berhasil. Efeknya terlihat pada load test pertama sesudah cek ini: hasilnya 105/91/104, dan di log Nginx app2 hanya melayani 1 dari 32 request pertama, yaitu request percobaan tersebut. Load test berikutnya kembali 100/100/100. Eksperimen resiliensi dengan load test, termasuk jumlah respons 502, dicatat di `JURNAL.md`.

*(Bukti: [`bukti/nginx-health-check-pasif.txt`](bukti/nginx-health-check-pasif.txt))*

<br>

### 3. Scale-up manual: dari 3 instance ke 4 instance

#### 1. Alat ukur: `load_test.py` final
`load_test.py` mengirim request ke `http://localhost:8080/` memakai `urllib` dan `threading`. Jumlah thread yang aktif bersamaan dibatasi dengan `threading.Semaphore`: thread baru baru dibuat setelah ada slot kosong, jadi tidak pernah ada lebih dari 30 request yang berjalan bersamaan. Nama instance diambil dari isi response (`Ditangani oleh instance: appX`) dan dihitung dengan `Counter` yang dilindungi `lock`.

Selain distribusi per instance, skrip mencatat jumlah sukses dan gagal (dirinci per jenis, misalnya `HTTP 502` atau `URLError`), throughput, serta latensi rata-rata, minimum, p50, p95, p99, dan maksimum. Parameternya bisa diubah dari command line (`--url`, `-n`, `-c`, `-t`), dengan nilai default 300 request, concurrency 30, dan timeout 5 detik.

#### 2. Langkah scale-up
1. Menambah service `app4` di `docker-compose.yml` dengan pola yang sama seperti app1–app3 (`INSTANCE_ID=app4`, `PORT=8000`).
2. Menambah `server app4:8000 max_fails=3 fail_timeout=30s;` ke blok `upstream app_backend` di `nginx/nginx.conf`.
3. Menjalankan `docker compose up --build -d` untuk membuat container `app4`, lalu `docker compose restart nginx` supaya Nginx membaca daftar backend yang baru.

Output `docker compose ps` setelah scale-up menunjukkan lima container berstatus Up: app1, app2, app3, nginx, dan app4. Container `app4` dibuat 3 menit setelah container lainnya, dan Nginx di-restart setelah itu (container dibuat 9 menit lalu, tapi baru *Up* 3 menit).

*(Bukti: [`bukti/docker-compose-ps-4-instance.png`](bukti/docker-compose-ps-4-instance.png))*

#### 3. Hasil load test sebelum dan sesudah scale-up
Kedua skenario diuji dengan `load_test.py` final di laptop yang sama (Windows, Docker Desktop), masing-masing 3 run dengan 300 request dan concurrency 30.

**3 instance (sebelum scale-up)**
| Run | app1 | app2 | app3 | Sukses / Gagal | Durasi | Throughput | Rata-rata | p95 | Maks |
| :---: | ---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 100 | 100 | 100 | 300 / 0 | 0,71 s | 420,3 req/s | 60,9 ms | 75,1 ms | 191,9 ms |
| 2 | 100 | 100 | 100 | 300 / 0 | 0,71 s | 420,7 req/s | 59,8 ms | 71,6 ms | 169,2 ms |
| 3 | 100 | 100 | 100 | 300 / 0 | 0,70 s | 425,5 req/s | 60,1 ms | 74,3 ms | 167,6 ms |

**4 instance (sesudah scale-up)**
| Run | app1 | app2 | app3 | app4 | Sukses / Gagal | Durasi | Throughput | Rata-rata | p95 | Maks |
| :---: | ---: | ---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 75 | 75 | 75 | 75 | 300 / 0 | 0,69 s | 432,6 req/s | 59,6 ms | 73,6 ms | 156,8 ms |
| 2 | 75 | 75 | 75 | 75 | 300 / 0 | 0,68 s | 441,5 req/s | 58,4 ms | 71,5 ms | 142,7 ms |
| 3 | 75 | 75 | 75 | 75 | 300 / 0 | 0,68 s | 443,9 req/s | 58,7 ms | 72,9 ms | 148,1 ms |

*(Bukti: [`bukti/horizontal-3-instance-final.txt`](bukti/horizontal-3-instance-final.txt), [`bukti/horizontal-4-instance-final.txt`](bukti/horizontal-4-instance-final.txt), [`bukti/horizontal-4-instance.png`](bukti/horizontal-4-instance.png))*

#### 4. Perbandingan rata-rata 3 run
| Metrik | 3 instance | 4 instance | Perubahan |
| :--- | ---: | ---: | :--- |
| Request per instance | 100 (33,3%) | 75 (25,0%) | Beban per instance turun 25% |
| Sukses / gagal (total 900) | 900 / 0 | 900 / 0 | Sama |
| Durasi per run | 0,71 detik | 0,68 detik | Turun ±3% |
| Throughput | 422,2 req/detik | 439,3 req/detik | Naik ±4% |
| Latensi rata-rata | 60,3 ms | 58,9 ms | Turun 1,4 ms |
| Latensi p95 | 73,7 ms | 72,7 ms | Turun 1,0 ms |
| Latensi maksimum | 167,6–191,9 ms | 142,7–156,8 ms | Rata-rata turun dari 176,2 ke 149,2 ms (±27 ms) |

#### 5. Analisis
Distribusi beban langsung menyesuaikan diri dengan jumlah backend. Begitu `app4` terdaftar di upstream, round robin menggilir empat server sehingga setiap instance menerima tepat 75 dari 300 request. Hasil ini konsisten di ketiga run.
Namun peningkatan performanya kecil: throughput hanya naik sekitar 4%, dan latensi rata-rata serta p95 hampir tidak berubah. Ada tiga sebab yang terlihat dari data:
1. **Beban uji belum melebihi kapasitas 3 instance.** `app.py` memakai `ThreadingHTTPServer`, jadi setiap instance bisa melayani banyak request secara paralel. Tiga instance sudah cukup untuk 30 koneksi bersamaan, sehingga instance keempat belum benar-benar dibutuhkan.
2. **Latensi sudah mendekati batas bawahnya.** Latensi minimum dan p50 di kedua skenario sekitar 52–54 ms, hampir sama dengan jeda buatan 50 ms di `app.py`. Tidak ada antrean panjang yang bisa dipangkas dengan menambah instance.
3. **Semua instance berbagi laptop yang sama.** Menambah container tidak menambah CPU atau RAM fisik; `app4` hanya membagi ulang sumber daya yang sudah ada.
Efek scale-up paling terlihat pada latensi maksimum, yang turun dari 168–192 ms menjadi 143–157 ms. Dengan 4 instance, request yang datang bersamaan di awal tes terbagi ke lebih banyak antrean, sehingga request yang paling lama menunggu pun selesai lebih cepat. Pada beban yang jauh lebih besar seperti TicketGo, bagian inilah yang menentukan apakah pengguna mendapat respons atau terkena timeout.

#### 6. Kendala: instance hidup tetapi tidak dipakai
Pada percobaan pertama, hanya `docker-compose.yml` yang diubah. Container `app4` sudah berjalan, tetapi tiga run load test tetap menghasilkan 100/100/100 tanpa `app4` sama sekali, karena `nginx.conf` belum memuat `server app4:8000` sehingga Nginx tidak tahu backend baru itu ada. Setelah `nginx.conf` diperbarui dan Nginx di-restart, distribusinya menjadi 75/75/75/75.

Kejadian ini menunjukkan kelemahan scaling manual: menambah instance saja tidak cukup, load balancer juga harus diberi tahu, dan langkah itu mudah terlewat. Pada auto-scaling di cloud, pendaftaran instance baru ke load balancer dilakukan otomatis oleh komponen *service discovery* atau *target group*.

<br>

### 4. Keterbatasan Simulasi Manual vs *Auto-Scaling* di Cloud Asli

#### 1. Keterbatasan Simulasi Lokal (Docker Compose)
Meskipun simulasi berhasil membuktikan distribusi beban (*Round Robin*) dan penambahan kapasitas ke 4 instance, arsitektur lokal ini memiliki beberapa keterbatasan mendasar dibandingkan lingkungan *cloud* produksi untuk kasus lonjakan ekstrem seperti TicketGo:

1. **Penambahan dan Pengurangan Instance Masih Manual (*No Elasticity*):**  
   Pada Bagian 3, proses *scale-up* dari 3 ke 4 instance harus dilakukan secara manual: mengedit `docker-compose.yml`, mengubah `nginx/nginx.conf`, menjalankan `docker compose up --build -d`, lalu melakukan `docker compose restart nginx`. Pada skenario *thundering herd* (1 juta pengguna masuk dalam 1 menit), intervensi manual jelas terlalu lambat. Sebaliknya, ketika lonjakan trafik mereda, instance berlebih tidak otomatis dimatikan (*scale-in*) sehingga memboroskan sumber daya.
2. **Pendaftaran Backend Rawan *Human Error*:**  
   Kendala pada Bagian 3.6 membuktikan bahwa menjalankan container `app4` saja tidak otomatis membuatnya menerima trafik—beban tetap terbagi `100/100/100` sampai daftar `upstream` di `nginx.conf` diperbarui dan Nginx di-restart. Selain itu, pada pengujian di [`bukti/nginx-health-check-pasif.txt`](bukti/nginx-health-check-pasif.txt), perintah `nginx -s reload` tidak memuat perubahan file yang di-*bind mount* sehingga tetap membutuhkan restart container Nginx.
3. **Keterbatasan *Passive Health Check* dan Tidak Ada *Self-Healing*:**  
   Nginx versi *open source* hanya menyediakan *health check* pasif (`max_fails=3 fail_timeout=30s`). Berdasarkan bukti di [`bukti/nginx-health-check-pasif.txt`](bukti/nginx-health-check-pasif.txt), saat `app2` mati, Nginx baru menyadarinya setelah 3 request pengguna gagal terhubung (masing-masing tertahan `0,9–2,1 detik`) sebelum menandai `app2` sebagai `temporarily disabled`. Dampak yang sama terlihat saat eksperimen resiliensi dengan `load_test.py` (500 request, concurrency 5) ketika `app4` dihentikan paksa dengan `docker compose stop -t 0 app4`: meski seluruh 500 request tetap sukses (`0` error `502`) karena `proxy_next_upstream` mengalihkan trafik ke `app1`–`app3` (`167`/`166`/`167`), latensi `p99` melonjak ke `2058,3 ms` dan `maks` ke `2134,1 ms` akibat *timeout* koneksi 2 detik sebelum `app4` dinonaktifkan. Selain itu, tidak ada mekanisme *self-healing*: `app4` tetap mati (`0` request) sampai dijalankan kembali secara manual. *(Detail dan bukti: [`JURNAL.md`](JURNAL.md), [`bukti/resiliensi-load-test.png`](bukti/resiliensi-load-test.png), [`bukti/resiliensi-stop-app4.png`](bukti/resiliensi-stop-app4.png)).*
4. **Semua Instance Berbagi Satu Mesin Fisik & Masih Ada SPOF di Level Host/LB:**  
   Seluruh container berjalan di satu laptop yang sama sehingga penambahan `app4` tidak benar-benar menambah CPU/RAM fisik (terlihat dari kenaikan *throughput* yang hanya ±4% dari `422,2` ke `439,3 req/detik`). Selain itu, container `nginx` tunggal dan mesin host tetap menjadi *Single Point of Failure*: jika `nginx` atau host bermasalah, seluruh layanan tetap tumbang.

#### 2. Komponen yang Dibutuhkan untuk Menjadi *Auto-Scaling* Cloud Asli
Agar proses manual di atas berjalan otomatis tanpa campur tangan manusia—seperti pada layanan *cloud* (misalnya AWS, GCP, atau Kubernetes)—diperlukan komponen-komponen berikut:

| Proses Manual di Simulasi | Komponen di Cloud Asli | Peran & Cara Kerja Otomatis |
| :--- | :--- | :--- |
| Memantau hasil `load_test.py` dan penggunaan resource secara manual | **Metric Collector / Monitoring** *(mis. AWS CloudWatch, Prometheus)* | Mengumpulkan metrik *real-time* dari setiap instance dan Load Balancer (utilisasi CPU, memori, *request count per target*, latensi p95/p99, dan panjang antrean). |
| Mengedit `docker-compose.yml` dan menjalankan `docker compose up` | **Auto-Scaler & Scaling Policy** *(mis. AWS Auto Scaling Group / ASG, Kubernetes HPA)* | Mengevaluasi aturan ambang batas (mis. jika CPU rata-rata > 70% atau request/detik melampaui batas selama X detik), lalu otomatis membuat instance baru dari *template*/*image* standar (*scale-out*) dan menghentikannya saat beban turun (*scale-in*) dengan *cooldown period*. |
| Menunggu 3 request user gagal (`max_fails=3`) lalu `docker compose start` manual | **Active Health Check & Self-Healing** *(mis. ALB Health Check, Kubernetes Liveness/Readiness Probe)* | Secara berkala mengirim *probe* ke endpoint khusus (mis. `/health`) di latar belakang tanpa menunggu request pengguna gagal. Instance yang *unhealthy* langsung dikeluarkan dari rotasi trafik dan otomatis diganti instance baru oleh ASG. |
| Mengedit `nginx.conf` dan me-restart Nginx agar `app4` dikenali | **Service Discovery / Dynamic Target Group** *(mis. AWS Target Group, Kubernetes Service)* | Mendaftarkan IP instance baru ke Load Balancer secara otomatis segera setelah lolos *health check*, dan mencabutnya saat *scale-in* tanpa perlu edit konfigurasi atau restart LB. |
| 1 container `nginx` & seluruh `app` di 1 laptop | **Managed Multi-AZ Load Balancer & Multi-Host Pool** *(mis. AWS ALB/NLB)* | Menyebarkan instance aplikasi ke banyak server fisik di beberapa *Availability Zone* (kapasitas bertambah secara nyata) sekaligus menyediakan Load Balancer yang redundan agar tidak menjadi SPOF. |

Dengan rangkaian komponen tersebut, alur penanganan lonjakan TicketGo berubah menjadi siklus otomatis tertutup: **Metric Collector mendeteksi lonjakan trafik → Auto-Scaler memicu *scale-out* instance baru → Active Health Check memverifikasi kesiapan instance → Target Group/Service Discovery mendaftarkan instance ke Load Balancer → beban langsung terdistribusi tanpa henti**.

---

### 5. Ringkasan Perbandingan Eksperimen (Vertical vs Horizontal Scaling)

Sebagai rangkuman keseluruhan hasil pengujian:

| Skenario | Konfigurasi & Beban Uji | Distribusi Beban | Sukses / Gagal | Durasi Rata-rata | Latensi Rata-rata | Latensi Maksimum | Resiliensi (SPOF Aplikasi) |
| :--- | :--- | :--- | :---: | ---: | ---: | ---: | :--- |
| **Vertical Scaling** | 1 instance (`2.0 CPU`, `1 GB RAM`), 300 req (`c=30`) | `app1`: 300 (100%) | 300 / 0 | 0,84 detik | 72,1 ms | 165,9 ms | Rentan (1 instance mati = layanan mati total) |
| **Horizontal (3 instance)** | 3 instance + Nginx LB *(rata-rata 3 run final)*, 300 req (`c=30`) | 100 / 100 / 100 (33,3%) | 300 / 0 | 0,71 detik | 60,3 ms | 167,6–191,9 ms | Tahan (trafik dialihkan ke instance aktif) |
| **Horizontal (4 instance)** | 4 instance + Nginx LB *(rata-rata 3 run final)*, 300 req (`c=30`) | 75 / 75 / 75 / 75 (25,0%) | 300 / 0 | 0,68 detik | 58,9 ms | 142,7–156,8 ms | Tahan + beban per instance turun 25% |
| **Horizontal Resiliensi** | 4 instance + Nginx LB (`app4` dimatikan paksa), 500 req (`c=5`) | 167 / 166 / 167 / 0 (`app4` mati) | 500 / 0 | 8,97 detik | 88,6 ms | 2134,1 ms *(p99: 2058,3 ms)* | Terbukti tahan (`0` error 502; trafik dialihkan ke 3 instance aktif) |

*(Catatan: pengujian dilakukan pada beban kecil dan mesin yang berbeda antar-anggota, sehingga perbandingan antar-skenario dibaca bersama konteks lingkungannya masing-masing.)*

Untuk skenario *thundering herd* seperti **TicketGo**, **Horizontal Scaling yang dikombinasikan dengan Load Balancer dan Auto-Scaling** jauh lebih tangguh dibanding Vertical Scaling: latensi rata-rata lebih rendah (`58,9–60,3 ms` vs `72,1 ms`), kapasitas dapat diperluas tanpa batas fisik satu mesin, serta menghilangkan *Single Point of Failure* pada layer aplikasi.