#!/usr/bin/env python3
"""
Telegram Mirroring Bot untuk DekuzenOkahiro/vps-mirror-setup
Mendukung:
  - OneDrive / SharePoint (auto-convert share link -> download.aspx?share=...)
  - Google Drive (gdown, auto-convert -> /uc?id=..., folder support)
  - MediaFire (mediafire-dl)
  - Mega.nz (mega-get / megadl)
  - aria2c Direct (16 koneksi + resume) & Torrent Magnet (tanpa seeding)
  - Upload ke OneDrive via rclone (+ auto Share Link & Direct Link)
  - Upload ke tmpfiles.org (+ auto Direct Download /dl/)
  - Kelola file di VPS (list, upload, hapus) & cek status tools

Konfigurasi wajib (via Environment Variables):
  export BOT_TOKEN="123456:ABC-DEF..."
  export ALLOWED_USER_IDS="123456789"          # pisahkan koma jika lebih dari 1
Opsional:
  export RCLONE_REMOTE="OneDriveDedy:Mirror"
  export DOWNLOAD_DIR="./downloads"
"""

import asyncio
import json
import logging
import os
import re
import shutil
import time
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from telegram import InlineKeyboardButton, InlineKeyboardMarkup, Update
from telegram.ext import (
    Application,
    CallbackQueryHandler,
    CommandHandler,
    ContextTypes,
    MessageHandler,
    filters,
)

# ==============================================================================
# Konfigurasi & Logging
# ==============================================================================
logging.basicConfig(
    format="%(asctime)s | %(levelname)s | %(name)s | %(message)s",
    level=logging.INFO,
)
logger = logging.getLogger("mirror_bot")

BOT_TOKEN = os.environ.get("BOT_TOKEN", "").strip()
ALLOWED_USER_IDS = {
    int(uid.strip())
    for uid in os.environ.get("ALLOWED_USER_IDS", "").split(",")
    if uid.strip().isdigit()
}
RCLONE_REMOTE = os.environ.get("RCLONE_REMOTE", "OneDriveDedy:Mirror").strip()
DOWNLOAD_DIR = Path(os.environ.get("DOWNLOAD_DIR", "./downloads")).resolve()
DOWNLOAD_DIR.mkdir(parents=True, exist_ok=True)

DEFAULT_TRACKERS = (
    "udp://tracker.opentrackr.org:1337/announce,"
    "udp://tracker.torrent.eu.org:451/announce,"
    "udp://open.stealth.si:80/announce,"
    "http://opentrackr.org"
)

# Simpan proses aktif per chat agar bisa dibatalkan dengan /cancel
ACTIVE_PROCS: Dict[int, asyncio.subprocess.Process] = {}


# ==============================================================================
# Security & Helper
# ==============================================================================
def is_authorized(update: Update) -> bool:
    user = update.effective_user
    if not user:
        return False
    if not ALLOWED_USER_IDS:
        return False
    return user.id in ALLOWED_USER_IDS


async def reject_unauthorized(update: Update) -> None:
    msg = update.effective_message
    uid = update.effective_user.id if update.effective_user else "unknown"
    if msg:
        await msg.reply_text(
            f"Akses ditolak. User ID Anda (`{uid}`) belum terdaftar di `ALLOWED_USER_IDS`.",
            parse_mode="Markdown",
        )


def convert_onedrive_link(url: str) -> str:
    url = url.strip()
    if re.search(r"/_layouts/15/download\.aspx\?share=[^&]+", url, re.I):
        return url
    m = re.match(
        r"^(https?://[^/]+)/:[a-z]+:/[a-z]/((?:personal|sites)/[^/]+)/([^/?#]+)",
        url,
        re.I,
    )
    if m:
        host, scope, share_id = m.groups()
        return f"{host}/{scope}/_layouts/15/download.aspx?share={share_id}"
    return url


def convert_gdrive_link(url: str) -> Tuple[str, bool]:
    """Mengembalikan (url_terkonversi, is_folder)."""
    url = url.strip()
    if "drive.google.com/drive/folders/" in url:
        return url, True
    if re.match(r"^https?://drive\.google\.com/uc\?.*id=[^&]+", url, re.I):
        return url, False
    m_typo = re.search(r"drive\.google\.com/uc/id\?=([A-Za-z0-9_-]+)", url, re.I)
    if m_typo:
        return f"https://drive.google.com/uc?id={m_typo.group(1)}", False
    m = re.search(r"drive\.google\.com/file/d/([A-Za-z0-9_-]+)", url, re.I)
    if not m:
        m = re.search(r"[?&]id=([A-Za-z0-9_-]+)", url, re.I)
    if m:
        return f"https://drive.google.com/uc?id={m.group(1)}", False
    if not url.startswith(("http://", "https://")) and re.match(r"^[A-Za-z0-9_-]{15,}$", url):
        return f"https://drive.google.com/uc?id={url}", False
    return url, False


