# Jurnal Proses — Tugas 10

## Setup Nginx & multi-instance
- Kendala saat konfigurasi upstream:
  - Contoh di `instruction.md` memakai `server app1:5000;`, padahal app membaca port dari env `PORT`, dan `docker-compose.yml` mengisinya dengan `8000`. Upstream akhirnya memakai `app1:8000`, `app2:8000`, dan `app3:8000`, sama dengan petunjuk TODO di skeleton `nginx.conf`.
  - `nginx.conf` masuk ke container lewat bind mount satu file. Setelah file diedit, `nginx -s reload` ternyata masih memuat config lama, karena editor menyimpan file sebagai inode baru (1270188) sementara container masih memegang inode lama (1269913). Config baru baru terbaca setelah `docker compose restart nginx`. Catatan untuk Anggota 3: setelah menambah `app4` di `nginx.conf`, jalankan `docker compose restart nginx`; `nginx -s reload` saja tidak cukup.
  - Tanpa direktif `error_log`, Nginx memakai level bawaan `error`, sehingga pesan `upstream server temporarily disabled` (level `warn`) tidak pernah muncul di log. Sekarang `nginx.conf` berisi `error_log /var/log/nginx/error.log warn;`.
  - `proxy_connect_timeout` diturunkan dari bawaan 60 detik ke 2 detik supaya Nginx tidak lama menunggu backend yang tidak menjawab. Angka ini juga di bawah timeout load test (5 detik).
- Cek health check pasif (app2 dihentikan, request dikirim satu per satu dengan `curl`, dua kali): semua request tetap 200. Di setiap cek, tiga request yang jatuh pada giliran app2 tertahan 0,92 sampai 2,06 detik lalu dilayani app1 atau app3. Setelah kegagalan ketiga, app2 dilewati, dan app2 kembali menerima request setelah dinyalakan lagi dan `fail_timeout` 30 detik habis. Bukti: `bukti/nginx-health-check-pasif.txt`.
- Catatan untuk eksperimen resiliensi: `docker stop` pada container app butuh 10 detik. `python3 app.py` berjalan sebagai PID 1 dan tidak menangani SIGTERM, jadi Docker baru menghentikannya dengan SIGKILL setelah 10 detik (exit code 137), dan selama itu app masih melayani request. Kalau instance perlu mati seketika, pakai `docker kill` atau `docker stop -t 0`.
- Setiap perintah `docker compose` memunculkan peringatan ``the attribute `version` is obsolete``. Peringatan ini tidak berbahaya dan hilang kalau baris `version: "3.8"` di `docker-compose.yml` dihapus.

## Hasil Load Test Horizontal (3 instance)
- Distribusi request per instance: 300 request dengan concurrency 30, diulang 3 kali. Hasil setiap run sama: app1 100, app2 100, app3 100 (masing-masing 33,3%), 300 sukses dan 0 gagal. Total 900 request terbagi 300/300/300.
- Validasi sisi server: log app1, app2, dan app3 masing-masing mencatat 300 request `GET /`. Log akses Nginx mencatat 300 request untuk setiap alamat upstream, dan ke-900 request berstatus 200 tanpa percobaan ulang.
- Durasi dan latensi: 0,65 sampai 0,66 detik per run, latensi rata-rata 60,7 sampai 61,4 ms, minimum 51,3 ms, maksimum 88,2 ms.
- Kendala: `load_test.py` masih skeleton saat pengujian, jadi dipakai skrip Python sementara dengan parameter yang sama (300 request, 30 thread, timeout 5 detik). Setelah Anggota 3 menyelesaikan `load_test.py`, pengujian bisa diulang dengan `python3 load_test.py`.
- Urutan baris log akses Nginx selama load test tidak selalu app1, app2, app3, karena Nginx baru menulis baris log ketika request selesai diproses. Urutan giliran round robin ditunjukkan dengan 6 request `curl` berurutan, hasilnya app1, app2, app3, app1, app2, app3.
- Run konfirmasi dengan `nginx.conf` final (sesudah baris `error_log` ditambahkan): run pertama pukul 16:20 hasilnya 105/91/104, padahal tidak ada retry maupun error. Penyebabnya sisa cek health check: hitungan gagal app2 masih 3, jadi Nginx mengirim satu request percobaan ke app2 dan menahan request lain ke app2 sampai percobaan itu selesai. Di log, app2 hanya melayani 1 dari 32 request pertama. Run berikutnya pukul 16:22 kembali 100/100/100. Untuk Anggota 3 dan 4: kalau sebuah instance baru saja dimatikan lalu dinyalakan lagi, kirim beberapa request dulu sebelum mengambil angka distribusi.
- Latensi di atas diukur di laptop Linux Anggota 2 lewat Nginx, sedangkan data vertical scaling diukur di laptop Windows Anggota 1 langsung ke `app1`. Untuk membandingkan latensi kedua skenario, keduanya sebaiknya dijalankan ulang di laptop yang sama.
- Bukti: `bukti/horizontal-3-instance.png`, `bukti/horizontal-3-instance-validasi.png`, `bukti/horizontal-3-instance.txt`.

