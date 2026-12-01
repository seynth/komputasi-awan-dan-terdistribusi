# =============================================================================
# Uji Modul Scheduler (Anggota 3) - jalankan dari folder root repo:
#     powershell -ExecutionPolicy Bypass -File bukti\anggota3-uji-scheduler.ps1
#
# Hasil:
#     bukti\anggota3-uji-scheduler.log   validasi cron, logrotate, flock, PID 1, docker stop
#     bukti\anggota3-uji-hapus-baris.log eksperimen hapus/ubah baris provision.sh (S01-S07)
# Total waktu sekitar 6-7 menit (menunggu cron beberapa kali).
# =============================================================================
$ErrorActionPreference = 'Continue'
$Repo = Split-Path -Parent $PSScriptRoot
Set-Location $Repo
$LogMain = Join-Path $Repo 'bukti\anggota3-uji-scheduler.log'
$LogExp  = Join-Path $Repo 'bukti\anggota3-uji-hapus-baris.log'
Remove-Item $LogMain, $LogExp -ErrorAction SilentlyContinue
$script:LogFile = $LogMain
$Utf8NoBom = New-Object System.Text.UTF8Encoding $false

function Say([string]$t) { Write-Host $t; Add-Content -Path $script:LogFile -Value $t -Encoding UTF8 }
function Judul([string]$t) { Say ''; Say ('-' * 67); Say "## $t"; Say ('-' * 67) }
# D <argumen docker...> : cetak perintah, output, dan exit code ke log
function D {
    $a = $args
    Say ('$ docker ' + ($a -join ' '))
    $out = & docker @a 2>&1 | ForEach-Object {
        $l = "$_"
        if ($l -eq 'System.Management.Automation.RemoteException') { '' } else { $l }
    }
    $code = $LASTEXITCODE
    $script:LastCode = $code
    foreach ($l in $out) { Say "    $l" }
    Say "[exit code: $code]"
}
# Q <argumen docker...> : ambil output tanpa mencetak (untuk dihitung)
function Q { $a = $args; ((& docker @a 2>&1 | ForEach-Object { "$_" }) -join "`n").Trim() }
function Tunggu([int]$s, [string]$alasan) { Say "... menunggu $s detik ($alasan)"; Start-Sleep -Seconds $s }
function StopDanUkur([string]$nama) {
    $t0 = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - 1
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & docker stop $nama 2>&1 | Out-Null
    $sw.Stop()
    Say ('$ docker stop ' + $nama + '   -> selesai dalam ' + [math]::Round($sw.Elapsed.TotalSeconds, 1) + ' detik')
    Say ('    ExitCode container: ' + (Q inspect -f '{{.State.ExitCode}}' $nama))
    $t1 = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 1
    Say 'Sinyal yang dikirim docker (event kill, signal=15 SIGTERM / 9 SIGKILL) dan waktu container mati:'
    D events --since $t0 --until $t1 --filter "container=$nama" --filter event=kill --filter event=die
}

# Data contoh untuk /data, disalin sebelum container start agar backup saat boot juga berisi file
$Tmp = Join-Path $env:TEMP 'foodgo-a3-uji'
Remove-Item $Tmp -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path (Join-Path $Tmp 'data') -Force | Out-Null
[IO.File]::WriteAllText((Join-Path $Tmp 'data\transaksi.txt'), "Data transaksi FoodGo`n", $Utf8NoBom)
[IO.File]::WriteAllText((Join-Path $Tmp 'data\config.ini'), "Config sistem`n", $Utf8NoBom)

function BuatContainer([string]$nama, [string]$image) {
    & docker rm -f $nama 2>&1 | Out-Null
    & docker create --name $nama $image 2>&1 | Out-Null
    foreach ($f in 'transaksi.txt', 'config.ini') {
        & docker cp (Join-Path $Tmp "data\$f") "${nama}:/data/$f" 2>&1 | Out-Null
    }
    & docker start $nama 2>&1 | Out-Null
}

