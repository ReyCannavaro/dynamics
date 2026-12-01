/**
 * Dynamics Cloud API — Cloudflare Worker backing R2 audio streaming + D1 track catalog.
 */

function applyCors(headers) {
  headers.set("access-control-allow-origin", "*");
  headers.set("access-control-allow-methods", "GET, HEAD, POST, PUT, DELETE, OPTIONS");
  headers.set("access-control-allow-headers", "Content-Type, Range, X-Dynamics-Key, X-Track-Meta");
  headers.set("access-control-expose-headers", "Content-Length, Content-Range, Accept-Ranges, ETag");
  return headers;
}

function jsonResponse(payload, status = 200) {
  const headers = applyCors(new Headers({ "content-type": "application/json; charset=utf-8" }));
  return new Response(JSON.stringify(payload), { status, headers });
}

function jsonError(message, status = 400) {
  return jsonResponse({ ok: false, error: message }, status);
}

async function verifyUploadKey(request, env) {
  const expected = env.UPLOAD_KEY;
  if (!expected) return false;
  const provided = request.headers.get("x-dynamics-key") || "";
  if (!provided) return false;

  const encoder = new TextEncoder();
  const [expectedHash, providedHash] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(expected)),
    crypto.subtle.digest("SHA-256", encoder.encode(provided)),
  ]);
  return crypto.subtle.timingSafeEqual(expectedHash, providedHash);
}

function guessMimeType(ext, fallback = "audio/mpeg") {
  switch ((ext || "").toLowerCase()) {
    case "mp3":
      return "audio/mpeg";
    case "flac":
      return "audio/flac";
    case "m4a":
    case "aac":
      return "audio/mp4";
    case "wav":
      return "audio/wav";
    case "ogg":
      return "audio/ogg";
    default:
      return fallback;
  }
}

function guessExtension(filename, mimeType) {
  const match = /\.([a-z0-9]+)$/i.exec(filename || "");
  if (match) return match[1].toLowerCase();
  if ((mimeType || "").includes("flac")) return "flac";
  if ((mimeType || "").includes("mp4") || (mimeType || "").includes("m4a")) return "m4a";
  if ((mimeType || "").includes("wav")) return "wav";
  if ((mimeType || "").includes("ogg")) return "ogg";
  return "mp3";
}

function formatTrackRow(row, origin) {
  return {
    id: row.id,
    title: row.title,
    artist: row.artist,
    album: row.album,
    durationMs: row.duration_ms,
    mimeType: row.mime_type,
    fileSize: row.file_size,
    lyrics: row.lyrics || null,
    uploadedBy: row.uploaded_by || "rey",
    createdAt: row.created_at,
    streamUrl: `${origin}/stream/${encodeURIComponent(row.id)}`,
    coverUrl: row.cover_key ? `${origin}/cover/${encodeURIComponent(row.id)}` : null,
  };
}

function extractLrclibText(record) {
  if (!record || typeof record !== "object") return null;
  const synced = typeof record.syncedLyrics === "string" ? record.syncedLyrics.trim() : "";
  if (synced) return synced;
  const plain = typeof record.plainLyrics === "string" ? record.plainLyrics.trim() : "";
  return plain || null;
}

