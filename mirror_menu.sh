#!/usr/bin/env bash
# ==============================================================================
# Mirroring & Download Interactive Menu (TUI) untuk Google Cloud Shell & VPS
# Eksekusi langsung semua metode dari cheatsheet (tanpa install GUI/desktop).
# ==============================================================================

set -u

# Warna
CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

# Default tracker torrent
DEFAULT_TRACKERS="udp://tracker.opentrackr.org:1337/announce,udp://tracker.torrent.eu.org:451/announce,udp://open.stealth.si:80/announce,http://opentrackr.org"

header() {
  clear 2>/dev/null || true
  echo -e "${CYAN}${BOLD}================================================================${NC}"
  echo -e "${CYAN}${BOLD}         MIRRORING & DOWNLOAD MENU — CLOUD SHELL / VPS          ${NC}"
  echo -e "${CYAN}${BOLD}================================================================${NC}"
  echo -e "  Direktori aktif : ${YELLOW}$(pwd)${NC}"
  echo -e "${CYAN}----------------------------------------------------------------${NC}"
}

pause() {
  echo ""
  read -r -p "Tekan [Enter] untuk kembali ke menu..." _
}

# Helper untuk memilih file dari folder saat ini atau ketik manual
pick_file() {
  local prompt_msg="$1"
  local var_name="$2"
  local files=()
  local i=1

  while IFS= read -r f; do
    files+=("$f")
  done < <(find . -maxdepth 1 -type f ! -name ".*" -printf "%f\n" 2>/dev/null | sort)

  if [[ "${#files[@]}" -gt 0 ]]; then
    echo -e "${BLUE}File di direktori saat ini:${NC}"
    for f in "${files[@]}"; do
      local sz
      sz="$(du -h "$f" 2>/dev/null | cut -f1)"
      printf "  [%2d] %s (%s)\n" "$i" "$f" "$sz"
      ((i++))
    done
    echo ""
  fi

  read -r -p "$prompt_msg (nomor file atau path): " input
  if [[ "$input" =~ ^[0-9]+$ ]] && [[ "$input" -ge 1 ]] && [[ "$input" -le "${#files[@]}" ]]; then
    printf -v "$var_name" '%s' "${files[$((input - 1))]}"
  else
    # Hilangkan kutip ganda jika user mem-paste path ber-kutip
    input="${input%\"}"
    input="${input#\"}"
    printf -v "$var_name" '%s' "$input"
  fi
}

# Helper auto-convert OneDrive / SharePoint share link ke direct download.aspx?share=
convert_onedrive_link() {
  local raw_url="$1"
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$raw_url" << 'PYEOF'
import re, sys

url = sys.argv[1].strip()
# Jika sudah format download.aspx?share=..., kembalikan apa adanya
if re.search(r'/_layouts/15/download\.aspx\?share=[^&]+', url, re.I):
    print(url)
    raise SystemExit(0)

# Match OneDrive/SharePoint link: https://host/:u:/g/personal/<user>/<id> atau /sites/<site>/<id>
m = re.match(
    r'^(https?://[^/]+)/:[a-z]+:/[a-z]/((?:personal|sites)/[^/]+)/([^/?#]+)',
    url,
    re.I,
)
if m:
    host, scope, share_id = m.groups()
    print(f"{host}/{scope}/_layouts/15/download.aspx?share={share_id}")
else:
    print(url)
PYEOF
  else
    echo "$raw_url"
  fi
}

