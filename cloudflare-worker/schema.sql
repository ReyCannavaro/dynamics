CREATE TABLE IF NOT EXISTS tracks (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  artist TEXT NOT NULL,
  album TEXT NOT NULL DEFAULT 'Unknown Album',
  duration_ms INTEGER NOT NULL DEFAULT 0,
  r2_key TEXT NOT NULL,
  cover_key TEXT,
  mime_type TEXT NOT NULL DEFAULT 'audio/mpeg',
  file_size INTEGER NOT NULL DEFAULT 0,
  lyrics TEXT,
  uploaded_by TEXT DEFAULT 'rey',
  created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_tracks_created_at ON tracks(created_at DESC);
