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