# (1) Download Direct OneDrive
menu_onedrive_direct() {
  header
  echo -e "${BOLD}(1) DOWNLOAD — ONEDRIVE (Auto-Convert Share Link)${NC}"
  echo ""
  read -r -p "Paste Share Link / Direct URL OneDrive: " raw_url
  if [[ -z "$raw_url" ]]; then
    echo -e "${RED}[ERROR]${NC} URL tidak boleh kosong."
    pause
    return
  fi

  local od_url
  od_url="$(convert_onedrive_link "$raw_url")"

  echo ""
  if [[ "$od_url" != "$raw_url" ]]; then
    echo -e "${GREEN}[CONVERTED]${NC} Link berhasil dikonversi ke Direct Download:"
    echo -e "  ${CYAN}${od_url}${NC}"
  else
    echo -e "${YELLOW}[INFO]${NC} Menggunakan URL apa adanya:"
    echo -e "  ${CYAN}${od_url}${NC}"
  fi

  echo ""
  echo "Pilih tindakan:"
  echo "  [1] Download dengan aria2c (disarankan di VPS/Cloud Shell)"
  echo "  [2] Download dengan wget"
  echo "  [3] Selesai (hanya convert link)"
  echo "  [0] Batal / Kembali"
  read -r -p "Pilihan Anda [1]: " sub
  sub="${sub:-1}"

  case "$sub" in
    1)
      read -r -p "Nama file output (kosongkan untuk otomatis): " out_name
      if [[ -n "$out_name" ]]; then
        aria2c -x 16 -s 16 -k 1M -c -o "$out_name" "$od_url"
      else
        aria2c -x 16 -s 16 -k 1M -c "$od_url"
      fi
      ;;
    2)
      read -r -p "Nama file output (kosongkan untuk otomatis): " out_name
      if [[ -n "$out_name" ]]; then
        wget --content-disposition -c -O "$out_name" "$od_url"
      else
        wget --content-disposition -c "$od_url"
      fi
      ;;
    3)
      echo -e "${GREEN}[OK]${NC} Silakan salin link direct di atas."
      ;;
    *)
      echo "Dibatalkan."
      ;;
  esac
  pause
}

# (2) Upload Direct OneDrive (rclone)
menu_rclone_upload() {
  header
  echo -e "${BOLD}(8) UPLOAD — ONEDRIVE (rclone Multi-Thread + Auto-Link)${NC}"
  echo ""
  local filename=""
  pick_file "Pilih file yang akan di-upload" filename
  if [[ -z "$filename" ]] || [[ ! -e "$filename" ]]; then
    echo -e "${RED}[ERROR]${NC} File '${filename}' tidak ditemukan."
    pause
    return
  fi

  read -r -p "Remote tujuan [OneDriveDedy:Mirror]: " remote
  remote="${remote:-OneDriveDedy:Mirror}"
  read -r -p "Chunk size [120M]: " chunk_size
  chunk_size="${chunk_size:-120M}"
  read -r -p "Multi-thread streams [8]: " streams
  streams="${streams:-8}"
  read -r -p "Multi-thread cutoff [50M]: " cutoff
  cutoff="${cutoff:-50M}"

  echo ""
  echo -e "${GREEN}[RUN]${NC} rclone copy \"$filename\" \"$remote\" -P --onedrive-chunk-size $chunk_size --multi-thread-streams $streams --multi-thread-cutoff $cutoff"
  echo ""
  if rclone copy "$filename" "$remote" -P \
    --onedrive-chunk-size "$chunk_size" \
    --multi-thread-streams "$streams" \
    --multi-thread-cutoff "$cutoff"; then
    local base_name remote_path share_link direct_link
    base_name="$(basename "$filename")"
    if [[ "$remote" == *: ]]; then
      remote_path="${remote}${base_name}"
    else
      remote_path="${remote%/}/${base_name}"
    fi
    echo ""
    echo -e "${BLUE}[INFO]${NC} Mengambil link file dari ${remote_path}..."
    if share_link="$(rclone link "$remote_path" 2>&1)"; then
      echo ""
      echo -e "${CYAN}================================================================${NC}"
      echo -e "${GREEN}Share Link      :${NC} ${share_link}"
      direct_link="$(convert_onedrive_link "$share_link")"
      if [[ "$direct_link" != "$share_link" ]]; then
        echo -e "${CYAN}Direct Download :${NC} ${direct_link}"
      fi
      echo -e "${CYAN}================================================================${NC}"
    else
      echo -e "${YELLOW}[WARN]${NC} Gagal membuat link otomatis: ${share_link}"
    fi
  else
    echo -e "${RED}[ERROR]${NC} Upload gagal, link tidak dibuat."
  fi
  pause
}

