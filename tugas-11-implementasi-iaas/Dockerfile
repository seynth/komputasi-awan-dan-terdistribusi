# =============================================================================
# Tugas 11 - Implementasi IaaS: simulasi "VM Linux kustom" milik FoodGo
# Bagian Anggota 1: infrastruktur dasar (base OS, paket, user/direktori,
# COPY, ENTRYPOINT).
#
# Build : docker build -t foodgo-custom-vm .
# Boot  : docker run --rm -it foodgo-custom-vm           (provision.sh jalan)
# Cek   : docker run --rm foodgo-custom-vm which cron    (perintah sekali jalan)
# =============================================================================

# Base OS penuh, BUKAN -slim/-alpine. Analoginya: memilih AMI Ubuntu 22.04
# saat membuat instance EC2. Mulai dari sini, OS jadi tanggung jawab kita.
FROM ubuntu:22.04

LABEL org.opencontainers.image.title="foodgo-custom-vm" \
      org.opencontainers.image.description="Simulasi VM Linux kustom (IaaS) untuk skrip otomasi FoodGo"

# ARG (bukan ENV) supaya mode non-interaktif hanya berlaku saat build.
# Tanpa ini, tzdata memunculkan pertanyaan zona waktu di tengah build. Tidak ada
# yang menjawab, jadi debconf mencetak deretan peringatan dan tzdata memakai
# default '/UTC' (sudah dicoba, hasilnya dicatat di JURNAL.md).
ARG DEBIAN_FRONTEND=noninteractive
ENV TZ=Asia/Jakarta

# Paket sistem untuk skrip otomasi:
#   cron            penjadwal job (modul scheduler, Anggota 3)
#   curl            health check HTTP (modul inti, Anggota 2)
#   rsync           backup folder /data -> /backup (modul inti, Anggota 2)
#   logrotate       rotasi log otomasi (Anggota 3)
#   ca-certificates daftar CA supaya curl bisa memeriksa endpoint HTTPS
#   tzdata          data zona waktu, agar timestamp log memakai WIB
# cron sebenarnya ikut terpasang sebagai dependency logrotate, tapi tetap ditulis
# eksplisit supaya tidak ikut hilang kalau suatu saat logrotate dilepas.
# ps/pgrep/service sudah ada di image ubuntu:22.04, jadi tidak diinstal ulang.
# /etc/localtime ikut diubah karena job cron tidak mewarisi ENV TZ dari
# container; tanpa itu log dari cron tercatat dalam UTC.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        cron \
        curl \
        rsync \
        logrotate \
        ca-certificates \
        tzdata \
    && ln -snf "/usr/share/zoneinfo/${TZ}" /etc/localtime \
    && echo "${TZ}" > /etc/timezone \
    && rm -rf /var/lib/apt/lists/*

# Akun operator, mirip user bawaan AMI cloud (ubuntu / ec2-user).
# /data   : data yang akan di-backup
# /backup : tujuan backup. Sengaja tidak dijadikan VOLUME agar tim bisa
#           menghapusnya saat menguji skenario gagal (Anggota 4).
# Container tetap berjalan sebagai root karena daemon cron butuh root.
# Di IaaS pun pelanggan memegang akses root ke OS-nya sendiri.
RUN useradd --create-home --shell /bin/bash foodgo \
    && mkdir -p /data /backup \
    && chown foodgo:foodgo /data /backup

WORKDIR /opt/provision

# provision.sh tetap milik root (mode 755): user foodgo bisa menjalankan,
# tapi tidak bisa mengubah skrip yang nanti dieksekusi root lewat cron.
# sed membuang CRLF kalau file sempat disimpan dari Windows; tanpa itu
# muncul error "/bin/bash^M: bad interpreter".
COPY provision.sh .
RUN sed -i 's/\r$//' provision.sh \
    && chmod +x provision.sh

# "Tombol power" VM. Isi skrip bash -c di bawah, jika ditulis rapi:
#
#     if [ "$#" -gt 0 ]; then exec "$@"; fi     # ada argumen -> jalankan itu
#     exec /opt/provision/provision.sh          # tanpa argumen -> boot normal
#
# - docker run foodgo-custom-vm            -> provision.sh jalan otomatis,
#                                             seperti user-data saat EC2 menyala
# - docker run foodgo-custom-vm which cron -> hanya menjalankan "which cron"
#                                             (validasi tools / debug)
# Catatan untuk tim: jangan tambahkan CMD di file ini. Argumen apa pun
# dianggap perintah pengganti, sehingga provision.sh tidak akan jalan.
# Taruh perintah penjaga container (cron -f / tail -f) di dalam provision.sh,
# dan pakai path absolut /opt/provision/provision.sh di crontab.
ENTRYPOINT ["/bin/bash", "-c", "if [ \"$#\" -gt 0 ]; then exec \"$@\"; fi; exec /opt/provision/provision.sh", "foodgo-vm"]
