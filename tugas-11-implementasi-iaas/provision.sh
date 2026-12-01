#!/bin/bash
# Tugas 11 - Script Otomasi Perusahaan
#   Modul Inti      (Anggota 2): backup /data ke /backup dengan timestamp + error handling
#   Modul Scheduler (Anggota 3): cron, log rotation, dan menjaga container tetap hidup
#
# Mode pemanggilan:
#   provision.sh boot   menyiapkan cron + logrotate, backup pertama, lalu jaga container
#   provision.sh run    satu kali backup saja (dipakai cron dan uji manual)
#   provision.sh        tanpa argumen: "boot" jika skrip ini PID 1 (dijalankan ENTRYPOINT),
#                       selain itu "run" (misalnya bash /opt/provision/provision.sh dari shell)

set -uo pipefail

SOURCE_DIR="/data"
BACKUP_DIR="/backup"
LOG_FILE="/var/log/automation.log"

# --- Konfigurasi modul scheduler ---
SCRIPT_PATH="$(readlink -f "$0")"                  # path absolut skrip ini, dipakai di crontab
CRON_FILE="/etc/cron.d/foodgo-backup"              # nama tanpa titik, syarat file di /etc/cron.d
CRON_SCHEDULE="${CRON_SCHEDULE:-* * * * *}"        # default tiap menit; bisa diganti: docker run -e CRON_SCHEDULE=...
ERR_LOG="/var/log/automation-error.log"            # stderr job cron (pesan mentah rsync, dll.)
LOGROTATE_CONF="/etc/logrotate.d/foodgo-automation"
LOCK_FILE="/run/foodgo-backup.lock"                # mencegah dua backup berjalan bersamaan

mkdir -p "$(dirname "$LOG_FILE")"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" | tee -a "$LOG_FILE"
}

run_backup() {
    local timestamp
    timestamp="$(date '+%Y%m%d-%H%M%S')"
    local target_dir="${BACKUP_DIR}/backup-${timestamp}"

    log "[INFO] Memulai proses backup dari ${SOURCE_DIR} ke ${target_dir}"

    # Error handling 1: pastikan folder sumber tersedia
    if [ ! -d "$SOURCE_DIR" ]; then
        log "[ERROR] Folder sumber ${SOURCE_DIR} tidak ditemukan. Backup dibatalkan."
        return 1
    fi

    # Error handling 2: pastikan folder sumber tidak kosong
    if [ -z "$(ls -A "$SOURCE_DIR")" ]; then
        log "[WARN] Folder sumber ${SOURCE_DIR} kosong. Tidak ada file yang di-backup."
        return 1
    fi

    # Pastikan folder tujuan backup tersedia
    if ! mkdir -p "$target_dir"; then
        log "[ERROR] Gagal membuat folder tujuan ${target_dir}."
        return 1
    fi

    # Eksekusi backup (prioritas rsync jika tersedia, fallback ke cp)
    if command -v rsync >/dev/null 2>&1; then
        if rsync -a "${SOURCE_DIR}/" "${target_dir}/"; then
            log "[SUCCESS] Backup dengan rsync berhasil disimpan di ${target_dir}"
            return 0
        else
            log "[ERROR] Proses rsync gagal saat menyalin ke ${target_dir}"
            return 1
        fi
    else
        if cp -a "${SOURCE_DIR}/." "${target_dir}/"; then
            log "[SUCCESS] Backup dengan cp berhasil disimpan di ${target_dir}"
            return 0
        else
            log "[ERROR] Proses cp gagal saat menyalin ke ${target_dir}"
            return 1
        fi
    fi
}

# Modul Scheduler

# Kunci file: kalau backup menit sebelumnya belum selesai, run ini dilewati.
# File descriptor 9 tetap terbuka sampai proses selesai, jadi kunci ikut lepas
# otomatis saat skrip keluar (termasuk kalau skrip crash).
acquire_lock() {
    exec 9>"$LOCK_FILE"
    if ! flock -n 9; then
        log "[WARN] Backup sebelumnya masih berjalan. Run ini dilewati."
        return 1
    fi
}

# Rotasi log otomasi. Di VM biasa, logrotate dipicu timer systemd; di container
# tidak ada systemd, jadi kita memicunya sendiri lewat cron (lihat setup_cron).
setup_logrotate() {
    cat > "$LOGROTATE_CONF" <<EOF
${LOG_FILE} ${ERR_LOG} {
    su root root
    daily
    maxsize 1M
    rotate 7
    missingok
    notifempty
    compress
    delaycompress
    create 0644 root root
}
EOF
    chmod 0644 "$LOGROTATE_CONF"
    log "[INFO] Konfigurasi logrotate ditulis ke ${LOGROTATE_CONF} (harian atau >1 MB, simpan 7 arsip)"
}