# (3) Download dengan wget + cookies
menu_wget_cookies() {
  header
  echo -e "${BOLD}(6) DOWNLOAD — WGET + COOKIES${NC}"
  echo ""
  read -r -p "File cookies [cookies.txt]: " cookies
  cookies="${cookies:-cookies.txt}"
  read -r -p "Referer [https://www.needrom.com]: " referer
  referer="${referer:-https://www.needrom.com}"
  read -r -p "Nama file output [namefil.ext]: " out_name
  out_name="${out_name:-namefil.ext}"
  read -r -p "Direct link: " dl_url

  if [[ -z "$dl_url" ]]; then
    echo -e "${RED}[ERROR]${NC} Direct link tidak boleh kosong."
    pause
    return
  fi
  if [[ ! -f "$cookies" ]]; then
    echo -e "${YELLOW}[WARN]${NC} File cookies '$cookies' tidak ditemukan. wget akan tetap mencoba mengunduh."
  fi

  echo ""
  echo -e "${GREEN}[RUN]${NC} wget --load-cookies=\"$cookies\" --referer=\"$referer\" -O \"$out_name\" \"$dl_url\""
  echo ""
  wget --load-cookies="$cookies" --referer="$referer" -O "$out_name" "$dl_url"
  pause
}

# (4) Download dengan aria2 (di VPS)
menu_aria2_direct() {
  header
  echo -e "${BOLD}(5) DOWNLOAD — ARIA2C DIRECT (16 Koneksi + Resume)${NC}"
  echo ""
  read -r -p "Direct link: " dl_url
  if [[ -z "$dl_url" ]]; then
    echo -e "${RED}[ERROR]${NC} Direct link tidak boleh kosong."
    pause
    return
  fi
  read -r -p "Nama output (kosongkan untuk otomatis): " out_name
  read -r -p "Max koneksi -x [16]: " x_conn
  x_conn="${x_conn:-16}"
  read -r -p "Split -s [16]: " s_split
  s_split="${s_split:-16}"
  read -r -p "Chunk -k [1M]: " k_chunk
  k_chunk="${k_chunk:-1M}"

  echo ""
  if [[ -n "$out_name" ]]; then
    echo -e "${GREEN}[RUN]${NC} aria2c -x $x_conn -s $s_split -k $k_chunk -c -o \"$out_name\" \"$dl_url\""
    echo ""
    aria2c -x "$x_conn" -s "$s_split" -k "$k_chunk" -c -o "$out_name" "$dl_url"
  else
    echo -e "${GREEN}[RUN]${NC} aria2c -x $x_conn -s $s_split -k $k_chunk -c \"$dl_url\""
    echo ""
    aria2c -x "$x_conn" -s "$s_split" -k "$k_chunk" -c "$dl_url"
  fi
  pause
}

# (5) Download Torrent dengan aria2
menu_aria2_torrent() {
  header
  echo -e "${BOLD}(7) DOWNLOAD — TORRENT (aria2c Magnet)${NC}"
  echo ""
  read -r -p "Magnet link: " magnet
  if [[ -z "$magnet" ]]; then
    echo -e "${RED}[ERROR]${NC} Magnet link tidak boleh kosong."
    pause
    return
  fi
  read -r -p "Gunakan daftar tracker bawaan? [Y/n]: " use_def
  use_def="${use_def:-Y}"
  local trackers="$DEFAULT_TRACKERS"
  if [[ "$use_def" =~ ^[Nn]$ ]]; then
    read -r -p "Masukkan tracker (pisahkan koma): " trackers
  fi

  echo ""
  echo -e "${GREEN}[RUN]${NC} Menjalankan aria2c torrent (tanpa seeding, IPv6 nonaktif)..."
  echo ""
  aria2c \
    --disable-ipv6=true \
    --seed-time=0 \
    --summary-interval=0 \
    --bt-max-peers=0 \
    --bt-request-peer-speed-limit=0 \
    --enable-dht=true \
    --bt-enable-lpd=true \
    --enable-peer-exchange=true \
    --bt-tracker="$trackers" \
    "$magnet"
  pause
}

