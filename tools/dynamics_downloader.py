#!/usr/bin/env python3
"""
Dynamics Music Downloader & Metadata Embedder
=============================================
A CLI tool to download high-quality audio from YouTube videos, convert to MP3,
and embed full ID3 metadata (Title, Artist, Album, Cover Art) optimized for Dynamics.

Usage:
  Single song:
    python tools/dynamics_downloader.py --url "https://youtu.be/..." --title "Song Title" --artist "Artist Name"

  Batch from text file (links.txt):
    python tools/dynamics_downloader.py --file links.txt

  Interactive mode:
    python tools/dynamics_downloader.py
"""

import os
import sys
import re
import argparse
import urllib.request
import json
from pathlib import Path

try:
    import yt_dlp
except ImportError:
    print("yt-dlp not found. Install it with: pip install yt-dlp")
    sys.exit(1)

try:
    import mutagen
    from mutagen.mp3 import MP3
    from mutagen.id3 import ID3, TIT2, TPE1, TALB, APIC, ID3NoHeaderError
except ImportError:
    print("mutagen not found. Install it with: pip install mutagen")
    sys.exit(1)

# Find FFmpeg binary (built-in imageio_ffmpeg or system PATH)
def get_ffmpeg_path():
    try:
        import imageio_ffmpeg
        exe = imageio_ffmpeg.get_ffmpeg_exe()
        if os.path.exists(exe):
            return exe
    except Exception:
        pass
    return "ffmpeg"


def clean_filename(name: str) -> str:
    """Removes invalid filesystem characters."""
    return re.sub(r'[\\/*?:"<>|]', '', name).strip()


def parse_video_title(raw_title: str):
    """
    Attempts to guess Artist and Title from common YouTube formats:
    'Artist - Title [Official Video]', 'Artist - Title (Audio)', etc.
    """
    clean = re.sub(r'\[.*?\]|\(.*?\)|Official Video|Audio|Lyric Video|MV|HD|4K', '', raw_title, flags=re.IGNORECASE).strip()

    if ' - ' in clean:
        parts = clean.split(' - ', 1)
        artist = parts[0].strip()
        title = parts[1].strip()
        return artist, title

    return "Unknown Artist", clean if clean else raw_title


def fetch_itunes_cover(title: str, artist: str) -> bytes:
    """Queries iTunes Search API to fetch 1000x1000 official album cover art."""
    try:
        query = urllib.parse.quote(f"{artist} {title}".strip())
        url = f"https://itunes.apple.com/search?term={query}&entity=song&limit=1"
        req = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
        with urllib.request.urlopen(req, timeout=5) as response:
            data = json.loads(response.read().decode('utf-8'))
            if data.get('resultCount', 0) > 0:
                art_url = data['results'][0].get('artworkUrl100', '')
                if art_url:
                    high_res_url = art_url.replace('100x100bb', '1000x1000bb')
                    req_img = urllib.request.Request(high_res_url, headers={'User-Agent': 'Mozilla/5.0'})
                    with urllib.request.urlopen(req_img, timeout=5) as img_resp:
                        return img_resp.read()
    except Exception as e:
        print(f"  [i] iTunes cover search skipped: {e}")
    return None


