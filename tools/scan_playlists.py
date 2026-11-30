import urllib.request, re, json, os
from dynamics_downloader import clean_filename

playlists = [
    'https://open.spotify.com/playlist/1shiMJhnluLn4TaLsOGGt4',
    'https://open.spotify.com/playlist/7fAXSDNTd0cLvX5bog8XfT',
    'https://open.spotify.com/playlist/3JIR6e58hAAb03hzI6jsJo',
    'https://open.spotify.com/playlist/04nzawgLr6vnl9bElLXPfA',
    'https://open.spotify.com/playlist/0OMUPcmeWEQT89mTFUzKrQ',
    'https://open.spotify.com/playlist/69ZITa7c5Y9hlWjYOOu33e'
]

# Get existing MP3 files (lowercased clean basenames for fuzzy matching)
existing_files = set(os.listdir('downloaded_music'))
existing_lower = {f.lower(): f for f in existing_files if f.endswith('.mp3')}

all_tracks = []
seen_ids = set()

headers = {'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/120.0.0.0 Safari/537.36'}

for p_url in playlists:
    p_id = re.search(r'/playlist/([a-zA-Z0-9]+)', p_url).group(1)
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
                        'playlist': p_name
                    })
    except Exception as e:
        print(f"Error fetching {p_url}: {e}")

print(f"\nTotal Unique Tracks across all 6 playlists: {len(all_tracks)}")

already_downloaded = []
to_download = []

for t in all_tracks:
    expected_name = clean_filename(f"{t['artist']} - {t['title']}").lower() + ".mp3"
    # Also check if title exists in any existing filename
    matched = False
    if expected_name in existing_lower:
        matched = True
    else:
        # Check partial match on clean title
        clean_t = re.sub(r'[^a-zA-Z0-9]', '', t['title'].lower())
        for ef_lower in existing_lower:
            if clean_t and clean_t in re.sub(r'[^a-zA-Z0-9]', '', ef_lower):
                matched = True
                break
    
    if matched:
        already_downloaded.append(t)
    else:
        to_download.append(t)

print(f"Already downloaded: {len(already_downloaded)}")
print(f"NEW tracks to download: {len(to_download)}")

with open('tools/missing_tracks_queue.txt', 'w', encoding='utf-8') as f:
    for t in to_download:
        f.write(f"{t['url']}\n")

print(f"Saved {len(to_download)} missing track URLs to tools/missing_tracks_queue.txt")