def detect_link_type(text: str) -> str:
    t = text.strip().lower()
    if t.startswith("magnet:?"):
        return "torrent"
    if "sharepoint.com" in t or "1drv.ms" in t:
        return "onedrive"
    if "drive.google.com" in t:
        return "gdrive"
    if "mediafire.com" in t:
        return "mediafire"
    if "mega.nz" in t:
        return "mega"
    if t.startswith(("http://", "https://")):
        return "direct"
    return "unknown"


def human_size(size_bytes: int) -> str:
    size = float(size_bytes)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if size < 1024:
            return f"{size:.1f} {unit}"
        size /= 1024
    return f"{size:.1f} PB"


def list_downloaded_files() -> List[Path]:
    return sorted(
        [p for p in DOWNLOAD_DIR.iterdir() if p.is_file() and not p.name.startswith(".")],
        key=lambda p: p.stat().st_mtime,
        reverse=True,
    )


def find_mega_tool() -> Optional[str]:
    if shutil.which("mega-get"):
        return "mega-get"
    if shutil.which("megadl"):
        return "megadl"
    return None


def main_menu_keyboard() -> InlineKeyboardMarkup:
    return InlineKeyboardMarkup(
        [
            [
                InlineKeyboardButton("📂 Daftar File", callback_data="menu:files"),
                InlineKeyboardButton("📊 Status Tools", callback_data="menu:status"),
            ],
            [
                InlineKeyboardButton("❓ Cara Pakai", callback_data="menu:help"),
            ],
        ]
    )


async def run_command(
    chat_id: int,
    status_msg,
    cmd: List[str],
    title: str,
    cwd: Optional[Path] = None,
) -> Tuple[int, str]:
    """Jalankan perintah subprocess tanpa shell=True dan update pesan status."""
    if chat_id in ACTIVE_PROCS:
        await status_msg.edit_text("Masih ada proses berjalan. Gunakan /cancel untuk membatalkan.")
        return -1, ""

    start = time.time()
    last_edit = 0.0
    lines: List[str] = []

    try:
        proc = await asyncio.create_subprocess_exec(
            *cmd,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.STDOUT,
            cwd=str(cwd or DOWNLOAD_DIR),
        )
        ACTIVE_PROCS[chat_id] = proc

        assert proc.stdout is not None
        while True:
            raw = await proc.stdout.readline()
            if not raw:
                break
            line = raw.decode("utf-8", errors="replace").strip()
            if not line:
                continue
            lines.append(line)
            if len(lines) > 25:
                lines = lines[-25:]

            now = time.time()
            if now - last_edit >= 3.0:
                last_edit = now
                tail = "\n".join(lines[-5:])[-800:]
                try:
                    await status_msg.edit_text(
                        f"⏳ *{title}*\n```\n{tail}\n```\nKirim /cancel untuk membatalkan.",
                        parse_mode="Markdown",
                    )
                except Exception:
                    pass

        rc = await proc.wait()
        elapsed = time.time() - start
        output = "\n".join(lines)
        if rc == 0:
            await status_msg.edit_text(
                f"✅ *{title}* selesai dalam `{elapsed:.1f}s`.",
                parse_mode="Markdown",
            )
        else:
            tail = output[-900:] if output else "(tidak ada output)"
            await status_msg.edit_text(
                f"❌ *{title}* gagal (exit `{rc}`):\n```\n{tail}\n```",
                parse_mode="Markdown",
            )
        return rc, output
    except FileNotFoundError:
        await status_msg.edit_text(f"❌ Tool `{cmd[0]}` belum terinstal di VPS.", parse_mode="Markdown")
        return -2, ""
    finally:
        ACTIVE_PROCS.pop(chat_id, None)


