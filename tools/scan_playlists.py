import urllib.request, re, json, os, sys
from dynamics_downloader import clean_filename

DEFAULT_PLAYLISTS = [
    'https://open.spotify.com/playlist/1shiMJhnluLn4TaLsOGGt4',
    'https://open.spotify.com/playlist/7fAXSDNTd0cLvX5bog8XfT',
    'https://open.spotify.com/playlist/3JIR6e58hAAb03hzI6jsJo',
    'https://open.spotify.com/playlist/04nzawgLr6vnl9bElLXPfA',
    'https://open.spotify.com/playlist/0OMUPcmeWEQT89mTFUzKrQ',
    'https://open.spotify.com/playlist/69ZITa7c5Y9hlWjYOOu33e',
]


def norm_text(s: str) -> str:
    return re.sub(r'[^a-z0-9]', '', s.lower())


def scan_playlists(playlists, out_queue='tools/download_queue.txt'):
    os.makedirs('downloaded_music', exist_ok=True)
    existing_files = [f for f in os.listdir('downloaded_music') if f.endswith('.mp3')]
    existing_lower = {f.lower(): f for f in existing_files}
    existing_norm = {norm_text(f[:-4]) for f in existing_files}

    all_tracks = []
    seen_ids = set()
    headers = {'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/120.0.0.0 Safari/537.36'}

    for p_url in playlists:
        m_pid = re.search(r'/playlist/([a-zA-Z0-9]+)', p_url)
        if not m_pid:
            continue
        p_id = m_pid.group(1)
        target = f"https://open.spotify.com/embed/playlist/{p_id}"
        req = urllib.request.Request(target, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=10) as resp:
                html = resp.read().decode('utf-8')
            m = re.search(r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>', html)
            if m:
                data = json.loads(m.group(1))
                entity = data.get('props', {}).get('pageProps', {}).get('state', {}).get('data', {}).get('entity', {})
                p_name = entity.get('title') or entity.get('name') or p_id
                track_list = entity.get('trackList', [])
                print(f"Playlist: {p_name} ({len(track_list)} tracks)")
                for t in track_list:
                    uri = t.get('uri', '')
                    tid = uri.split(':')[-1]
                    if tid and tid not in seen_ids:
                        seen_ids.add(tid)
                        all_tracks.append({
                            'id': tid,
                            'url': f"https://open.spotify.com/track/{tid}",
                            'title': t.get('title', ''),
                            'artist': t.get('subtitle', ''),
                            'playlist': p_name,
                        })
        except Exception as e:
            print(f"Error fetching {p_url}: {e}")

    print(f"\nTotal Unique Tracks across playlists: {len(all_tracks)}")

    already_downloaded = []
    to_download = []
    for t in all_tracks:
        expected_name = clean_filename(f"{t['artist']} - {t['title']}").lower() + ".mp3"
        expected_norm = norm_text(f"{t['artist']} {t['title']}")
        if expected_name in existing_lower or expected_norm in existing_norm:
            already_downloaded.append(t)
        else:
            to_download.append(t)

    print(f"Already downloaded: {len(already_downloaded)}")
    print(f"NEW tracks to download: {len(to_download)}")

    with open(out_queue, 'w', encoding='utf-8') as f:
        for t in to_download:
            f.write(f"{t['url']}\n")

    print(f"Saved {len(to_download)} missing track URLs to {out_queue}")
    return to_download


if __name__ == '__main__':
    args = sys.argv[1:] if len(sys.argv) > 1 else DEFAULT_PLAYLISTS
    missing = scan_playlists(args)
    if missing:
        print("\nSample tracks to download:")
        for i, t in enumerate(missing[:15], 1):
            print(f"  {i}. {t['artist']} - {t['title']} ({t['playlist']})")
        if len(missing) > 15:
            print(f"  ... and {len(missing) - 15} more")
