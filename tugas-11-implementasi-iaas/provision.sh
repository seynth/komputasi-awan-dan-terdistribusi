#!/bin/bash
# Tugas 11 - Script Otomasi Perusahaan (Modul Inti - Anggota 2)
# Skenario: Backup otomatis folder /data ke /backup dengan timestamp + error handling

set -uo pipefail

SOURCE_DIR="/data"
BACKUP_DIR="/backup"
LOG_FILE="/var/log/automation.log"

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

# Eksekusi Modul Inti 
run_backup