# Menulis jadwal ke /etc/cron.d. Syarat dari cron(8): file milik root, tidak
# boleh group/other-writable, dan nama file tanpa titik. Kalau syarat dilanggar,
# cron diam-diam melewati file ini.
setup_cron() {
    local fields
    read -r -a fields <<< "$CRON_SCHEDULE"
    if [ "${#fields[@]}" -ne 5 ]; then
        log "[ERROR] CRON_SCHEDULE '${CRON_SCHEDULE}' tidak valid (harus 5 kolom). Contoh: */5 * * * *"
        return 1
    fi

    # Job cron tidak mewarisi environment container, jadi SHELL dan PATH ditulis eksplisit.
    # stdout dibuang karena log() sudah menulis ke ${LOG_FILE}; tanpa itu cron mencoba
    # mengirim output lewat email, padahal image ini tidak punya mail server.
    cat > "$CRON_FILE" <<EOF
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
# menit jam tgl bln hari  user  perintah
${CRON_SCHEDULE} root ${SCRIPT_PATH} run >/dev/null 2>>${ERR_LOG}
0 * * * * root /usr/sbin/logrotate ${LOGROTATE_CONF} >/dev/null 2>>${ERR_LOG}
EOF
    chown root:root "$CRON_FILE"
    chmod 0644 "$CRON_FILE"
    log "[INFO] Jadwal cron ditulis ke ${CRON_FILE}: backup '${CRON_SCHEDULE}', logrotate tiap jam"
}

start_cron() {
    if ! command -v cron >/dev/null 2>&1; then
        log "[ERROR] Binary cron tidak ditemukan. Scheduler tidak bisa dijalankan."
        return 1
    fi
    if pgrep -x cron >/dev/null; then
        log "[INFO] Daemon cron sudah berjalan (PID $(pgrep -xo cron))."
        return 0
    fi
    # Sisa pidfile dari run sebelumnya (docker restart) tidak dibutuhkan lagi.
    rm -f /var/run/crond.pid
    if cron; then
        log "[INFO] Daemon cron aktif (PID $(pgrep -xo cron))."
    else
        log "[ERROR] Gagal menjalankan daemon cron."
        return 1
    fi
}

# Dipanggil saat docker stop (SIGTERM) atau Ctrl+C (SIGINT). Kernel tidak
# menjalankan aksi default sinyal untuk PID 1, jadi tanpa handler ini docker stop
# menunggu 10 detik lalu memaksa SIGKILL.
shutdown() {
    # tail dimatikan dulu supaya pesan di bawah tidak tercetak dua kali di docker logs
    [ -n "${TAIL_PID:-}" ] && kill "$TAIL_PID" 2>/dev/null
    log "[INFO] Sinyal stop diterima. Mematikan cron dan menutup VM."
    pkill -x cron 2>/dev/null
    exit 0
}

# Menjaga container tetap hidup: container berhenti begitu PID 1 keluar.
# tail -F menampilkan log otomasi ke docker logs dan tetap mengikuti file
# baru setelah logrotate. wait (bukan tail di foreground) dipakai agar bash
# bisa langsung menjalankan trap saat sinyal datang.
keep_alive() {
    trap shutdown TERM INT
    log "[INFO] VM siap. Menunggu jadwal cron berikutnya (log diteruskan ke docker logs)."
    tail -n 0 -F "$LOG_FILE" &
    TAIL_PID=$!
    wait "$TAIL_PID"
}

boot() {
    log "[INFO] ===== Boot VM: provisioning dimulai (PID $$) ====="
    setup_logrotate
    setup_cron || exit 1
    start_cron || exit 1
    # Backup pertama saat VM menyala, sebagai proses terpisah supaya kunci
    # flock-nya lepas sebelum cron mulai bekerja.
    "$SCRIPT_PATH" run
    keep_alive
}

run_once() {
    acquire_lock || exit 0
    run_backup
}

# Menentukan mode. ENTRYPOINT menjalankan skrip ini sebagai PID 1. Dengan
# docker run --init, PID 1 adalah docker-init (tini) dan skrip ini anaknya.
detect_mode() {
    if [ "$$" -eq 1 ]; then
        echo boot
    elif [ "$PPID" -eq 1 ] && grep -qxE 'docker-init|tini' /proc/1/comm 2>/dev/null; then
        echo boot
    else
        echo run
    fi
}

MODE="${1:-$(detect_mode)}"
case "$MODE" in
    boot) boot ;;
    run)  run_once ;;
    *)    echo "Pemakaian: $0 [boot|run]" >&2; exit 2 ;;
esac