# (6) Upload file ke tmpfiles.org
menu_tmpfiles_upload() {
  header
  echo -e "${BOLD}(9) UPLOAD — TMPFILES.ORG (+ Auto Direct URL /dl/)${NC}"
  echo ""
  local filename=""
  pick_file "Pilih file untuk di-upload" filename
  if [[ -z "$filename" ]] || [[ ! -f "$filename" ]]; then
    echo -e "${RED}[ERROR]${NC} File '${filename}' tidak ditemukan."
    pause
    return
  fi

  echo ""
  echo -e "${GREEN}[RUN]${NC} Mengunggah '${filename}' ke tmpfiles.org..."
  local resp
  resp="$(curl -sS -F "file=@${filename}" https://tmpfiles.org/api/v1/upload)"
  echo ""
  echo -e "${BLUE}Response API:${NC} $resp"

  if command -v python3 >/dev/null 2>&1; then
    python3 - "$resp" << 'PY'
import json, re, sys
raw = sys.argv[1]
try:
    data = json.loads(raw)
    url = data.get("data", {}).get("url", "")
    if url:
        dl = re.sub(r'^(https?://tmpfiles\.org/)(?!dl/)', r'\1dl/', url, flags=re.I)
        print("\n================================================================")
        print("URL Halaman     :", url)
        print("Direct Download :", dl)
        print("================================================================")
except Exception:
    pass
PY
  fi
  pause
}

# (7) Download via MediaFire (mediafire-dl)
menu_mediafire_dl() {
  header
  echo -e "${BOLD}(3) DOWNLOAD — MEDIAFIRE (mediafire-dl)${NC}"
  echo ""

  if ! command -v mediafire-dl >/dev/null 2>&1; then
    echo -e "${RED}[ERROR]${NC} mediafire-dl belum terinstal."
    echo "Install dulu dengan:"
    echo "  pip3 install git+https://github.com/Juvenal-Yescas/mediafire-dl"
    echo "  (tambahkan --break-system-packages pada Ubuntu 24.04+/Debian 12+)"
    pause
    return
  fi

  read -r -p "Paste link MediaFire (pisahkan spasi jika lebih dari 1): " raw_links
  if [[ -z "$raw_links" ]]; then
    echo -e "${RED}[ERROR]${NC} Link MediaFire tidak boleh kosong."
    pause
    return
  fi

  # Pecah menjadi array URL
  local -a urls=()
  read -r -a urls <<< "$raw_links"

  local out_name=""
  if [[ "${#urls[@]}" -eq 1 ]]; then
    read -r -p "Nama file output (kosongkan untuk otomatis): " out_name
  fi

  echo ""
  if [[ "${#urls[@]}" -eq 1 ]] && [[ -n "$out_name" ]] && command -v python3 >/dev/null 2>&1; then
    echo -e "${GREEN}[RUN]${NC} mediafire_dl.download("${urls[0]}", "$out_name")"
    echo ""
    python3 - "${urls[0]}" "$out_name" << 'PYEOF'
import sys, mediafire_dl
url, out = sys.argv[1], sys.argv[2]
mediafire_dl.download(url, out, quiet=False)
PYEOF
  else
    echo -e "${GREEN}[RUN]${NC} mediafire-dl ${urls[*]}"
    echo ""
    mediafire-dl "${urls[@]}"
  fi
  pause
}

# Helper auto-convert Google Drive share link ke https://drive.google.com/uc?id=<ID>
convert_gdrive_link() {
  local raw_url="$1"
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$raw_url" << 'PYEOF'
import re, sys

url = sys.argv[1].strip()
# Sudah format /uc?id=... atau hanya ID mentah
if re.match(r'^https?://drive\.google\.com/uc\?.*id=[^&]+', url, re.I):
    print(url)
    raise SystemExit(0)

# Perbaiki typo umum /uc/id?=ID -> /uc?id=ID
m_typo = re.search(r'drive\.google\.com/uc/id\?=([A-Za-z0-9_-]+)', url, re.I)
if m_typo:
    print(f"https://drive.google.com/uc?id={m_typo.group(1)}")
    raise SystemExit(0)

# Format /file/d/<ID>/view... atau /open?id=<ID>
m = re.search(r'drive\.google\.com/file/d/([A-Za-z0-9_-]+)', url, re.I)
if not m:
    m = re.search(r'[?&]id=([A-Za-z0-9_-]+)', url, re.I)

if m:
    print(f"https://drive.google.com/uc?id={m.group(1)}")
else:
    print(url)
PYEOF
  else
    echo "$raw_url"
  fi
}