# ==============================================================================
# Core Actions
# ==============================================================================
async def do_download(update: Update, link_type: str, url: str) -> None:
    msg = update.effective_message
    chat_id = update.effective_chat.id

    if link_type == "onedrive":
        final_url = convert_onedrive_link(url)
        note = " (auto-convert)" if final_url != url else ""
        status = await msg.reply_text(f"⏳ Memulai download OneDrive{note}...")
        cmd = ["aria2c", "-x", "16", "-s", "16", "-k", "1M", "-c", final_url]
        title = "Download OneDrive (aria2c)"
    elif link_type == "gdrive":
        final_url, is_folder = convert_gdrive_link(url)
        status = await msg.reply_text("⏳ Memulai download Google Drive (gdown)...")
        if is_folder:
            cmd = ["gdown", "--folder", final_url]
        else:
            cmd = ["gdown", final_url]
        title = "Download Google Drive"
    elif link_type == "mediafire":
        status = await msg.reply_text("⏳ Memulai download MediaFire (mediafire-dl)...")
        cmd = ["mediafire-dl", url]
        title = "Download MediaFire"
    elif link_type == "mega":
        mega_tool = find_mega_tool()
        if not mega_tool:
            await msg.reply_text(
                "❌ `megatools` / `MEGAcmd` belum terinstal.\n"
                "Jalankan di VPS: `sudo apt install -y megatools`",
                parse_mode="Markdown",
            )
            return
        status = await msg.reply_text(f"⏳ Memulai download Mega.nz ({mega_tool})...")
        cmd = [mega_tool, url, "."] if mega_tool == "mega-get" else [mega_tool, url]
        title = f"Download Mega.nz ({mega_tool})"
    elif link_type == "torrent":
        status = await msg.reply_text("⏳ Memulai download Torrent (aria2c)...")
        cmd = [
            "aria2c",
            "--disable-ipv6=true",
            "--seed-time=0",
            "--summary-interval=0",
            "--bt-max-peers=0",
            "--bt-request-peer-speed-limit=0",
            "--enable-dht=true",
            "--bt-enable-lpd=true",
            "--enable-peer-exchange=true",
            f"--bt-tracker={DEFAULT_TRACKERS}",
            url,
        ]
        title = "Download Torrent (aria2c)"
    else:
        status = await msg.reply_text("⏳ Memulai download Direct (aria2c)...")
        cmd = ["aria2c", "-x", "16", "-s", "16", "-k", "1M", "-c", url]
        title = "Download Direct (aria2c)"

    rc, _ = await run_command(chat_id, status, cmd, title)
    if rc == 0:
        await send_files_view(msg, "📁 File siap dikelola (upload ke OneDrive / tmpfiles.org):")


async def do_rclone_upload(chat_id: int, target_msg, file_path: Path) -> None:
    status = await target_msg.reply_text(
        f"⏳ Mengunggah `{file_path.name}` ke `{RCLONE_REMOTE}`...",
        parse_mode="Markdown",
    )
    cmd = [
        "rclone",
        "copy",
        str(file_path),
        RCLONE_REMOTE,
        "--onedrive-chunk-size",
        "120M",
        "--multi-thread-streams",
        "8",
        "--multi-thread-cutoff",
        "50M",
    ]
    rc, _ = await run_command(chat_id, status, cmd, f"Upload rclone: {file_path.name}")
    if rc != 0:
        return

    remote_path = (
        f"{RCLONE_REMOTE}{file_path.name}"
        if RCLONE_REMOTE.endswith(":")
        else f"{RCLONE_REMOTE.rstrip('/')}/{file_path.name}"
    )
    proc = await asyncio.create_subprocess_exec(
        "rclone",
        "link",
        remote_path,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.STDOUT,
    )
    out, _ = await proc.communicate()
    link_text = out.decode("utf-8", errors="replace").strip()
    if proc.returncode == 0 and link_text.startswith("http"):
        direct = convert_onedrive_link(link_text)
        reply = f"🔗 *Share Link:*\n{link_text}"
        if direct != link_text:
            reply += f"\n\n⬇️ *Direct Download:*\n{direct}"
        await target_msg.reply_text(reply, parse_mode="Markdown")
    else:
        await target_msg.reply_text(
            f"⚠️ File berhasil di-upload ke `{remote_path}`, tetapi gagal membuat link otomatis:\n`{link_text}`",
            parse_mode="Markdown",
        )