## Hasil Setelah Scale-up (4 instance)
- Perubahan konfigurasi: service `app4` ditambahkan di `docker-compose.yml` (`INSTANCE_ID=app4`, `PORT=8000`, ikut di `depends_on` milik nginx), dan `server app4:8000 max_fails=3 fail_timeout=30s;` ditambahkan di upstream `nginx.conf`. Stack dijalankan ulang dengan `docker compose up --build -d`, lalu `docker compose restart nginx`.
- `docker compose ps` menunjukkan app1, app2, app3, app4, dan nginx berstatus Up. Bukti: `bukti/docker-compose-ps-4-instance.png`.
- Distribusi request per instance: 300 request dengan concurrency 30, diulang 3 kali di laptop yang sama dengan pengujian ulang 3 instance. Setiap run hasilnya app1 75, app2 75, app3 75, app4 75 (masing-masing 25%), 300 sukses dan 0 gagal. Total 900 request terbagi 225/225/225/225.

- Perbandingan rata-rata 3 run (3 instance → 4 instance):
  - Durasi per run: 0,71 → 0,68 detik.
  - Throughput: 422,2 → 439,3 request/detik (naik sekitar 4%).
  - Latensi rata-rata: 60,3 → 58,9 ms.
  - p95: 73,7 → 72,7 ms.
  - Latensi maksimum: 167,6–191,9 ms → 142,7–156,8 ms.
  
- Analisis singkat: distribusi langsung menyesuaikan jumlah backend, tetapi peningkatan performanya kecil. Beban 30 koneksi bersamaan masih sanggup dilayani 3 instance (`app.py` memakai `ThreadingHTTPServer`), latensi p50 sudah mendekati jeda buatan 50 ms, dan semua container berbagi CPU laptop yang sama. Efek yang paling terlihat ada di latensi maksimum, yang turun sekitar 27 ms karena antrean per instance lebih pendek. Pembahasan lengkap ada di bagian 3 `README.md`.

- Kendala:
  - Build pertama gagal di tahap `FROM python:3.12-slim` dengan pesan `failed to fetch anonymous token ... TLS handshake timeout` saat mengunduh image dari Docker Hub. Karena container tidak terbentuk, load test yang terlanjur dijalankan menghasilkan 300 gagal (`URLError: 300`, selesai dalam 41,23 detik). Masalahnya ada di koneksi ke Docker Hub, bukan di kode. Setelah image berhasil diunduh, build dan load test berjalan normal. Output yang gagal tidak dipakai sebagai bukti.
  - Percobaan scale-up pertama hanya mengubah `docker-compose.yml`. Container `app4` sudah berjalan, tetapi tiga run load test tetap 100/100/100 tanpa `app4`, karena `nginx.conf` belum memuat `server app4:8000`. Setelah `nginx.conf` diperbarui dan Nginx di-restart, hasilnya menjadi 75/75/75/75. Pelajaran: pada scaling manual, menambah instance harus selalu diikuti mendaftarkannya ke load balancer.
- Bukti: `bukti/horizontal-3-instance-final.txt`, `bukti/horizontal-4-instance-final.txt`, `bukti/horizontal-4-instance.png`, `bukti/docker-compose-ps-4-instance.png`.

