# Jurnal Proses — Tugas 10

## Setup Nginx & multi-instance
- Kendala saat konfigurasi upstream: ...

## Hasil Load Test Horizontal (3 instance)
- Distribusi request per instance: ...

## Hasil Setelah Scale-up (4 instance)
- Distribusi request per instance: ...

## Hasil Vertical Scaling (1 instance besar)
- Konfigurasi: 1 instance (`app1`) dengan limit `cpus: 2.0`, `memory: 1G`.
- Hasil load test (300 request, concurrency 30): 300 sukses, 0 gagal, selesai dalam 0,84 detik, dengan latensi rata-rata 72,1 ms (min 54,1 ms, max 165,9 ms).
- Analisis singkat: Meski seluruh 300 request berhasil pada beban ringan, latensi maksimum sudah melonjak lebih dari 3x dari jeda buatan `50 ms` menjadi `165,9 ms`. Seluruh beban menumpuk di satu instance sehingga tetap rentan *bottleneck* saat *thundering herd* dan menjadi *Single Point of Failure*.

## Log Penggunaan AI (Level 2)

> Wajib diisi sesuai kebijakan Level 2 di [`../RUBRIK-UMUM.md`](../RUBRIK-UMUM.md). Tulis "Tidak memakai AI" pada baris pertama jika memang tidak dipakai. Hanya untuk brainstorming ide/outline — bukan untuk kode/analisis/teks akhir.

| Tanggal | Tool AI | Prompt yang diberikan | Ringkasan saran/ide AI | Bagaimana diolah jadi tulisan/kode sendiri |
|---|---|---|---|---|
| ... | ... | ... | ... | ... |
