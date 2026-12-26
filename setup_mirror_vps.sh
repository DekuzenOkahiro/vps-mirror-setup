#!/usr/bin/env bash
# ==============================================================================
# Auto-Install Script: VPS Setup untuk Mirroring
# Menginstal: Rust (rustup/cargo), rclone, aria2, python3-pip, gdown,
#             mediafire-dl, telegram-upload, dan menyalin config rclone ke root.
# ==============================================================================

set -euo pipefail

# Warna output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info()  { echo -e "${BLUE}[INFO]${NC} $1"; }
log_ok()    { echo -e "${GREEN}[OK]${NC} $1"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Gunakan sudo jika tidak berjalan sebagai root
if [[ "${EUID}" -eq 0 ]]; then
  SUDO=""
else
  if command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
  else
    log_error "Script ini membutuhkan hak akses root atau paket 'sudo'."
    exit 1
  fi
fi

# Path sumber rclone.conf (bisa diubah via argumen ke-1 atau env RCLONE_CONF_SRC)
# Jika tidak diberikan, prioritas utama: ./rclone.conf -> /home/dekuzenokahiro92/rclone.conf
RCLONE_CONF_SRC="${1:-${RCLONE_CONF_SRC:-}}"

# ==============================================================================
# 1. Update sistem & install paket dasar
# ==============================================================================
log_info "Memperbarui daftar paket dan menginstal dependensi dasar..."
export DEBIAN_FRONTEND=noninteractive
${SUDO} apt-get update -y
${SUDO} apt-get install -y \
  curl \
  git \
  ca-certificates \
  build-essential \
  rclone \
  aria2 \
  megatools \
  python3 \
  python3-pip \
  python3-venv
log_ok "Paket dasar (rclone, aria2, megatools, python3-pip, git, curl, build-essential) terinstal."

# ==============================================================================
# 2. Install Rust (rustup & cargo) dan set default ke stable
# ==============================================================================
log_info "Memeriksa instalasi Rust (rustup & cargo)..."
if ! command -v rustup >/dev/null 2>&1; then
  log_info "rustup belum ditemukan, menginstal Rust secara otomatis..."
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
fi

# Muat environment Cargo ke sesi shell saat ini
if [[ -f "${HOME}/.cargo/env" ]]; then
  # shellcheck disable=SC1091
  source "${HOME}/.cargo/env"
fi

if command -v rustup >/dev/null 2>&1; then
  rustup default stable
  log_ok "Rust stable aktif: $(rustc --version 2>/dev/null || echo 'installed')"
else
  log_warn "rustup tidak ditemukan di PATH. Jalankan 'source \$HOME/.cargo/env' setelah instalasi selesai."
fi

# ==============================================================================
# 3. Install tools Python (gdown, mediafire-dl, telegram-upload)
# ==============================================================================
log_info "Menginstal tools Python (gdown, mediafire-dl, telegram-upload)..."

# Deteksi PEP 668 (Ubuntu 24.04+ / Debian 12+) agar pip3 tidak gagal
PIP_FLAGS=()
if python3 -c "import sysconfig, os; p = os.path.join(sysconfig.get_path('stdlib'), 'EXTERNALLY-MANAGED'); raise SystemExit(0 if os.path.exists(p) else 1)" 2>/dev/null; then
  log_warn "Terdeteksi environment Python EXTERNALLY-MANAGED (PEP 668), menambahkan --break-system-packages."
  PIP_FLAGS+=(--break-system-packages)
fi

pip3 install "${PIP_FLAGS[@]}" --upgrade gdown
pip3 install "${PIP_FLAGS[@]}" --upgrade "git+https://github.com/Juvenal-Yescas/mediafire-dl"
pip3 install "${PIP_FLAGS[@]}" --upgrade telegram-upload
log_ok "Tools Python berhasil diinstal."

# ==============================================================================
# 4. Cek lokasi & salin konfigurasi rclone ke /root/.config/rclone
# ==============================================================================
log_info "Memeriksa lokasi konfigurasi rclone..."
rclone config file || true

# Cari file rclone.conf: prioritaskan direktori saat ini, lalu /home/dokahiro92/rclone.conf
if [[ -z "${RCLONE_CONF_SRC}" ]] || [[ ! -f "${RCLONE_CONF_SRC}" ]]; then
  for candidate in "${PWD}/rclone.conf" "/home/dokahiro92/rclone.conf" "${HOME}/rclone.conf" "${HOME}/.config/rclone/rclone.conf"; do
    if [[ -f "${candidate}" ]]; then
      RCLONE_CONF_SRC="${candidate}"
      break
    fi
  done
fi

if [[ -f "${RCLONE_CONF_SRC}" ]]; then
  log_info "Menyalin ${RCLONE_CONF_SRC} ke /root/.config/rclone/rclone.conf..."
  ${SUDO} mkdir -p /root/.config/rclone
  ${SUDO} cp -f "${RCLONE_CONF_SRC}" /root/.config/rclone/rclone.conf
  ${SUDO} chmod 600 /root/.config/rclone/rclone.conf
  log_ok "Konfigurasi rclone berhasil disalin ke /root/.config/rclone/rclone.conf."
else
  log_warn "File rclone.conf tidak ditemukan di '${RCLONE_CONF_SRC}'."
  log_warn "Unggah rclone.conf Anda lalu salin manual dengan:"
  echo "  ${SUDO} mkdir -p /root/.config/rclone && ${SUDO} cp -f /path/ke/rclone.conf /root/.config/rclone/rclone.conf"
fi

# ==============================================================================
# 5. Ringkasan Verifikasi
# ==============================================================================
echo ""
echo "=================================================================="
log_ok "SETUP VPS MIRRORING SELESAI!"
echo "=================================================================="
printf "%-18s : %s\n" "rclone"          "$(rclone version 2>/dev/null | head -n 1 || echo 'tidak ditemukan')"
printf "%-18s : %s\n" "aria2c"          "$(aria2c --version 2>/dev/null | head -n 1 || echo 'tidak ditemukan')"
printf "%-18s : %s\n" "megadl"          "$(command -v megadl || echo 'tidak ditemukan')"
printf "%-18s : %s\n" "rustc"           "$(rustc --version 2>/dev/null || echo 'tidak ditemukan')"
printf "%-18s : %s\n" "cargo"           "$(cargo --version 2>/dev/null || echo 'tidak ditemukan')"
printf "%-18s : %s\n" "gdown"           "$(command -v gdown || echo 'tidak ditemukan')"
printf "%-18s : %s\n" "mediafire-dl"    "$(command -v mediafire-dl || echo 'tidak ditemukan')"
printf "%-18s : %s\n" "telegram-upload" "$(command -v telegram-upload || echo 'tidak ditemukan')"
echo "=================================================================="
log_info "Jika perintah 'cargo' atau 'rustc' belum dikenali, jalankan:"
echo "  source \"\$HOME/.cargo/env\""
