#!/usr/bin/env python3
"""
Dynamics Music Downloader & Metadata Embedder
=============================================
A CLI tool to download high-quality audio from YouTube and Spotify links,
convert to MP3 (320kbps), and embed full ID3 metadata (Title, Artist, Album, Cover Art)
optimized for Dynamics.

Supported URLs:
  - YouTube video: https://www.youtube.com/watch?v=... / https://youtu.be/...
  - Spotify track: https://open.spotify.com/track/...
  - Spotify album/playlist: https://open.spotify.com/album/... / https://open.spotify.com/playlist/...

Usage:
  Single song:
    python tools/dynamics_downloader.py --url "https://open.spotify.com/track/..."
    python tools/dynamics_downloader.py --url "https://youtu.be/..." --artist "Biru Baru" --title "Kalah Lagi"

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
import urllib.parse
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
    from mutagen.id3 import ID3, TIT2, TPE1, TALB, APIC, TYER
except ImportError:
    print("mutagen not found. Install it with: pip install mutagen")
    sys.exit(1)

try:
    from bs4 import BeautifulSoup
except ImportError:
    BeautifulSoup = None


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
    """Removes invalid filesystem characters and prevents hidden files (leading dots) on Android/Linux."""
    cleaned = re.sub(r'[\\/*?:"<>|]', '', name).strip()
    # Avoid creating hidden files on Android/Unix (e.g. '.Feast - Song.mp3')
    return cleaned.lstrip('.')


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


def resolve_spotify_track(url: str):
    """
    Scrapes official metadata from a Spotify track URL:
    Title, Artist, Album, Year, and Cover Art URL.
    """
    print(f"  🔍 Resolving Spotify metadata from: {url}")
    try:
        m_id = re.search(r'/track/([a-zA-Z0-9]+)', url)
        if not m_id:
            print("  ❌ Could not extract track ID from Spotify URL.")
            return None
        track_id = m_id.group(1)

        embed_url = f"https://open.spotify.com/embed/track/{track_id}"
        headers = {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        }
        req = urllib.request.Request(embed_url, headers=headers)
        with urllib.request.urlopen(req, timeout=10) as response:
            html = response.read().decode('utf-8')

        m_json = re.search(r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>', html)
        if not m_json:
            print("  ❌ Metadata not found in Spotify embed page.")
            return None

        data = json.loads(m_json.group(1))
        entity = data.get('props', {}).get('pageProps', {}).get('state', {}).get('data', {}).get('entity', {})

        title = entity.get('name') or entity.get('title')
        artists_list = [a.get('name') for a in entity.get('artists', []) if a.get('name')]
        artist = ", ".join(artists_list) if artists_list else "Unknown Artist"

        album = entity.get('subtitle') or f"{title} - Single"
        release_date = entity.get('releaseDate', {})
        year = str(release_date.get('year')) if isinstance(release_date, dict) and release_date.get('year') else None

        # Extract highest-res cover art from visualIdentity
        images = entity.get('visualIdentity', {}).get('image', [])
        cover_url = None
        if images:
            sorted_images = sorted(images, key=lambda img: img.get('maxWidth', 0), reverse=True)
            cover_url = sorted_images[0].get('url')

        if not title:
            print("  ⚠️ Could not parse track title from Spotify data.")
            return None

        # Clean search query so hyphens (e.g. "Lama-Lama") don't act as YouTube boolean NOT operator
        clean_search_title = re.sub(r'-(?=[a-zA-Z0-9])', ' ', title)
        clean_search_artist = re.sub(r'-(?=[a-zA-Z0-9])', ' ', artist)

        return {
            'title': title,
            'artist': artist,
            'album': album,
            'year': year,
            'cover_url': cover_url,
            'search_target': f"ytsearch1:{clean_search_artist} {clean_search_title} audio",
        }
    except Exception as e:
        print(f"  ❌ Error fetching Spotify track: {e}")
        return None


def resolve_spotify_container(url: str):
    """
    Extracts individual track URLs from a Spotify playlist or album URL.
    """
    print(f"  📂 Fetching tracks from Spotify playlist/album: {url}")
    try:
        clean_url = url.split('?')[0]
        # Convert to embed URL for fast JSON parsing
        if '/playlist/' in clean_url:
            p_id = re.search(r'/playlist/([a-zA-Z0-9]+)', clean_url).group(1)
            target = f"https://open.spotify.com/embed/playlist/{p_id}"
        elif '/album/' in clean_url:
            a_id = re.search(r'/album/([a-zA-Z0-9]+)', clean_url).group(1)
            target = f"https://open.spotify.com/embed/album/{a_id}"
        else:
            target = clean_url

        headers = {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
        }
        req = urllib.request.Request(target, headers=headers)
        with urllib.request.urlopen(req, timeout=10) as response:
            html = response.read().decode('utf-8')

        # Find all track URIs / IDs from NEXT_DATA or regex
        m_json = re.search(r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>', html)
        if m_json:
            data = json.loads(m_json.group(1))
            entity = data.get('props', {}).get('pageProps', {}).get('state', {}).get('data', {}).get('entity', {})
            track_list = entity.get('trackList', [])
            if track_list:
                track_urls = [f"https://open.spotify.com/track/{t['uri'].split(':')[-1]}" for t in track_list if 'uri' in t]
                print(f"  ✅ Found {len(track_urls)} tracks in playlist/album.")
                return track_urls

        # Fallback regex
        track_ids = list(dict.fromkeys(re.findall(r'/track/([a-zA-Z0-9]{22})', html)))
        track_urls = [f"https://open.spotify.com/track/{tid}" for tid in track_ids]
        print(f"  ✅ Found {len(track_urls)} tracks in playlist/album.")
        return track_urls
    except Exception as e:
        print(f"  ❌ Error fetching playlist/album: {e}")
        return []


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
        pass
    return None


def download_and_tag(
    url_or_query: str,
    output_dir: str = "downloaded_music",
    custom_title: str = None,
    custom_artist: str = None,
    custom_album: str = None,
    explicit_cover_url: str = None,
    year: str = None,
    ffmpeg_exe: str = None,
):
    out_path = Path(output_dir)
    out_path.mkdir(parents=True, exist_ok=True)

    if not ffmpeg_exe:
        ffmpeg_exe = get_ffmpeg_path()

    target_download_url = url_or_query
    cover_url_to_fetch = explicit_cover_url

    # Check if this is a Spotify track link
    if "open.spotify.com/track/" in url_or_query:
        sp_data = resolve_spotify_track(url_or_query)
        if sp_data:
            custom_title = custom_title or sp_data['title']
            custom_artist = custom_artist or sp_data['artist']
            custom_album = custom_album or sp_data['album']
            year = year or sp_data.get('year')
            cover_url_to_fetch = cover_url_to_fetch or sp_data.get('cover_url')
            target_download_url = sp_data['search_target']
        else:
            print("  ❌ Failed to extract Spotify track metadata.")
            return None

    # Check if this is a Spotify playlist or album link
    elif "open.spotify.com/album/" in url_or_query or "open.spotify.com/playlist/" in url_or_query:
        tracks = resolve_spotify_container(url_or_query)
        downloaded = []
        for idx, track_url in enumerate(tracks, 1):
            print(f"\n--- Track [{idx}/{len(tracks)}] ---")
            res = download_and_tag(track_url, output_dir=output_dir, ffmpeg_exe=ffmpeg_exe)
            if res:
                downloaded.append(res)
        return downloaded

    print(f"\n🎵 Downloading audio source: {target_download_url}")

    # Extract video info
    ydl_info_opts = {'quiet': True, 'no_warnings': True}
    with yt_dlp.YoutubeDL(ydl_info_opts) as ydl:
        try:
            info = ydl.extract_info(target_download_url, download=False)
            if 'entries' in info:
                if info['entries']:
                    info = info['entries'][0]
                else:
                    # Fallback query if zero entries returned (strip punctuation and "audio" keyword)
                    clean_kw = re.sub(r'[^a-zA-Z0-9\s]', ' ', target_download_url.replace('ytsearch1:', '')).strip()
                    clean_kw_no_audio = re.sub(r'\baudio\b', '', clean_kw, flags=re.IGNORECASE).strip()
                    fallback_query = f"ytsearch1:{clean_kw_no_audio}"
                    print(f"  🔄 Retrying search with sanitized query: {fallback_query}")
                    fallback_info = ydl.extract_info(fallback_query, download=False)
                    if 'entries' in fallback_info and fallback_info['entries']:
                        info = fallback_info['entries'][0]
                        target_download_url = fallback_query
                    else:
                        print("  ❌ No search results found on YouTube.")
                        return None
        except Exception as e:
            print(f"  ❌ Error fetching audio source: {e}")
            return None

    video_title = info.get('title', 'Unknown Track')
    yt_thumbnail_url = info.get('thumbnail')

    # Determine final metadata
    guessed_artist, guessed_title = parse_video_title(video_title)
    final_artist = (custom_artist.strip() if custom_artist else (info.get('artist') or guessed_artist))
    final_title = (custom_title.strip() if custom_title else guessed_title)
    final_album = (custom_album.strip() if custom_album else (info.get('album') or f"{final_title} - Single"))

    filename = clean_filename(f"{final_artist} - {final_title}")
    mp3_file_path = out_path / f"{filename}.mp3"

    print(f"  🏷️  Title  : {final_title}")
    print(f"  🎤 Artist : {final_artist}")
    print(f"  💿 Album  : {final_album}")
    print(f"  📁 Output : {mp3_file_path.name}")

    # Skip if file already exists with valid size (> 500 KB)
    if mp3_file_path.exists() and mp3_file_path.stat().st_size > 500 * 1024:
        print(f"  ⏩ Sudah pernah di-download, skipping: {mp3_file_path.name}")
        return str(mp3_file_path)

    # Configure yt-dlp download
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

    print("  ⬇️  Converting to 320kbps MP3 via FFmpeg...")
    with yt_dlp.YoutubeDL(ydl_opts) as ydl:
        try:
            ydl.download([target_download_url])
        except Exception as e:
            print(f"  ❌ Download failed: {e}")
            return None

    if not mp3_file_path.exists():
        candidates = list(out_path.glob(f"{filename}*.mp3"))
        if candidates:
            mp3_file_path = candidates[0]
        else:
            print("  ❌ MP3 file not found after conversion.")
            return None

    # Tagging with Mutagen
    print("  🖼️  Applying ID3 tags & Album Cover...")
    try:
        audio = MP3(str(mp3_file_path), ID3=ID3)
        try:
            audio.add_tags()
        except Exception:
            pass

        # Text metadata
        audio.tags.add(TIT2(encoding=3, text=final_title))
        audio.tags.add(TPE1(encoding=3, text=final_artist))
        audio.tags.add(TALB(encoding=3, text=final_album))
        if year:
            audio.tags.add(TYER(encoding=3, text=str(year)))

        # Cover Art resolution:
        # 1. Explicit Spotify cover art URL
        # 2. iTunes official high-res cover (1000x1000)
        # 3. YouTube thumbnail
        cover_bytes = None
        if cover_url_to_fetch:
            try:
                req_cover = urllib.request.Request(cover_url_to_fetch, headers={'User-Agent': 'Mozilla/5.0'})
                with urllib.request.urlopen(req_cover, timeout=5) as resp:
                    cover_bytes = resp.read()
            except Exception:
                pass

        if not cover_bytes:
            cover_bytes = fetch_itunes_cover(final_title, final_artist)

        if not cover_bytes and yt_thumbnail_url:
            try:
                req_thumb = urllib.request.Request(yt_thumbnail_url, headers={'User-Agent': 'Mozilla/5.0'})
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
        print(f"  ✅ Selesai! Tersimpan: {mp3_file_path.name}")
        return str(mp3_file_path)

    except Exception as e:
        print(f"  ⚠️ Error applying ID3 tags: {e}")
        return str(mp3_file_path)


def process_batch_file(filepath: str, output_dir: str):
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
            url_or_query=url,
            output_dir=output_dir,
            custom_title=title,
            custom_artist=artist,
            custom_album=album,
        )


def main():
    parser = argparse.ArgumentParser(description="Dynamics Music Downloader (YouTube & Spotify)")
    parser.add_argument("--url", help="YouTube or Spotify link")
    parser.add_argument("--title", help="Custom song title")
    parser.add_argument("--artist", help="Custom artist name")
    parser.add_argument("--album", help="Custom album name")
    parser.add_argument("--file", help="Batch links text file")
    parser.add_argument("--out-dir", default="downloaded_music", help="Destination folder (default: downloaded_music)")

    args = parser.parse_args()

    ffmpeg = get_ffmpeg_path()
    print(f"🔧 Using FFmpeg: {ffmpeg}")

    if args.file:
        process_batch_file(args.file, args.out_dir)
    elif args.url:
        download_and_tag(
            url_or_query=args.url,
            output_dir=args.out_dir,
            custom_title=args.title,
            custom_artist=args.artist,
            custom_album=args.album,
            ffmpeg_exe=ffmpeg,
        )
    else:
        print("\n=== Dynamics Downloader (Interactive Mode) ===")
        url = input("Masukkan link (YouTube atau Spotify): ").strip()
        if not url:
            print("Link tidak boleh kosong!")
            return
        artist = input("Nama Artis (kosongkan jika link Spotify atau auto-detect): ").strip() or None
        title = input("Judul Lagu (kosongkan jika link Spotify atau auto-detect): ").strip() or None
        album = input("Album (kosongkan untuk default): ").strip() or None

        download_and_tag(
            url_or_query=url,
            output_dir=args.out_dir,
            custom_title=title,
            custom_artist=artist,
            custom_album=album,
            ffmpeg_exe=ffmpeg,
        )


if __name__ == "__main__":
    main()
