# ⚡ VPS Mirroring Auto-Setup for DekuzenOkahiro

**One Command Auto Setup Script VPS Debian/Ubuntu untuk kebutuhan mirroring**

Unduh otomatis dari Google Drive, MediaFire, dan HTTP — lalu unggah ke Cloud atau Telegram tanpa setup manual berulang.

---

## 🧭 Apa ini?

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

```bash
curl -fsSL https://raw.githubusercontent.com/DekuzenOkahiro/vps-mirror-setup/main/setup_mirror_vps.sh -o setup_mirror_vps.sh && bash setup_mirror_vps.sh && rm -f setup_mirror_vps.sh
```

### Opsi 2 — Clone & Tentukan Path `rclone.conf`

```bash
git clone https://github.com/DekuzenOkahiro/vps-mirror-setup.git
cd vps-mirror-setup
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

## 🎛️ Menu Interaktif (GUI Terminal)

Setelah instalasi selesai, jalankan menu interaktif untuk langsung melakukan download, upload, auto-convert link OneDrive, dan konversi URL `tmpfiles.org` tanpa menghafal perintah:

```bash
curl -fsSL https://raw.githubusercontent.com/DekuzenOkahiro/vps-mirror-setup/main/mirror_menu.sh -o mirror_menu.sh && bash mirror_menu.sh
```

Menu yang tersedia:
- **`[1]`** Download Direct OneDrive (*auto-convert share link* ke `download.aspx?share=...`)
- **`[2]`** Upload Direct OneDrive (`rclone` multi-thread)
- **`[3]`** Download dengan `wget` + Cookies
- **`[4]`** Download dengan `aria2c` (16 koneksi + resume)
- **`[5]`** Download Torrent dengan `aria2c` (Magnet)
- **`[6]`** Upload File ke `tmpfiles.org` (+ otomatis tampilkan direct URL `/dl/`)
- **`[7]`** Cek Status Tools & Remote `rclone`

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

Dibuat untuk mempercepat setup VPS mirroring, 26 Desember 2026.