async def do_tmpfiles_upload(chat_id: int, target_msg, file_path: Path) -> None:
    status = await target_msg.reply_text(
        f"⏳ Mengunggah `{file_path.name}` ke tmpfiles.org...",
        parse_mode="Markdown",
    )
    cmd = ["curl", "-sS", "-F", f"file=@{file_path}", "https://tmpfiles.org/api/v1/upload"]
    rc, out = await run_command(chat_id, status, cmd, f"Upload tmpfiles.org: {file_path.name}")
    if rc != 0:
        return
    try:
        data = json.loads(out)
        url = data.get("data", {}).get("url", "")
        if url:
            dl = re.sub(r"^(https?://tmpfiles\.org/)(?!dl/)", r"\1dl/", url, flags=re.I)
            await target_msg.reply_text(
                f"🔗 *URL Halaman:*\n{url}\n\n⬇️ *Direct Download:*\n{dl}",
                parse_mode="Markdown",
            )
            return
    except Exception:
        pass
    await target_msg.reply_text(f"Response API:\n`{out[:800]}`", parse_mode="Markdown")


async def send_files_view(target_msg, heading: str = "📂 *File di folder downloads:*") -> None:
    files = list_downloaded_files()
    if not files:
        await target_msg.reply_text(
            f"{heading}\n_(kosong — kirim link apa saja untuk mulai download)_",
            parse_mode="Markdown",
        )
        return

    lines = [heading]
    buttons = []
    for idx, f in enumerate(files[:10]):
        sz = human_size(f.stat().st_size)
        lines.append(f"`[{idx + 1}]` {f.name} ({sz})")
        buttons.append(
            [
                InlineKeyboardButton(f"☁️ #{idx + 1} OneDrive", callback_data=f"up_od:{idx}"),
                InlineKeyboardButton(f"⚡ #{idx + 1} tmpfiles", callback_data=f"up_tmp:{idx}"),
                InlineKeyboardButton(f"🗑 #{idx + 1}", callback_data=f"del:{idx}"),
            ]
        )

    await target_msg.reply_text(
        "\n".join(lines),
        parse_mode="Markdown",
        reply_markup=InlineKeyboardMarkup(buttons),
    )


async def send_status_view(target_msg) -> None:
    tools = [
        ("rclone", "rclone"),
        ("aria2c", "aria2c"),
        ("wget", "wget"),
        ("curl", "curl"),
        ("gdown", "gdown"),
        ("mediafire-dl", "mediafire-dl"),
        ("megadl", "megadl"),
        ("mega-get", "mega-get"),
        ("telegram-upload", "telegram-upload"),
    ]
    lines = ["📊 *Status Tools VPS:*"]
    for label, binary in tools:
        mark = "✅" if shutil.which(binary) else "❌"
        lines.append(f"{mark} `{label}`")

    if shutil.which("rclone"):
        proc = await asyncio.create_subprocess_exec(
            "rclone",
            "listremotes",
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.STDOUT,
        )
        out, _ = await proc.communicate()
        remotes = out.decode("utf-8", errors="replace").strip() or "(belum ada remote)"
        lines.append(f"\n*Remote rclone:*\n`{remotes}`")
    lines.append(f"\n*Remote upload aktif:* `{RCLONE_REMOTE}`")
    lines.append(f"*Folder download:* `{DOWNLOAD_DIR}`")

    await target_msg.reply_text("\n".join(lines), parse_mode="Markdown")


# ==============================================================================
# Handlers
# ==============================================================================
HELP_TEXT = (
    "⚡ *Mirroring Bot — vps-mirror-setup*\n\n"
    "Cukup **kirim link langsung** ke chat ini — bot otomatis mendeteksi sumbernya:\n"
    "• OneDrive / SharePoint (auto-convert `download.aspx?share=`)\n"
    "• Google Drive (auto-convert `/uc?id=` & folder)\n"
    "• MediaFire (`mediafire-dl`)\n"
    "• Mega.nz (`mega-get` / `megadl`)\n"
    "• Magnet Torrent & Direct HTTP/HTTPS (`aria2c`)\n\n"
    "*Perintah cepat:*\n"
    "`/menu` — Menu utama\n"
    "`/od <link>` — Download OneDrive\n"
    "`/gd <link>` — Download Google Drive\n"
    "`/mf <link>` — Download MediaFire\n"
    "`/mega <link>` — Download Mega.nz\n"
    "`/dl <link>` — Download Direct `aria2c`\n"
    "`/torrent <magnet>` — Download Torrent\n"
    "`/files` — Kelola file (upload OneDrive / tmpfiles / hapus)\n"
    "`/status` — Cek tools & remote `rclone`\n"
    "`/cancel` — Batalkan proses yang sedang berjalan"
)


