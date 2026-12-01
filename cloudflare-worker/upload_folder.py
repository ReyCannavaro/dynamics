"""
Batch-upload a local music folder (MP3, FLAC, M4A, WAV, AAC, OGG) into Dynamics Cloud (Cloudflare R2 + D1).

Usage:
  $env:DYNAMICS_UPLOAD_KEY = "dyn_..."
  python cloudflare-worker/upload_folder.py downloaded_music
"""

import base64
import hashlib
import json
import mimetypes
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

API_BASE = os.environ.get("DYNAMICS_API_URL", "https://dynamics-cloud-api.dynamics-rey.workers.dev").rstrip("/")
UPLOAD_KEY = os.environ.get("DYNAMICS_UPLOAD_KEY", "").strip()
SUPPORTED_EXTS = {".mp3", ".flac", ".m4a", ".wav", ".aac", ".ogg"}

try:
    from mutagen import File as MutagenFile
except ImportError:
    MutagenFile = None


def extract_meta(path: Path) -> tuple[str, str, str, int, bytes | None]:
    title = path.stem
    artist = "Unknown Artist"
    album = "Unknown Album"
    duration_ms = 0
    cover_bytes = None

    if MutagenFile is not None:
        try:
            audio = MutagenFile(str(path), easy=True)
            if audio:
                if audio.tags:
                    title = str(audio.tags.get("title", [title])[0]).strip() or title
                    artist = str(audio.tags.get("artist", [artist])[0]).strip() or artist
                    album = str(audio.tags.get("album", [album])[0]).strip() or album
                if getattr(audio, "info", None) and getattr(audio.info, "length", None):
                    duration_ms = int(audio.info.length * 1000)

            raw_audio = MutagenFile(str(path))
            if raw_audio and getattr(raw_audio, "tags", None):
                for key, val in raw_audio.tags.items():
                    if str(key).startswith("APIC") and hasattr(val, "data"):
                        cover_bytes = bytes(val.data)
                        break
                if cover_bytes is None and getattr(raw_audio, "pictures", None):
                    pics = raw_audio.pictures
                    if pics:
                        cover_bytes = bytes(pics[0].data)
        except Exception as exc:
            print(f"  [warn] Tag read error on {path.name}: {exc}")

    if artist == "Unknown Artist" and " - " in title:
        parts = title.split(" - ", 1)
        artist = parts[0].strip() or artist
        title = parts[1].strip() or title

    return title, artist, album, duration_ms, cover_bytes


def upload_file(path: Path) -> None:
    title, artist, album, duration_ms, cover_bytes = extract_meta(path)
    track_id = hashlib.sha1(f"{artist.lower()}::{title.lower()}".encode("utf-8")).hexdigest()[:24]
    mime_type = mimetypes.guess_type(path.name)[0] or "audio/mpeg"

    meta = {
        "id": track_id,
        "title": title,
        "artist": artist,
        "album": album,
        "durationMs": duration_ms,
        "filename": path.name,
        "fileSize": path.stat().st_size,
        "uploadedBy": "rey",
    }
    encoded_meta = base64.b64encode(json.dumps(meta).encode("utf-8")).decode("ascii")

    data = path.read_bytes()
    req = urllib.request.Request(
        f"{API_BASE}/api/tracks",
        data=data,
        method="POST",
        headers={
            "User-Agent": "Dynamics/1.0.0",
            "Content-Type": mime_type,
            "X-Dynamics-Key": UPLOAD_KEY,
            "X-Track-Meta": encoded_meta,
        },
    )
    with urllib.request.urlopen(req, timeout=120) as resp:
        res = json.loads(resp.read().decode("utf-8"))
        print(f"  [ok] {artist} - {title} -> {res['track']['id']}")

    if cover_bytes:
        cover_req = urllib.request.Request(
            f"{API_BASE}/api/tracks/{track_id}/cover",
            data=cover_bytes,
            method="PUT",
            headers={
                "User-Agent": "Dynamics/1.0.0",
                "Content-Type": "image/jpeg",
                "X-Dynamics-Key": UPLOAD_KEY,
            },
        )
        with urllib.request.urlopen(cover_req, timeout=60):
            pass


def main() -> int:
    if not UPLOAD_KEY:
        print("Error: set DYNAMICS_UPLOAD_KEY environment variable first.", file=sys.stderr)
        return 1

    target_dir = Path(sys.argv[1] if len(sys.argv) > 1 else "downloaded_music")
    if not target_dir.exists():
        print(f"Error: folder '{target_dir}' does not exist.", file=sys.stderr)
        return 1

    files = sorted(
        p for p in target_dir.rglob("*") if p.is_file() and p.suffix.lower() in SUPPORTED_EXTS
    )
    print(f"Found {len(files)} audio files in {target_dir}. Uploading to {API_BASE}...")

    for idx, path in enumerate(files, start=1):
        print(f"[{idx}/{len(files)}] {path.name}")
        try:
            upload_file(path)
        except urllib.error.HTTPError as err:
            print(f"  [err] HTTP {err.code}: {err.read().decode('utf-8', errors='ignore')}")
        except Exception as exc:
            print(f"  [err] {exc}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
