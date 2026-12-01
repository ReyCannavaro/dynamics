"""
Parallel, resumable batch-upload of a local music folder (MP3, FLAC, M4A, WAV, AAC, OGG)
into Dynamics Cloud (Cloudflare R2 + D1).

Usage:
  $env:DYNAMICS_UPLOAD_KEY = "dyn_..."
  python cloudflare-worker/upload_folder.py downloaded_music
"""

import base64
import concurrent.futures
import hashlib
import json
import mimetypes
import os
import sys
import threading
from pathlib import Path

import requests

API_BASE = os.environ.get(
    "DYNAMICS_API_URL", "https://dynamics-cloud-api.dynamics-rey.workers.dev"
).rstrip("/")
UPLOAD_KEY = os.environ.get("DYNAMICS_UPLOAD_KEY", "").strip()
SUPPORTED_EXTS = {".mp3", ".flac", ".m4a", ".wav", ".aac", ".ogg"}

_thread_local = threading.local()

try:
    from mutagen import File as MutagenFile
except ImportError:
    MutagenFile = None


def get_session() -> requests.Session:
    if not hasattr(_thread_local, "session"):
        _thread_local.session = requests.Session()
    return _thread_local.session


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


def fetch_existing_cloud_ids() -> set[str]:
    try:
        resp = requests.get(
            f"{API_BASE}/api/tracks",
            headers={"User-Agent": "Dynamics/1.0.0"},
            timeout=20,
        )
        if resp.status_code == 200:
            tracks = resp.json().get("tracks") or []
            return {t["id"] for t in tracks if t.get("id")}
    except Exception:
        pass
    return set()


def upload_file(path: Path, existing_ids: set[str]) -> tuple[bool, str]:
    title, artist, album, duration_ms, cover_bytes = extract_meta(path)
    track_id = hashlib.sha1(f"{artist.lower()}::{title.lower()}".encode("utf-8")).hexdigest()[:24]

    if track_id in existing_ids:
        return True, f"SKIP_EXISTS {artist} - {title}"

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

    session = get_session()
    data = path.read_bytes()
    resp = session.post(
        f"{API_BASE}/api/tracks",
        data=data,
        headers={
            "User-Agent": "Dynamics/1.0.0",
            "Content-Type": mime_type,
            "X-Dynamics-Key": UPLOAD_KEY,
            "X-Track-Meta": encoded_meta,
        },
        timeout=180,
    )
    if resp.status_code not in (200, 201):
        return False, f"ERR_AUDIO {path.name} ({resp.status_code}): {resp.text[:140]}"

    if cover_bytes:
        c_resp = session.put(
            f"{API_BASE}/api/tracks/{track_id}/cover",
            data=cover_bytes,
            headers={
                "User-Agent": "Dynamics/1.0.0",
                "Content-Type": "image/jpeg",
                "X-Dynamics-Key": UPLOAD_KEY,
            },
            timeout=60,
        )
        if c_resp.status_code != 200:
            return False, f"ERR_COVER {path.name} ({c_resp.status_code})"

    return True, f"OK {artist} - {title}"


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
    existing_ids = fetch_existing_cloud_ids()
    print(f"Found {len(files)} audio files. Already in Cloud D1: {len(existing_ids)}. Uploading to {API_BASE}...")

    ok_count = 0
    err_count = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        futures = {pool.submit(upload_file, p, existing_ids): p for p in files}
        for idx, fut in enumerate(concurrent.futures.as_completed(futures), start=1):
            p = futures[fut]
            try:
                ok, msg = fut.result()
            except Exception as exc:
                ok, msg = False, f"EXC {p.name}: {exc}"
            if ok:
                ok_count += 1
            else:
                err_count += 1
            if idx % 25 == 0 or not ok or idx == len(files):
                print(f"[{idx}/{len(files)}] ok={ok_count} err={err_count} | {msg}", flush=True)

    print(f"UPLOAD COMPLETE total={len(files)} ok={ok_count} err={err_count}")
    return 0 if err_count == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