Say 'Uji Modul Scheduler provision.sh - Anggota 3'
Say ('Waktu mulai (host): ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
Say ('Docker: ' + (Q version --format 'client {{.Client.Version}}, server {{.Server.Version}}'))

# ---------------------------------------------------------------------------
Judul '1. Build image'
# Docker Desktop di Windows kadang mengunci file context sesaat ("being used by another
# process"), jadi build dicoba sampai 3 kali. Kalau tetap gagal, uji dihentikan supaya
# hasilnya tidak diam-diam memakai image lama.
for ($i = 1; $i -le 3; $i++) {
    D build -q -t foodgo-custom-vm .
    if ($script:LastCode -eq 0) { break }
    if ($i -lt 3) { Say "... build gagal, dicoba lagi dalam 5 detik (percobaan $($i + 1) dari 3)"; Start-Sleep -Seconds 5 }
}
if ($script:LastCode -ne 0) { throw 'Build image foodgo-custom-vm gagal. Uji dihentikan agar tidak memakai image lama.' }

# ---------------------------------------------------------------------------
# Siapkan image eksperimen (satu perubahan per image) dan jalankan bersamaan,
# supaya waktu tunggu cron cukup sekali.
$Exp = [ordered]@{
    'S01'  = @{ Ket = "chmod 0644 diganti chmod 0664 (cron.d jadi group-writable)"; Pola = '(?m)^    chmod 0644 "\$CRON_FILE"'; Ganti = '    chmod 0664 "$$CRON_FILE"' }
    'S01b' = @{ Ket = 'baris chmod 0644 $CRON_FILE dihapus';                        Pola = '(?m)^    chmod 0644 "\$CRON_FILE"'; Ganti = '' }
    'S02'  = @{ Ket = "baris 'start_cron || exit 1' dihapus";                        Pola = '(?m)^    start_cron \|\| exit 1\r?$'; Ganti = '' }
    'S03'  = @{ Ket = "baris 'keep_alive' di fungsi boot dihapus";                   Pola = '(?m)^    keep_alive\r?$'; Ganti = '' }
    'S04'  = @{ Ket = "baris 'trap shutdown TERM INT' dihapus";                      Pola = '(?m)^    trap shutdown TERM INT\r?$'; Ganti = '' }
    'S05'  = @{ Ket = "job cron memanggil 'provision.sh boot' (bukan 'run')";        Pola = '\$\{SCRIPT_PATH\} run >/dev/null'; Ganti = '$${SCRIPT_PATH} boot >/dev/null' }
    'S06'  = @{ Ket = "baris SHELL= dan PATH= di file cron dihapus";                 Pola = '(?m)^(SHELL=/bin/bash|PATH=/usr/local/sbin:.*)\r?$'; Ganti = '' }
    'S07'  = @{ Ket = "baris 'acquire_lock || exit 0' dihapus";                      Pola = '(?m)^    acquire_lock \|\| exit 0\r?$'; Ganti = '' }
}
$Asli = [IO.File]::ReadAllText((Join-Path $Repo 'provision.sh'))
foreach ($k in $Exp.Keys) {
    $e = $Exp[$k]
    $n = [regex]::Matches($Asli, $e.Pola).Count
    $harap = 1; if ($k -eq 'S06') { $harap = 2 }
    if ($n -ne $harap) { throw "Eksperimen ${k}: pola ditemukan $n kali (harusnya $harap). provision.sh berubah?" }
    $dir = Join-Path $Tmp $k
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Copy-Item (Join-Path $Repo 'Dockerfile') $dir
    [IO.File]::WriteAllText((Join-Path $dir 'provision.sh'), ($Asli -creplace $e.Pola, $e.Ganti), $Utf8NoBom)
    $tag = 'foodgo-a3exp:' + $k.ToLower()
    & docker build -q -t $tag $dir 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Build $tag gagal" }
}

# ---------------------------------------------------------------------------
Judul '2. Boot container (tanpa argumen -> provision.sh boot sebagai PID 1)'
BuatContainer 'foodgo-a3' 'foodgo-custom-vm'
foreach ($k in $Exp.Keys) { BuatContainer ('a3-' + $k.ToLower()) ('foodgo-a3exp:' + $k.ToLower()) }
& docker exec -d a3-s07 flock /run/foodgo-backup.lock sleep 600 2>&1 | Out-Null
Start-Sleep -Seconds 3
Say ('Container start: ' + (Get-Date -Format 'HH:mm:ss'))
D logs foodgo-a3
D exec foodgo-a3 ps -o 'pid,ppid,user,args' -e
D exec foodgo-a3 ls -l /etc/cron.d/foodgo-backup
D exec foodgo-a3 cat /etc/cron.d/foodgo-backup
D exec foodgo-a3 cat /etc/logrotate.d/foodgo-automation

# ---------------------------------------------------------------------------
Judul '3. Cron memicu backup otomatis tanpa trigger manual'
Tunggu 130 'minimal dua kali giliran cron'
Say ('Waktu cek: ' + (Get-Date -Format 'HH:mm:ss'))
D logs foodgo-a3
D exec foodgo-a3 ls -l /backup
D exec foodgo-a3 grep -c SUCCESS /var/log/automation.log
D exec foodgo-a3 cat /var/log/automation-error.log

# ---------------------------------------------------------------------------
$script:LogFile = $LogExp
Say 'Eksperimen hapus/ubah baris provision.sh - Anggota 3'
Say ('Waktu cek: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' (semua container sudah berjalan sekitar 130 detik)')
Say 'Setiap eksperimen memakai salinan provision.sh dengan satu perubahan. /data berisi 2 file contoh.'
Say 'Pembanding: container foodgo-a3 (provision.sh asli), lihat anggota3-uji-scheduler.log bagian 3.'
Say ('Jumlah SUCCESS di container asli: ' + (Q exec foodgo-a3 grep -c SUCCESS /var/log/automation.log))
foreach ($k in $Exp.Keys) {
    $c = 'a3-' + $k.ToLower()
    Judul ("$k - " + $Exp[$k].Ket)
    $diff = Compare-Object ($Asli -split "`r?`n") ((Get-Content -Raw (Join-Path $Tmp "$k\provision.sh")) -split "`r?`n") |
            ForEach-Object { '    ' + $(if ($_.SideIndicator -eq '<=') { '< ' } else { '> ' }) + $_.InputObject }
    Say 'Perubahan (< asli, > eksperimen):'; foreach ($l in $diff) { Say $l }
    D ps -a --filter "name=^$c$" --format '{{.Status}}'
    switch ($k) {
        'S01'  { D exec $c ls -l /etc/cron.d/foodgo-backup; D exec $c grep -c SUCCESS /var/log/automation.log; D exec $c ls /backup }
        'S01b' { D exec $c ls -l /etc/cron.d/foodgo-backup; D exec $c grep -c SUCCESS /var/log/automation.log }
        'S02'  { D exec $c pgrep -a cron; D exec $c grep -c SUCCESS /var/log/automation.log; D exec $c ls /backup }
        'S03'  { D logs $c }
        'S04'  { D exec $c grep -c SUCCESS /var/log/automation.log }
        'S05'  { D exec $c pgrep -c -x tail; D exec $c ps -o 'pid,ppid,args' -e }
        'S06'  { D exec $c cat /etc/cron.d/foodgo-backup; D exec $c grep -c SUCCESS /var/log/automation.log }
        'S07'  { D exec $c pgrep -a flock; D exec $c grep -c WARN /var/log/automation.log; D exec $c grep -c SUCCESS /var/log/automation.log }
    }
}

# ---------------------------------------------------------------------------
$script:LogFile = $LogMain
Judul '4. Log rotation (logrotate dipaksa), lalu cron tetap menulis ke log baru'
D exec foodgo-a3 logrotate -f -v /etc/logrotate.d/foodgo-automation
D exec foodgo-a3 ls -l /var/log
Tunggu 65 'satu giliran cron setelah rotasi'
D exec foodgo-a3 cat /var/log/automation.log
Say 'docker logs tetap mengikuti file baru (tail -F):'
D logs --tail 3 foodgo-a3

# ---------------------------------------------------------------------------
Judul '5. Kunci flock: run dilewati saat backup sebelumnya masih berjalan'
Say 'Simulasi backup lama: kunci dipegang proses lain selama 70 detik.'
D exec -d foodgo-a3 flock /run/foodgo-backup.lock sleep 70
Tunggu 65 'giliran cron saat kunci masih dipegang'
D exec foodgo-a3 grep WARN /var/log/automation.log

# ---------------------------------------------------------------------------
Judul '6. Container vs VM: proses dan kernel'
Say 'Proses dilihat dari DALAM container (PID namespace sendiri):'
D exec foodgo-a3 ps -o 'pid,ppid,args' -e
Say 'Proses yang sama dilihat dari HOST (PID asli di kernel host):'
D top foodgo-a3 -o 'pid,ppid,args'
Say 'Kernel di dalam container vs kernel milik Docker host:'
D exec foodgo-a3 uname -r
D info --format '{{.KernelVersion}} / {{.OperatingSystem}}'
D exec foodgo-a3 grep PRETTY_NAME /etc/os-release

# ---------------------------------------------------------------------------
Judul '7. Overhead: waktu start dan pemakaian memori'
$sw = [Diagnostics.Stopwatch]::StartNew(); & docker run --rm foodgo-custom-vm true 2>&1 | Out-Null; $sw.Stop()
Say ('$ docker run --rm foodgo-custom-vm true   -> ' + [math]::Round($sw.Elapsed.TotalSeconds, 2) + ' detik (buat container, jalankan, hapus)')
D stats --no-stream --format '{{.Name}}  CPU {{.CPUPerc}}  MEM {{.MemUsage}}  PIDS {{.PIDs}}' foodgo-a3
D images foodgo-custom-vm

# ---------------------------------------------------------------------------
Judul '8. docker restart: provisioning ulang seperti VM di-reboot'
D restart foodgo-a3
Start-Sleep -Seconds 3
D logs --tail 9 foodgo-a3
D exec foodgo-a3 pgrep -a cron

# ---------------------------------------------------------------------------
Judul '9. docker stop: PID 1 menangani SIGTERM lewat trap'
StopDanUkur 'foodgo-a3'
D logs --tail 2 foodgo-a3

$script:LogFile = $LogExp
Judul 'S04 (lanjutan) - docker stop pada container tanpa trap'
Say 'Pembanding dengan trap: anggota3-uji-scheduler.log bagian 9.'
StopDanUkur 'a3-s04'
D logs --tail 2 a3-s04

# Bersih-bersih
$script:LogFile = $LogMain
foreach ($k in $Exp.Keys) { & docker rm -f ('a3-' + $k.ToLower()) 2>&1 | Out-Null }
& docker rm -f foodgo-a3 2>&1 | Out-Null
Say ''
Say ('Waktu selesai: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
Write-Host "`nSelesai. Log: $LogMain dan $LogExp"