async def cmd_start(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    if not is_authorized(update):
        await reject_unauthorized(update)
        return
    await update.effective_message.reply_text(
        HELP_TEXT, parse_mode="Markdown", reply_markup=main_menu_keyboard()
    )


async def cmd_files(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    if not is_authorized(update):
        await reject_unauthorized(update)
        return
    await send_files_view(update.effective_message)


async def cmd_status(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    if not is_authorized(update):
        await reject_unauthorized(update)
        return
    await send_status_view(update.effective_message)


async def cmd_cancel(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    if not is_authorized(update):
        await reject_unauthorized(update)
        return
    chat_id = update.effective_chat.id
    proc = ACTIVE_PROCS.get(chat_id)
    if proc and proc.returncode is None:
        proc.terminate()
        await update.effective_message.reply_text("🛑 Proses dibatalkan.")
    else:
        await update.effective_message.reply_text("Tidak ada proses yang sedang berjalan.")


def make_download_handler(forced_type: str):
    async def handler(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
        if not is_authorized(update):
            await reject_unauthorized(update)
            return
        if not context.args:
            await update.effective_message.reply_text(
                f"Format: `/{update.effective_message.text.split()[0].lstrip('/')} <link>`",
                parse_mode="Markdown",
            )
            return
        url = " ".join(context.args).strip()
        await do_download(update, forced_type, url)

    return handler


async def on_text(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    if not is_authorized(update):
        await reject_unauthorized(update)
        return
    text = (update.effective_message.text or "").strip()
    ltype = detect_link_type(text)
    if ltype == "unknown":
        await update.effective_message.reply_text(
            "Kirim link OneDrive, Google Drive, MediaFire, Mega.nz, Magnet, atau HTTP(S) untuk mulai download.\n"
            "Gunakan /menu untuk daftar perintah.",
        )
        return
    await do_download(update, ltype, text)


async def on_callback(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    query = update.callback_query
    await query.answer()
    if not is_authorized(update):
        await reject_unauthorized(update)
        return

    data = query.data or ""
    chat_id = update.effective_chat.id
    msg = query.message

    if data == "menu:files":
        await send_files_view(msg)
    elif data == "menu:status":
        await send_status_view(msg)
    elif data == "menu:help":
        await msg.reply_text(HELP_TEXT, parse_mode="Markdown")
    elif data.startswith(("up_od:", "up_tmp:", "del:")):
        action, idx_str = data.split(":", 1)
        files = list_downloaded_files()
        idx = int(idx_str)
        if idx < 0 or idx >= len(files):
            await msg.reply_text("File sudah tidak tersedia. Jalankan /files untuk refresh.")
            return
        target = files[idx]
        if action == "up_od":
            await do_rclone_upload(chat_id, msg, target)
        elif action == "up_tmp":
            await do_tmpfiles_upload(chat_id, msg, target)
        elif action == "del":
            target.unlink(missing_ok=True)
            await msg.reply_text(f"🗑 File `{target.name}` dihapus.", parse_mode="Markdown")


def main() -> None:
    if not BOT_TOKEN:
        raise SystemExit("ERROR: Environment variable BOT_TOKEN belum diisi.")
    if not ALLOWED_USER_IDS:
        raise SystemExit("ERROR: Environment variable ALLOWED_USER_IDS belum diisi (wajib demi keamanan).")

    app = Application.builder().token(BOT_TOKEN).build()
    app.add_handler(CommandHandler(["start", "menu", "help"], cmd_start))
    app.add_handler(CommandHandler("files", cmd_files))
    app.add_handler(CommandHandler("status", cmd_status))
    app.add_handler(CommandHandler("cancel", cmd_cancel))
    app.add_handler(CommandHandler("od", make_download_handler("onedrive")))
    app.add_handler(CommandHandler("gd", make_download_handler("gdrive")))
    app.add_handler(CommandHandler("mf", make_download_handler("mediafire")))
    app.add_handler(CommandHandler("mega", make_download_handler("mega")))
    app.add_handler(CommandHandler("dl", make_download_handler("direct")))
    app.add_handler(CommandHandler("torrent", make_download_handler("torrent")))
    app.add_handler(CallbackQueryHandler(on_callback))
    app.add_handler(MessageHandler(filters.TEXT & ~filters.COMMAND, on_text))

    logger.info("Mirroring Bot berjalan! Allowed users: %s | Remote: %s", ALLOWED_USER_IDS, RCLONE_REMOTE)
    app.run_polling(drop_pending_updates=True)


if __name__ == "__main__":
    main()
