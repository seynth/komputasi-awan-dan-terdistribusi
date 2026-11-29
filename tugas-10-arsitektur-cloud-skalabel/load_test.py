"""
Tugas 10 - Load Test Sederhana

Mengirim banyak request konkuren ke Load Balancer (http://localhost:8080)
dan menghitung berapa kali masing-masing instance app menangani request,
untuk membuktikan distribusi beban.

Contoh pemakaian:
    python load_test.py                                   # 300 request, 30 thread, ke Nginx
    python load_test.py -n 600 -c 60                      # ubah jumlah request & thread
    python load_test.py --url http://localhost:8000/      # langsung ke 1 instance (vertical)
"""

import argparse  # parameter bisa diubah dari command line
import urllib.error  # membedakan error HTTP (mis. 502) dari error koneksi
import urllib.request
import threading
import time
from collections import Counter

TARGET_URL = "http://localhost:8080/"
TOTAL_REQUESTS = 300
CONCURRENCY = 30
TIMEOUT = 5  # timeout per request (detik), sebelumnya ditulis langsung di urlopen

hasil = Counter()
lock = threading.Lock()

# data tambahan yang dikumpulkan selama tes
latensi_sukses = []  # latensi (ms) setiap request yang sukses
jenis_error = Counter()  # rincian kegagalan, mis. "HTTP 502", "timeout"


def kirim_request(url, timeout, semaphore):  # url, timeout, semaphore jadi parameter
    # TODO 1: lakukan GET request ke TARGET_URL, baca body response
    # (yang berisi INSTANCE_ID dari app/app.py), lalu update `hasil`
    # (Counter) dengan lock supaya thread-safe.
    mulai = time.perf_counter()  # catat waktu mulai untuk menghitung latensi
    try:
        with urllib.request.urlopen(url, timeout=timeout) as resp:
            body = resp.read().decode()
        latensi_ms = (time.perf_counter() - mulai) * 1000  # hitung latensi dalam milidetik

        # TODO 2  format response app.py
        # "Ditangani oleh instance: app1", jadi ambil teks setelah titik dua.
        if ":" in body:
            instance_id = body.rsplit(":", 1)[1].strip()
        else:
            instance_id = "TIDAK_DIKENALI"

        with lock:
            hasil[instance_id] += 1
            latensi_sukses.append(latensi_ms)
    except urllib.error.HTTPError as e:  # Nginx membalas, tapi status error (502/503/504)
        with lock:
            hasil["ERROR"] += 1
            jenis_error[f"HTTP {e.code}"] += 1
    except Exception as e:  # sekarang jenis error ikut dicatat
        with lock:
            hasil["ERROR"] += 1
            jenis_error[type(e).__name__] += 1  #  mis. "TimeoutError", "URLError"
    finally:
        semaphore.release()  # beri slot ke thread berikutnya (TODO 3)


def persentil(data_terurut, p):  # hitung persentil (mis. p95) dari list yang sudah urut
    if not data_terurut:
        return 0.0
    indeks = round(p / 100 * (len(data_terurut) - 1))
    return data_terurut[indeks]


def main():
    # baca parameter dari command line, nilai default sama dengan skeleton
    parser = argparse.ArgumentParser(description="Load test sederhana Tugas 10")
    parser.add_argument("--url", default=TARGET_URL, help="URL tujuan")
    parser.add_argument("-n", "--requests", type=int, default=TOTAL_REQUESTS, help="jumlah request")
    parser.add_argument("-c", "--concurrency", type=int, default=CONCURRENCY, help="jumlah thread bersamaan")
    parser.add_argument("-t", "--timeout", type=float, default=TIMEOUT, help="timeout per request (detik)")
    args = parser.parse_args()

    print(f"Mengirim {args.requests} request dengan concurrency {args.concurrency} "
          f"ke {args.url} (timeout {args.timeout:g} detik) ...")  # pakai nilai dari args
    start = time.time()

    # TODO 3 semaphore membatasi thread aktif maksimal
    # concurrency. Thread baru hanya dibuat setelah ada slot kosong.
    semaphore = threading.Semaphore(args.concurrency)

    threads = []
    for _ in range(args.requests):  # pakai args.requests
        semaphore.acquire()  # tunggu sampai ada slot kosong
        t = threading.Thread(target=kirim_request, args=(args.url, args.timeout, semaphore))
        threads.append(t)
        t.start()

    for t in threads:
        t.join()

    durasi = time.time() - start
    print(f"\nSelesai dalam {durasi:.2f} detik")

    # distribusi diurutkan berdasarkan nama instance (app1, app2, ...) dan
    # ditampilkan beserta persentasenya; ERROR dipisah ke ringkasan di bawah.
    sukses = sum(j for i, j in hasil.items() if i != "ERROR")
    gagal = hasil["ERROR"]
    print("Distribusi beban per instance:")
    for instance_id in sorted(i for i in hasil if i != "ERROR"):
        jumlah = hasil[instance_id]
        persen = jumlah / sukses * 100 if sukses else 0  # [BARU]
        print(f"  {instance_id}: {jumlah} request ({persen:.1f}%)")

    # ringkasan sukses/gagal, throughput, dan latensi
    print(f"\nSukses : {sukses}")
    print(f"Gagal  : {gagal}")
    for jenis, jumlah in jenis_error.most_common():
        print(f"  - {jenis}: {jumlah}")
    print(f"Throughput: {args.requests / durasi:.1f} request/detik")

    if latensi_sukses:
        data = sorted(latensi_sukses)
        rata = sum(data) / len(data)
        print(f"Latensi (ms): rata-rata {rata:.1f} | min {data[0]:.1f} | "
              f"p50 {persentil(data, 50):.1f} | p95 {persentil(data, 95):.1f} | "
              f"p99 {persentil(data, 99):.1f} | maks {data[-1]:.1f}")


if __name__ == "__main__":
    main()