async function fetchEdgeLrclibLyrics({ title, artist, album, durationSec }) {
  const headers = {
    "User-Agent": "Dynamics/1.0.2 (Cloudflare Worker Lyrics Proxy)",
    Accept: "application/json",
  };
  const cleanTitle = (title || "").replace(/\s*[\(\[][^)\]]*(official|lyric|audio|video|mv|hd|remaster|live|feat\.?|ft\.?)[^)\]]*[\)\]]/gi, "").trim();
  const primaryArtist = (artist || "").split(/,|&|\bfeat\.?\b|\bft\.?\b/i)[0].trim();

  const tryGet = async (paramsObj) => {
    const qs = new URLSearchParams();
    for (const [k, v] of Object.entries(paramsObj)) {
      if (v !== undefined && v !== null && String(v).trim() !== "") {
        qs.set(k, String(v).trim());
      }
    }
    try {
      const resp = await fetch(`https://lrclib.net/api/get?${qs.toString()}`, { headers });
      if (!resp.ok) return null;
      return extractLrclibText(await resp.json());
    } catch {
      return null;
    }
  };

  // 1. Exact /get
  let lyrics = await tryGet({
    track_name: title,
    artist_name: artist,
    album_name: album && album !== "Unknown Album" ? album : undefined,
    duration: durationSec > 0 ? durationSec : undefined,
  });
  if (lyrics) return lyrics;

  // 2. Relaxed /get without album/duration
  lyrics = await tryGet({
    track_name: cleanTitle || title,
    artist_name: primaryArtist || artist,
  });
  if (lyrics) return lyrics;

  // 3. Fallback /search
  for (const qs of [
    new URLSearchParams({ track_name: cleanTitle || title, ...(primaryArtist ? { artist_name: primaryArtist } : {}) }),
    new URLSearchParams({ q: [cleanTitle || title, primaryArtist].filter(Boolean).join(" ") }),
  ]) {
    try {
      const resp = await fetch(`https://lrclib.net/api/search?${qs.toString()}`, { headers });
      if (!resp.ok) continue;
      const list = await resp.json();
      if (!Array.isArray(list)) continue;
      const withSynced = list.find((item) => typeof item?.syncedLyrics === "string" && item.syncedLyrics.trim());
      if (withSynced) return withSynced.syncedLyrics.trim();
      const withPlain = list.find((item) => typeof item?.plainLyrics === "string" && item.plainLyrics.trim());
      if (withPlain) return withPlain.plainLyrics.trim();
    } catch {
      // continue to next query
    }
  }
  return null;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const { pathname } = url;

    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: applyCors(new Headers()) });
    }

    try {
      // Health check
      if (pathname === "/health" && request.method === "GET") {
        const countRow = await env.DB.prepare("SELECT COUNT(*) AS count FROM tracks").first();
        return jsonResponse({
          ok: true,
          service: "dynamics-cloud-api",
          trackCount: countRow?.count ?? 0,
        });
      }

      // List all cloud tracks
      if (pathname === "/api/tracks" && request.method === "GET") {
        const { results } = await env.DB.prepare(
          "SELECT id, title, artist, album, duration_ms, r2_key, cover_key, mime_type, file_size, lyrics, uploaded_by, created_at FROM tracks ORDER BY created_at DESC"
        ).all();

        const tracks = (results || []).map((row) => formatTrackRow(row, url.origin));
        console.log(JSON.stringify({ event: "list_tracks", count: tracks.length }));
        return jsonResponse({ ok: true, tracks });
      }

      // Fetch (and permanently cache in D1) synchronized lyrics via Cloudflare edge
      if (pathname === "/api/lyrics" && request.method === "GET") {
        const id = (url.searchParams.get("id") || "").trim();
        let title = (url.searchParams.get("title") || "").trim();
        let artist = (url.searchParams.get("artist") || "").trim();
        let album = (url.searchParams.get("album") || "").trim();
        let durationSec = Number(url.searchParams.get("durationSec") || 0) || 0;

        if (id) {
          const row = await env.DB.prepare(
            "SELECT title, artist, album, duration_ms, lyrics FROM tracks WHERE id = ?"
          )
            .bind(id)
            .first();
          if (row) {
            if (row.lyrics && String(row.lyrics).trim()) {
              return jsonResponse({ ok: true, cached: true, lyrics: String(row.lyrics).trim() });
            }
            if (!title) title = row.title || "";
            if (!artist) artist = row.artist || "";
            if (!album) album = row.album || "";
            if (!durationSec && row.duration_ms) durationSec = Math.round(row.duration_ms / 1000);
          }
        }

        if (!title) {
          return jsonError("Missing 'title' or known track 'id'", 400);
        }

        const lyrics = await fetchEdgeLrclibLyrics({ title, artist, album, durationSec });
        if (!lyrics) {
          return jsonResponse({ ok: false, lyrics: null }, 404);
        }

        if (id) {
          await env.DB.prepare("UPDATE tracks SET lyrics = ? WHERE id = ?")
            .bind(lyrics, id)
            .run();
        }
        return jsonResponse({ ok: true, cached: false, lyrics });
      }

      // Upload track (supports multipart/form-data OR raw streaming body with X-Track-Meta base64 JSON)
      if (pathname === "/api/tracks" && (request.method === "POST" || request.method === "PUT")) {
        const authorized = await verifyUploadKey(request, env);
        if (!authorized) {
          return jsonError("Unauthorized: invalid or missing X-Dynamics-Key", 401);
        }

        const contentType = request.headers.get("content-type") || "";
        const now = Date.now();
        let meta = {};
        let audioBody = null;
        let audioSize = 0;
        let mimeType = "audio/mpeg";
        let ext = "mp3";
        let coverBytes = null;
        let coverMime = "image/jpeg";

        if (contentType.includes("multipart/form-data")) {
          const form = await request.formData();
          const audioFile = form.get("audio");
          if (!audioFile || typeof audioFile === "string") {
            return jsonError("Missing 'audio' file field in formData", 400);
          }

          ext = guessExtension(audioFile.name, audioFile.type);
          mimeType = audioFile.type || guessMimeType(ext);
          audioSize = audioFile.size;
          audioBody = audioFile.stream();

          const coverFile = form.get("cover");
          if (coverFile && typeof coverFile !== "string" && coverFile.size > 0) {
            coverBytes = coverFile.stream();
            coverMime = coverFile.type || "image/jpeg";
          }

          meta = {
            id: String(form.get("id") || "").trim(),
            title: String(form.get("title") || audioFile.name || "Unknown Title").trim(),
            artist: String(form.get("artist") || "Unknown Artist").trim(),
            album: String(form.get("album") || "Unknown Album").trim(),
            durationMs: Number(form.get("durationMs") || 0) || 0,
            lyrics: form.get("lyrics") ? String(form.get("lyrics")) : null,
            uploadedBy: String(form.get("uploadedBy") || "rey").trim(),
          };
        } else {
          // Raw stream upload: metadata passed as base64-encoded JSON in X-Track-Meta header
          const rawMetaHeader = request.headers.get("x-track-meta");
          if (!rawMetaHeader || !request.body) {
            return jsonError("Expected multipart/form-data or X-Track-Meta header with binary body", 400);
          }
          const decodedJson = new TextDecoder().decode(
            Uint8Array.from(atob(rawMetaHeader), (c) => c.charCodeAt(0))
          );
          meta = JSON.parse(decodedJson);
          ext = guessExtension(meta.filename || "", contentType);
          mimeType = contentType || guessMimeType(ext);
          audioSize = Number(request.headers.get("content-length") || meta.fileSize || 0) || 0;
          audioBody = request.body;
        }

        const id = (meta.id && /^[a-zA-Z0-9_-]{3,80}$/.test(meta.id)) ? meta.id : crypto.randomUUID();
        const r2Key = `tracks/${id}.${ext}`;
        let coverKey = null;

        await env.MUSIC_BUCKET.put(r2Key, audioBody, {
          httpMetadata: { contentType: mimeType },
        });

        if (coverBytes) {
          coverKey = `covers/${id}.jpg`;
          await env.MUSIC_BUCKET.put(coverKey, coverBytes, {
            httpMetadata: { contentType: coverMime },
          });
        }

        await env.DB.prepare(
          `INSERT INTO tracks (id, title, artist, album, duration_ms, r2_key, cover_key, mime_type, file_size, lyrics, uploaded_by, created_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT(id) DO UPDATE SET
             title = excluded.title,
             artist = excluded.artist,
             album = excluded.album,
             duration_ms = excluded.duration_ms,
             r2_key = excluded.r2_key,
             cover_key = COALESCE(excluded.cover_key, tracks.cover_key),
             mime_type = excluded.mime_type,
             file_size = excluded.file_size,
             lyrics = COALESCE(excluded.lyrics, tracks.lyrics)`
        )
          .bind(
            id,
            meta.title || "Unknown Title",
            meta.artist || "Unknown Artist",
            meta.album || "Unknown Album",
            meta.durationMs || 0,
            r2Key,
            coverKey,
            mimeType,
            audioSize,
            meta.lyrics || null,
            meta.uploadedBy || "rey",
            now
          )
          .run();

        const inserted = await env.DB.prepare(
          "SELECT id, title, artist, album, duration_ms, r2_key, cover_key, mime_type, file_size, lyrics, uploaded_by, created_at FROM tracks WHERE id = ?"
        )
          .bind(id)
          .first();

        console.log(JSON.stringify({ event: "upload_track", id, title: meta.title, bytes: audioSize }));
        return jsonResponse({ ok: true, track: formatTrackRow(inserted, url.origin) }, 201);
      }

      // Attach/update cover image separately (useful after raw stream upload)
      if (pathname.startsWith("/api/tracks/") && pathname.endsWith("/cover") && request.method === "PUT") {
        const authorized = await verifyUploadKey(request, env);
        if (!authorized) return jsonError("Unauthorized", 401);
        const id = decodeURIComponent(pathname.slice("/api/tracks/".length, -"/cover".length));
        if (!request.body) return jsonError("Missing cover image body", 400);

        const coverKey = `covers/${id}.jpg`;
        await env.MUSIC_BUCKET.put(coverKey, request.body, {
          httpMetadata: { contentType: request.headers.get("content-type") || "image/jpeg" },
        });
        await env.DB.prepare("UPDATE tracks SET cover_key = ? WHERE id = ?").bind(coverKey, id).run();
        return jsonResponse({ ok: true, coverUrl: `${url.origin}/cover/${encodeURIComponent(id)}` });
      }

      // Delete track
      if (pathname.startsWith("/api/tracks/") && request.method === "DELETE") {
        const authorized = await verifyUploadKey(request, env);
        if (!authorized) return jsonError("Unauthorized", 401);
        const id = decodeURIComponent(pathname.slice("/api/tracks/".length));
        const row = await env.DB.prepare("SELECT r2_key, cover_key FROM tracks WHERE id = ?").bind(id).first();
        if (!row) return jsonError("Track not found", 404);

        await env.MUSIC_BUCKET.delete(row.r2_key);
        if (row.cover_key) await env.MUSIC_BUCKET.delete(row.cover_key);
        await env.DB.prepare("DELETE FROM tracks WHERE id = ?").bind(id).run();

        console.log(JSON.stringify({ event: "delete_track", id }));
        return jsonResponse({ ok: true, deletedId: id });
      }

      // Stream audio with HTTP Range support (206 Partial Content for instant seeking)
      if (pathname.startsWith("/stream/") && (request.method === "GET" || request.method === "HEAD")) {
        const id = decodeURIComponent(pathname.slice("/stream/".length));
        const row = await env.DB.prepare("SELECT r2_key, mime_type FROM tracks WHERE id = ?").bind(id).first();
        if (!row) return jsonError("Track not found", 404);

        if (request.method === "HEAD") {
          const headObj = await env.MUSIC_BUCKET.head(row.r2_key);
          if (!headObj) return jsonError("Media object missing", 404);
          const headers = applyCors(new Headers());
          headObj.writeHttpMetadata(headers);
          headers.set("content-type", headers.get("content-type") || row.mime_type || "audio/mpeg");
          headers.set("accept-ranges", "bytes");
          headers.set("content-length", String(headObj.size));
          headers.set("etag", headObj.httpEtag);
          return new Response(null, { status: 200, headers });
        }

        const rangeHeader = request.headers.get("range");
        const object = await env.MUSIC_BUCKET.get(
          row.r2_key,
          rangeHeader ? { range: request.headers } : undefined
        );
        if (!object) return jsonError("Media object missing", 404);

        const headers = applyCors(new Headers());
        object.writeHttpMetadata(headers);
        headers.set("content-type", headers.get("content-type") || row.mime_type || "audio/mpeg");
        headers.set("etag", object.httpEtag);
        headers.set("accept-ranges", "bytes");
        headers.set("cache-control", "public, max-age=31536000, immutable");

        if (rangeHeader && object.range) {
          const offset = object.range.offset ?? 0;
          const length = object.range.length ?? object.size - offset;
          const end = offset + length - 1;
          headers.set("content-range", `bytes ${offset}-${end}/${object.size}`);
          headers.set("content-length", String(length));
          return new Response(object.body, { status: 206, headers });
        }

        headers.set("content-length", String(object.size));
        return new Response(object.body, { status: 200, headers });
      }

      // Serve cover art from R2
      if (pathname.startsWith("/cover/") && request.method === "GET") {
        const id = decodeURIComponent(pathname.slice("/cover/".length));
        const row = await env.DB.prepare("SELECT cover_key FROM tracks WHERE id = ?").bind(id).first();
        if (!row || !row.cover_key) return jsonError("Cover not found", 404);

        const object = await env.MUSIC_BUCKET.get(row.cover_key);
        if (!object) return jsonError("Cover object missing", 404);

        const headers = applyCors(new Headers());
        object.writeHttpMetadata(headers);
        headers.set("etag", object.httpEtag);
        headers.set("cache-control", "public, max-age=604800");
        return new Response(object.body, { status: 200, headers });
      }

      return jsonError("Not Found", 404);
    } catch (err) {
      console.error(JSON.stringify({ event: "unhandled_error", path: pathname, error: String(err) }));
      return jsonError("Internal Server Error", 500);
    }
  },
};
