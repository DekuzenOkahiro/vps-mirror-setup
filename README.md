<div align="center">

# ⚡ VPS Mirroring Auto-Setup

**Siapkan VPS Debian/Ubuntu untuk kebutuhan mirroring hanya dalam satu perintah.**

Unduh otomatis dari Google Drive, MediaFire, dan HTTP — lalu unggah ke Cloud atau Telegram tanpa setup manual berulang.

<br />

[[https://img.shields.io/badge/OS-Ubuntu%20%7C%20Debian-E95420?style=for-the-badge&logo=ubuntu&logoColor=white](https://img.shields.io/badge/OS-Ubuntu%20%7C%20Debian-E95420?style=for-the-badge&logo=ubuntu&logoColor=white)]
[[https://img.shields.io/badge/Script-Bash-121011?style=for-the-badge&logo=gnubash&logoColor=white](https://img.shields.io/badge/Script-Bash-121011?style=for-the-badge&logo=gnubash&logoColor=white)]
[[https://img.shields.io/badge/Rust-Stable-000000?style=for-the-badge&logo=rust&logoColor=white](https://img.shields.io/badge/Rust-Stable-000000?style=for-the-badge&logo=rust&logoColor=white)]
[https://img.shields.io/badge/Python-3.x%20%7C%20PEP%20668-3776AB?style=for-the-badge&logo=python&logoColor=white]
[https://img.shields.io/badge/Rclone-Ready-3F76BF?style=for-the-badge&logo=rclone&logoColor=white]

<br />

[**Mulai Cepat**](#-mulai-cepat) • [**Gambaran Besar**](#-gambaran-besar) • [**Paket & Tools**](#-paket--tools) • [**Keamanan**](#-catatan-keamanan)

</div>

---

## 🧭 Gambaran Besar

Satu script `idempotent` yang otomatis menyiapkan seluruh lingkungan mirroring dari VPS kosong hingga siap pakai:

```mermaid
flowchart LR
    A["VPS Baru<br/>(Ubuntu / Debian)"] --> B["1. Update &<br/>Paket Sistem"]
    B --> C["2. Rust Toolchain<br/>(rustup & cargo)"]
    C --> D["3. Tools Python<br/>(gdown, mediafire-dl,<br/>telegram-upload)"]
    D --> E["4. Konfigurasi<br/>rclone.conf (chmod 600)"]
    E --> F["Siap Mirroring!"]
```

---

## ✨ Keunggulan

- **Sekali jalan (*One-Liner*)** — tidak perlu mengetik perintah instalasi satu per satu.
- **Tahan banting (*Idempotent*)** — aman dijalankan ulang; otomatis mendeteksi apakah `rustup` sudah terpasang.
- **Kompatibel Ubuntu 24.04+ & Debian 12+** — otomatis menambahkan flag `--break-system-packages` saat terdeteksi lingkungan PEP 668 (`EXTERNALLY-MANAGED`).
- **Aman untuk kredensial** — tidak menghentikan script jika `rclone.conf` belum diunggah, dan otomatis mengunci permission ke `600`.
- **Verifikasi instan** — mencetak ringkasan versi seluruh tool begitu setup selesai.

---

## 📦 Paket & Tools

| Kategori | Paket / Tool | Fungsi Utama |
| :--- | :--- | :--- |
| **Sistem & Build** | `curl`, `git`, `ca-certificates`, `build-essential` | Dependensi unduh & kompilasi paket |
| **Cloud & Download** | `rclone`, `aria2` | Sinkronisasi multi-cloud & download manager cepat |
| **Runtime Python** | `python3`, `python3-pip`, `python3-venv` | Lingkungan & package manager Python |
| **Rust Toolchain** | `rustup`, `cargo`, `rustc` | Diinstal otomatis & diaktifkan pada channel `stable` |
| **Mirroring CLI** | `gdown`, `mediafire-dl`, `telegram-upload` | Unduh Google Drive / MediaFire & unggah ke Telegram |
| **Konfigurasi** | `rclone.conf` | Disalin otomatis ke `/root/.config/rclone/rclone.conf` (`600`) |

---

## 🚀 Mulai Cepat

### Prasyarat
- VPS berbasis **Ubuntu** (20.04 / 22.04 / 24.04) atau **Debian** (11 / 12)
- Akses `root` atau akun dengan `sudo`
- Koneksi internet aktif

### Opsi 1 — Instalasi Instan (One-Liner)

Ganti `<USERNAME>` dan `<REPO>` dengan username serta nama repositori GitHub Anda:

```bash
curl -fsSL https://raw.githubusercontent.com/<USERNAME>/<REPO>/main/setup_mirror_vps.sh | bash
```

### Opsi 2 — Clone & Tentukan Path `rclone.conf`

```bash
git clone https://github.com/<USERNAME>/<REPO>.git
cd <REPO>
chmod +x setup_mirror_vps.sh
./setup_mirror_vps.sh /home/dokahiro92/rclone.conf
```

Atau gunakan *environment variable*:

```bash
RCLONE_CONF_SRC=/path/ke/rclone.conf ./setup_mirror_vps.sh
```

> [!TIP]
> Jika path `rclone.conf` tidak diberikan, script akan mencarinya secara otomatis di urutan berikut:
> `/home/dokahiro92/rclone.conf` → `./rclone.conf` → `$HOME/rclone.conf` → `$HOME/.config/rclone/rclone.conf`.

---

## ✅ Verifikasi Setelah Instalasi

Jika perintah `cargo` atau `rustc` belum langsung dikenali di sesi terminal saat ini, muat ulang environment Rust terlebih dahulu:

```bash
source "$HOME/.cargo/env"
```

Pastikan remote `rclone` sudah terbaca dengan benar:

```bash
rclone config file
rclone listremotes
```

---

## 🔒 Catatan Keamanan

> [!CAUTION]
> **Jangan pernah meng-upload `rclone.conf`, file `.env`, atau session Telegram (`.session`) ke repositori GitHub publik.** File tersebut berisi token akses dan kredensial akun Anda. File `.gitignore` sudah disiapkan untuk membantu mencegah file sensitif ikut ter-commit.

---

<div align="center">

Dibuat untuk mempercepat setup VPS mirroring Anda.  
Jika bermanfaat, jangan lupa berikan ⭐ pada repositori ini!

</div>