def download_and_tag(
    url: str,
    output_dir: str = "downloaded_music",
    custom_title: str = None,
    custom_artist: str = None,
    custom_album: str = None,
    ffmpeg_exe: str = None,
):
    out_path = Path(output_dir)
    out_path.mkdir(parents=True, exist_ok=True)

    if not ffmpeg_exe:
        ffmpeg_exe = get_ffmpeg_path()

    print(f"\n🎵 Processing: {url}")

    # Extract video info first
    ydl_info_opts = {'quiet': True, 'no_warnings': True}
    with yt_dlp.YoutubeDL(ydl_info_opts) as ydl:
        try:
            info = ydl.extract_info(url, download=False)
        except Exception as e:
            print(f"  ❌ Error fetching video info: {e}")
            return None

    video_title = info.get('title', 'Unknown Track')
    thumbnail_url = info.get('thumbnail')

    # Determine metadata
    guessed_artist, guessed_title = parse_video_title(video_title)
    artist = custom_artist.strip() if custom_artist else (info.get('artist') or guessed_artist)
    title = custom_title.strip() if custom_title else guessed_title
    album = custom_album.strip() if custom_album else (info.get('album') or f"{title} - Single")

    filename = clean_filename(f"{artist} - {title}")
    mp3_file_path = out_path / f"{filename}.mp3"

    print(f"  🏷️  Title  : {title}")
    print(f"  🎤 Artist : {artist}")
    print(f"  💿 Album  : {album}")
    print(f"  📁 Output : {mp3_file_path.name}")

    # Download configuration
    temp_template = str(out_path / f"{filename}.%(ext)s")
    ydl_opts = {
        'format': 'bestaudio/best',
        'outtmpl': temp_template,
        'ffmpeg_location': ffmpeg_exe,
        'postprocessors': [{
            'key': 'FFmpegExtractAudio',
            'preferredcodec': 'mp3',
            'preferredquality': '320',
        }],
        'quiet': True,
        'no_warnings': True,
    }

    print("  ⬇️  Downloading and converting to 320kbps MP3...")
    with yt_dlp.YoutubeDL(ydl_opts) as ydl:
        try:
            ydl.download([url])
        except Exception as e:
            print(f"  ❌ Download failed: {e}")
            return None

    if not mp3_file_path.exists():
        # Look for possible file variations
        candidates = list(out_path.glob(f"{filename}*.mp3"))
        if candidates:
            mp3_file_path = candidates[0]
        else:
            print("  ❌ MP3 file not found after conversion.")
            return None

    # Tagging with Mutagen
    print("  🖼️  Applying ID3 tags and cover artwork...")
    try:
        audio = MP3(str(mp3_file_path), ID3=ID3)
        try:
            audio.add_tags()
        except Exception:
            pass

        # Text metadata
        audio.tags.add(TIT2(encoding=3, text=title))
        audio.tags.add(TPE1(encoding=3, text=artist))
        audio.tags.add(TALB(encoding=3, text=album))

        # Cover art: try iTunes first for crisp square cover art, fallback to YouTube thumbnail
        cover_bytes = fetch_itunes_cover(title, artist)
        if not cover_bytes and thumbnail_url:
            try:
                req_thumb = urllib.request.Request(thumbnail_url, headers={'User-Agent': 'Mozilla/5.0'})
                with urllib.request.urlopen(req_thumb, timeout=5) as resp:
                    cover_bytes = resp.read()
            except Exception:
                pass

        if cover_bytes:
            audio.tags.add(
                APIC(
                    encoding=3,
                    mime='image/jpeg',
                    type=3,  # Front cover
                    desc='Cover',
                    data=cover_bytes,
                )
            )

        audio.save()
        print(f"  ✅ Complete! Saved: {mp3_file_path}")
        return str(mp3_file_path)

    except Exception as e:
        print(f"  ⚠️ Error applying ID3 tags: {e}")
        return str(mp3_file_path)


def process_batch_file(filepath: str, output_dir: str):
    """
    Reads a links file where each line can be:
    URL
    or
    URL | Artist | Title | Album
    """
    path = Path(filepath)
    if not path.exists():
        print(f"❌ File not found: {filepath}")
        return

    with open(path, 'r', encoding='utf-8') as f:
        lines = [line.strip() for line in f if line.strip() and not line.startswith('#')]

    print(f"\n📂 Found {len(lines)} link(s) in {filepath}")
    for idx, line in enumerate(lines, 1):
        parts = [p.strip() for p in line.split('|')]
        url = parts[0]
        artist = parts[1] if len(parts) > 1 and parts[1] else None
        title = parts[2] if len(parts) > 2 and parts[2] else None
        album = parts[3] if len(parts) > 3 and parts[3] else None

        print(f"\n[{idx}/{len(lines)}]")
        download_and_tag(
            url=url,
            output_dir=output_dir,
            custom_title=title,
            custom_artist=artist,
            custom_album=album,
        )


def main():
    parser = argparse.ArgumentParser(description="Dynamics MP3 Downloader & Auto-Tagger")
    parser.add_argument("--url", help="YouTube video URL")
    parser.add_argument("--title", help="Custom song title")
    parser.add_argument("--artist", help="Custom artist name")
    parser.add_argument("--album", help="Custom album name")
    parser.add_argument("--file", help="Batch links text file (URL | Artist | Title)")
    parser.add_argument("--out-dir", default="downloaded_music", help="Destination folder (default: downloaded_music)")

    args = parser.parse_args()

    ffmpeg = get_ffmpeg_path()
    print(f"🔧 Using FFmpeg from: {ffmpeg}")

    if args.file:
        process_batch_file(args.file, args.out_dir)
    elif args.url:
        download_and_tag(
            url=args.url,
            output_dir=args.out_dir,
            custom_title=args.title,
            custom_artist=args.artist,
            custom_album=args.album,
            ffmpeg_exe=ffmpeg,
        )
    else:
        print("\n=== Dynamics Downloader (Interactive Mode) ===")
        url = input("Masukkan link YouTube: ").strip()
        if not url:
            print("Link tidak boleh kosong!")
            return
        artist = input("Nama Artis (kosongkan untuk deteksi otomatis): ").strip() or None
        title = input("Judul Lagu (kosongkan untuk deteksi otomatis): ").strip() or None
        album = input("Album (kosongkan untuk default): ").strip() or None

        download_and_tag(
            url=url,
            output_dir=args.out_dir,
            custom_title=title,
            custom_artist=artist,
            custom_album=album,
            ffmpeg_exe=ffmpeg,
        )


if __name__ == "__main__":
    main()