## Hasil Vertical Scaling (1 instance besar)
- Konfigurasi: 1 instance (`app1`) dengan limit `cpus: 2.0`, `memory: 1G`.
- Hasil load test (300 request, concurrency 30): 300 sukses, 0 gagal, selesai dalam 0,84 detik, dengan latensi rata-rata 72,1 ms (min 54,1 ms, max 165,9 ms).
- Analisis singkat: Meski seluruh 300 request berhasil pada beban ringan, latensi maksimum sudah melonjak lebih dari 3x dari jeda buatan `50 ms` menjadi `165,9 ms`. Seluruh beban menumpuk di satu instance sehingga tetap rentan *bottleneck* saat *thundering herd* dan menjadi *Single Point of Failure*.

## Eksperimen Resiliensi (Mematikan 1 Instance Saat Load Test Berjalan)
- Skenario uji: menjalankan `python load_test.py -n 500 -c 5` ke `http://localhost:8080/` pada stack 4 instance, lalu mematikan paksa `app4` secara instan menggunakan `docker compose stop -t 0 app4` (berhenti dalam `0.0s`). Flag `-t 0` dipakai karena `python3 app.py` sebagai PID 1 mengabaikan `SIGTERM` selama 10 detik.
- Hasil load test (`load_test.py`):
  - Total request: 500 (durasi `8,97` detik, throughput `55,7` request/detik).
  - Sukses: `500` | Gagal: `0` (HTTP 502: `0`).
  - Distribusi per instance: `app1`: `167` request (`33,4%`), `app2`: `166` request (`33,2%`), `app3`: `167` request (`33,4%`), `app4`: `0` request (sudah berhenti sebelum sempat menyelesaikan request).
  - Latensi: rata-rata `88,6` ms | min `56,1` ms | p50 `59,4` ms | p95 `79,0` ms | p99 `2058,3` ms | maks `2134,1` ms.
- Analisis perilaku failover & health check pasif:
  - Meski `app4` mati, seluruh 500 request tetap berhasil tanpa satu pun error `502 Bad Gateway` karena direktif `proxy_next_upstream error timeout http_502 http_503 http_504;` otomatis mengalihkan request yang gagal ke `app1`, `app2`, dan `app3`.
  - Dampak deteksi kegagalan terlihat jelas pada *tail latency*: nilai `p50` (`59,4 ms`) dan `p95` (`79,0 ms`) tetap normal, tetapi `p99` melonjak ke `2058,3 ms` dan `maks` ke `2134,1 ms`. Angka sekitar 2 detik ini sesuai dengan `proxy_connect_timeout 2s` saat Nginx mencoba menghubungi `app4` hingga batas `max_fails=3` tercapai, lalu menandai `app4` *temporarily disabled* dan membagi rata seluruh sisa trafik ke 3 instance yang masih hidup.
- Bukti: [`bukti/resiliensi-load-test.png`](bukti/resiliensi-load-test.png), [`bukti/resiliensi-stop-app4.png`](bukti/resiliensi-stop-app4.png).

## Integrasi & Penyusunan Dokumentasi Akhir
- Menggabungkan hasil pengujian dan analisis seluruh anggota (Vertical Scaling, Horizontal 3 instance, Scale-up 4 instance, serta analisis Keterbatasan Simulasi Manual vs *Auto-Scaling* Cloud Asli) ke dalam `README.md`.
- Menambahkan tabel ringkasan perbandingan antar-skenario (Vertical vs Horizontal 3 instance vs Horizontal 4 instance) untuk menjawab studi kasus TicketGo secara menyeluruh.
- Mengecek konsistensi tautan file bukti pada folder `bukti/` dan menyelaraskan catatan eksperimen antara `README.md` dan `JURNAL.md`.

## Log Penggunaan AI (Level 2)

> Wajib diisi sesuai kebijakan Level 2 di [`../RUBRIK-UMUM.md`](../RUBRIK-UMUM.md). Tulis "Tidak memakai AI" pada baris pertama jika memang tidak dipakai. Hanya untuk brainstorming ide/outline — bukan untuk kode/analisis/teks akhir.

| Tanggal | Tool AI | Prompt yang diberikan | Ringkasan saran/ide AI | Bagaimana diolah jadi tulisan/kode sendiri |
|---|---|---|---|---|
| ... | ... | ... | ... | ... |