# (8) Download via Google Drive (gdown + Auto-Convert)
menu_gdrive_dl() {
  header
  echo -e "${BOLD}(2) DOWNLOAD — GOOGLE DRIVE (gdown + Auto-Convert)${NC}"
  echo ""

  if ! command -v gdown >/dev/null 2>&1; then
    echo -e "${RED}[ERROR]${NC} gdown belum terinstal."
    echo "Install dulu dengan:"
    echo "  pip3 install gdown"
    echo "  (tambahkan --break-system-packages pada Ubuntu 24.04+/Debian 12+)"
    pause
    return
  fi

  read -r -p "Paste link Google Drive (file / folder / ID): " raw_url
  if [[ -z "$raw_url" ]]; then
    echo -e "${RED}[ERROR]${NC} Link Google Drive tidak boleh kosong."
    pause
    return
  fi

  # Jika link folder Google Drive, gunakan mode --folder
  if [[ "$raw_url" =~ drive\.google\.com/drive/folders/ ]]; then
    echo ""
    echo -e "${GREEN}[RUN]${NC} gdown --folder "$raw_url""
    echo ""
    gdown --folder "$raw_url"
    pause
    return
  fi

  local gd_url
  # Jika user hanya memasukkan FILE_ID mentah (tanpa http)
  if [[ ! "$raw_url" =~ ^https?:// ]] && [[ "$raw_url" =~ ^[A-Za-z0-9_-]{15,}$ ]]; then
    gd_url="https://drive.google.com/uc?id=${raw_url}"
  else
    gd_url="$(convert_gdrive_link "$raw_url")"
  fi

  echo ""
  if [[ "$gd_url" != "$raw_url" ]]; then
    echo -e "${GREEN}[CONVERTED]${NC} Link berhasil dikonversi:"
    echo -e "  ${CYAN}${gd_url}${NC}"
  else
    echo -e "${YELLOW}[INFO]${NC} Menggunakan URL:"
    echo -e "  ${CYAN}${gd_url}${NC}"
  fi

  echo ""
  echo "Pilih tindakan:"
  echo "  [1] Download dengan gdown (disarankan)"
  echo "  [2] Selesai (hanya convert link)"
  echo "  [0] Batal / Kembali"
  read -r -p "Pilihan Anda [1]: " sub
  sub="${sub:-1}"

  case "$sub" in
    1)
      read -r -p "Nama file output (kosongkan untuk otomatis): " out_name
      echo ""
      if [[ -n "$out_name" ]]; then
        echo -e "${GREEN}[RUN]${NC} gdown -O "$out_name" "$gd_url""
        echo ""
        gdown -O "$out_name" "$gd_url"
      else
        echo -e "${GREEN}[RUN]${NC} gdown "$gd_url""
        echo ""
        gdown "$gd_url"
      fi
      ;;
    2)
      echo -e "${GREEN}[OK]${NC} Silakan salin link direct di atas."
      ;;
    *)
      echo "Dibatalkan."
      ;;
  esac
  pause
}

# (9) Download via Mega.nz (mega-get / megadl)
menu_mega_dl() {
  header
  echo -e "${BOLD}(4) DOWNLOAD — MEGA.NZ (mega-get / megadl)${NC}"
  echo ""

  local tool=""
  if command -v mega-get >/dev/null 2>&1; then
    tool="mega-get"
  elif command -v megadl >/dev/null 2>&1; then
    tool="megadl"
  else
    echo -e "${RED}[ERROR]${NC} MEGAcmd (mega-get) maupun megatools (megadl) belum terinstal."
    echo "Install megatools cepat dengan:"
    echo "  sudo apt update && sudo apt install -y megatools"
    echo "Atau install MEGAcmd resmi (Ubuntu 24.04):"
    echo "  wget https://mega.nz/linux/repo/xUbuntu_24.04/amd64/megacmd-xUbuntu_24.04_amd64.deb && sudo apt install -y ./megacmd-xUbuntu_24.04_amd64.deb"
    pause
    return
  fi

  read -r -p "Paste link Mega.nz: " mega_url
  if [[ -z "$mega_url" ]]; then
    echo -e "${RED}[ERROR]${NC} Link Mega.nz tidak boleh kosong."
    pause
    return
  fi

  # Hilangkan kutip jika user mem-paste link ber-kutip
  mega_url="${mega_url%\'}"
  mega_url="${mega_url#\'}"
  mega_url="${mega_url%\"}"
  mega_url="${mega_url#\"}"

  echo ""
  echo -e "${GREEN}[RUN]${NC} Mengunduh menggunakan ${tool}..."
  echo ""
  if [[ "$tool" == "mega-get" ]]; then
    mega-get "$mega_url" .
  else
    megadl "$mega_url"
  fi
  pause
}

