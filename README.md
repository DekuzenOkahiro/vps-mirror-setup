# ⚡ VPS Mirroring Auto-Setup for DekuzenOkahiro

**One Command Auto Setup & Menu Interaktif Mirroring untuk VPS Debian/Ubuntu dan Google Cloud Shell**

Unduh otomatis dari OneDrive, Google Drive, MediaFire, Mega.nz, Torrent, dan HTTP — lalu unggah ke Cloud (`rclone`) atau `tmpfiles.org` langsung dari terminal tanpa setup manual berulang.

---

## 🧭 Apa ini?

Dua script ringan dan `idempotent` yang bekerja saling melengkapi:
1. **`setup_mirror_vps.sh`** — menyiapkan seluruh lingkungan mirroring dari VPS kosong hingga siap pakai.
2. **`mirror_menu.sh`** — menu interaktif terminal (GUI TUI) yang sudah dikelompokkan rapi untuk langsung mengeksekusi semua perintah mirroring tanpa menghafal sintaks.

```mermaid
flowchart LR
    A["VPS Baru /<br/>Cloud Shell"] --> B["setup_mirror_vps.sh<br/>(Paket, Rust, Python,<br/>megatools, rclone.conf)"]
    B --> C["mirror_menu.sh<br/>(Menu Terkelompok 1-10)"]
    C --> D["Download<br/>(OneDrive, GDrive, MediaFire,<br/>Mega.nz, aria2c, wget)"]
    C --> E["Upload<br/>(rclone + Auto-Link,<br/>tmpfiles.org + /dl/)"]
```

---

## ✨ Keunggulan

- **Sekali jalan (*One-Liner*)** — tidak perlu mengetik perintah instalasi satu per satu, termasuk opsi auto-hapus file installer setelah selesai.
- **Tahan banting (*Idempotent*)** — aman dijalankan ulang; otomatis mendeteksi apakah `rustup` sudah terpasang.
- **Kompatibel Ubuntu 24.04+ & Debian 12+** — otomatis menambahkan flag `--break-system-packages` saat terdeteksi lingkungan PEP 668 (`EXTERNALLY-MANAGED`).
- **Ramah Google Cloud Shell** — berjalan penuh di terminal tanpa butuh desktop/X11.
- **Aman untuk kredensial** — tidak menghentikan script jika `rclone.conf` belum diunggah, dan otomatis mengunci permission ke `600`.
- **Auto-Convert & Auto-Link bawaan** — otomatis mengonversi share link OneDrive/SharePoint, Google Drive, `tmpfiles.org`, serta menampilkan **Share Link** & **Direct Download** setelah upload `rclone`.

---

## 📦 Paket & Tools yang Diinstal

| Kategori | Paket / Tool | Fungsi Utama |
| :--- | :--- | :--- |
| **Sistem & Build** | `curl`, `git`, `ca-certificates`, `build-essential` | Dependensi unduh & kompilasi paket |
| **Cloud & Download** | `rclone`, `aria2`, `megatools` | Sinkronisasi multi-cloud, download manager cepat & Mega.nz (`megadl`) |
| **Runtime Python** | `python3`, `python3-pip`, `python3-venv` | Lingkungan & package manager Python |
| **Rust Toolchain** | `rustup`, `cargo`, `rustc` | Diinstal otomatis & diaktifkan pada channel `stable` |
| **Mirroring CLI** | `gdown`, `mediafire-dl`, `telegram-upload` | Unduh Google Drive / MediaFire & unggah ke Telegram |
| **Konfigurasi** | `rclone.conf` | Disalin otomatis ke `/root/.config/rclone/rclone.conf` (`600`) |

---

## 🚀 Mulai Cepat

### Prasyarat
- VPS berbasis **Ubuntu** (20.04 / 22.04 / 24.04), **Debian** (11 / 12), atau **Google Cloud Shell**
- Akses `root` atau akun dengan `sudo`
- Koneksi internet aktif

### 1. Jalankan Auto-Setup VPS (One-Liner + Auto-Hapus)

```bash
curl -fsSL https://raw.githubusercontent.com/DekuzenOkahiro/vps-mirror-setup/main/setup_mirror_vps.sh -o setup_mirror_vps.sh && bash setup_mirror_vps.sh && rm -f setup_mirror_vps.sh
```

#### Alternatif: Clone & Tentukan Path `rclone.conf`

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

## 🎛️ Menu Interaktif (`mirror_menu.sh`)

Setelah instalasi selesai, jalankan menu interaktif langsung di terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/DekuzenOkahiro/vps-mirror-setup/main/mirror_menu.sh -o mirror_menu.sh && bash mirror_menu.sh
```

> [!TIP]
> Jika Anda baru saja memperbarui `mirror_menu.sh` di GitHub dan ingin melewati cache CDN:
> ```bash
> rm -f mirror_menu.sh && curl -fsSL "https://raw.githubusercontent.com/DekuzenOkahiro/vps-mirror-setup/main/mirror_menu.sh?t=$(date +%s)" -o mirror_menu.sh && bash mirror_menu.sh
> ```

### Daftar Menu

| Kategori | Menu | Fitur | Keterangan |
| :--- | :---: | :--- | :--- |
| **Download — Cloud Hosting** | **`[ 1]`** | **OneDrive** | Auto-convert share link (`/:u:/g/personal/...` & `/sites/...`) ke `download.aspx?share=...`, unduh via `aria2c` / `wget`, atau hanya convert |
| | **`[ 2]`** | **Google Drive** | Menggunakan `gdown` (auto-convert `/file/d/.../view`, `/open?id=...`, ID mentah ke `/uc?id=...`, serta link folder `--folder`) |
| | **`[ 3]`** | **MediaFire** | Menggunakan `mediafire-dl` (mendukung multi-link sekaligus & nama file output kustom) |
| | **`[ 4]`** | **Mega.nz** | Otomatis menggunakan `mega-get` (`MEGAcmd`) jika terinstal, atau `megadl` (`megatools`) |
| **Download — Direct & Torrent** | **`[ 5]`** | **aria2c Direct** | Multi-koneksi `-x 16 -s 16 -k 1M` dengan resume otomatis (`-c`) |
| | **`[ 6]`** | **wget + Cookies** | Mendukung `cookies.txt` & custom header `referer` (mis. Needrom) |
| | **`[ 7]`** | **aria2c Torrent** | Magnet link tanpa seeding, IPv6 nonaktif, DHT/LPD/PEX aktif + tracker publik bawaan |
| **Upload & Share** | **`[ 8]`** | **OneDrive `rclone`** | Pemilih file bernomor otomatis, upload multi-thread (`120M` chunk, `8` stream), lalu otomatis tampilkan **Share Link** & **Direct Download** (`rclone link`) |
| | **`[ 9]`** | **tmpfiles.org** | Upload file via `curl` API & otomatis tampilkan URL halaman + link **Direct Download (`/dl/`)** |
| **Sistem** | **`[10]`** | **Cek Status & Remote `rclone`** | Menampilkan versi semua tool (termasuk `megadl`/`mega-get`), lokasi `rclone.conf`, dan daftar remote aktif |
| | **`[ 0]`** | **Keluar** | Menutup menu interaktif |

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
> **Jangan pernah meng-upload `rclone.conf`, file `.env`, atau session Telegram (`.session`) ke repositori GitHub publik** karena mengandung token akses dan kredensial akun Anda. Gunakan `.gitignore` untuk mencegah file sensitif ikut ter-commit.

---

Dibuat untuk mempercepat setup VPS mirroring, 26 Desember 2026.