# (10) Cek status tools & remote rclone
menu_status() {
  header
  echo -e "${BOLD}(10) STATUS TOOLS & KONFIGURASI RCLONE${NC}"
  echo ""
  printf "%-18s : %s\n" "rclone"          "$(rclone version 2>/dev/null | head -n 1 || echo 'TIDAK DITEMUKAN')"
  printf "%-18s : %s\n" "aria2c"          "$(aria2c --version 2>/dev/null | head -n 1 || echo 'TIDAK DITEMUKAN')"
  printf "%-18s : %s\n" "wget"            "$(wget --version 2>/dev/null | head -n 1 || echo 'TIDAK DITEMUKAN')"
  printf "%-18s : %s\n" "curl"            "$(curl --version 2>/dev/null | head -n 1 || echo 'TIDAK DITEMUKAN')"
  printf "%-18s : %s\n" "gdown"           "$(command -v gdown || echo 'TIDAK DITEMUKAN')"
  printf "%-18s : %s\n" "mediafire-dl"    "$(command -v mediafire-dl || echo 'TIDAK DITEMUKAN')"
  printf "%-18s : %s\n" "telegram-upload" "$(command -v telegram-upload || echo 'TIDAK DITEMUKAN')"
  printf "%-18s : %s\n" "megadl"          "$(command -v megadl || echo 'TIDAK DITEMUKAN')"
  printf "%-18s : %s\n" "mega-get"        "$(command -v mega-get || echo 'TIDAK DITEMUKAN')"
  echo ""
  echo -e "${BLUE}Lokasi config rclone:${NC}"
  rclone config file || true
  echo ""
  echo -e "${BLUE}Daftar remote rclone:${NC}"
  rclone listremotes || true
  pause
}

# Main loop
while true; do
  header
  echo -e "  ${YELLOW}${BOLD}DOWNLOAD — CLOUD HOSTING${NC}"
  echo -e "   ${CYAN}[ 1]${NC} OneDrive         (Auto-Convert Share Link)"
  echo -e "   ${CYAN}[ 2]${NC} Google Drive     (gdown + Auto-Convert)"
  echo -e "   ${CYAN}[ 3]${NC} MediaFire        (mediafire-dl)"
  echo -e "   ${CYAN}[ 4]${NC} Mega.nz          (mega-get / megadl)"
  echo ""
  echo -e "  ${YELLOW}${BOLD}DOWNLOAD — DIRECT & TORRENT${NC}"
  echo -e "   ${CYAN}[ 5]${NC} aria2c Direct    (16 koneksi + resume)"
  echo -e "   ${CYAN}[ 6]${NC} wget + Cookies   (Referer & cookies.txt)"
  echo -e "   ${CYAN}[ 7]${NC} aria2c Torrent   (Magnet, tanpa seeding)"
  echo ""
  echo -e "  ${YELLOW}${BOLD}UPLOAD & SHARE${NC}"
  echo -e "   ${GREEN}[ 8]${NC} OneDrive rclone  (Multi-thread + Auto-Link)"
  echo -e "   ${GREEN}[ 9]${NC} tmpfiles.org     (API + Direct URL /dl/)"
  echo ""
  echo -e "  ${YELLOW}${BOLD}SISTEM${NC}"
  echo -e "   ${BLUE}[10]${NC} Cek Status Tools & Remote rclone"
  echo -e "   ${RED}[ 0]${NC} Keluar"
  echo -e "${CYAN}================================================================${NC}"
  read -r -p "Pilih menu [0-10]: " choice

  case "$choice" in
    1) menu_onedrive_direct ;;
    2) menu_gdrive_dl ;;
    3) menu_mediafire_dl ;;
    4) menu_mega_dl ;;
    5) menu_aria2_direct ;;
    6) menu_wget_cookies ;;
    7) menu_aria2_torrent ;;
    8) menu_rclone_upload ;;
    9) menu_tmpfiles_upload ;;
    10) menu_status ;;
    0) echo -e "${GREEN}Selesai. Sampai jumpa!${NC}"; exit 0 ;;
    *) echo -e "${RED}Pilihan tidak valid.${NC}"; sleep 1 ;;
  esac
done
