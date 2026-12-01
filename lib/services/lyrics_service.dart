import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../models/lyric_line.dart';
import '../models/song.dart';
import 'storage_service.dart';

/// Service responsible for fetching, parsing, and caching synchronized lyrics via LRCLIB
/// and optional sidecar `.lrc` files.
class LyricsService {
  static LyricsService? _instance;
  static LyricsService get instance {
    _instance ??= LyricsService._internal();
    return _instance!;
  }

  LyricsService._internal();

  final StorageService _storage = StorageService.instance;

  static const Map<String, String> _requestHeaders = {
    'User-Agent': 'Dynamics/1.0.0 (Offline Music Player)',
    'Accept': 'application/json',
  };
  static const Duration _requestTimeout = Duration(seconds: 8);

  /// Fetches synchronized lyrics for a [song].
  ///
  /// Resolution pipeline:
  /// 1. Local Hive cache (unless [forceRefresh] is true)
  /// 2. Adjacent `.lrc` sidecar file next to the audio file
  /// 3. LRCLIB `/api/get` exact query (track, artist, album, duration)
  /// 4. LRCLIB `/api/get` relaxed query without `album_name` (fixes Spotify vs LRCLIB album mismatches)
  /// 5. LRCLIB `/api/search` ranked fuzzy lookup (fixes ±duration offsets, featured tags, multi-artists)
  Future<String?> getLyrics(
    Song song, {
    int? fallbackDurationMs,
    http.Client? client,
    bool forceRefresh = false,
  }) async {
    // 1. Check local Hive cache
    if (!forceRefresh && _storage.isInitialized && _storage.hasLyrics(song.id)) {
      final cached = _storage.getCachedLyrics(song.id);
      if (cached != null && cached.isNotEmpty) {
        return cached;
      }
    }

    // 2. Check adjacent .lrc sidecar file on disk
    final sidecarLyrics = await _readSidecarLrc(song.filePath);
    if (sidecarLyrics != null && sidecarLyrics.isNotEmpty) {
      await _cacheLyrics(song.id, sidecarLyrics);
      return sidecarLyrics;
    }

    final effectiveDurationMs =
        song.durationMs > 0 ? song.durationMs : (fallbackDurationMs ?? 0);
    final durationSec = (effectiveDurationMs / 1000).round();

    final rawArtist = song.artist != 'Unknown Artist' ? song.artist.trim() : '';
    final rawAlbum =
        (song.album != 'Unknown Album' && song.album.isNotEmpty)
            ? song.album.trim()
            : null;
    final cleanTitle = cleanSearchTitle(song.title);
    final primaryArtist = extractPrimaryArtist(rawArtist);

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();

    try {
      // 3. For Cloud tracks (or when custom client isn't mocking direct LRCLIB), check
      // Cloudflare edge lyrics endpoint first: serves D1 cache or proxies LRCLIB reliably
      // across all Android versions and mobile ISPs.
      String? resultLyrics;
      if (song.isCloudTrack && client == null) {
        resultLyrics = await _queryWorkerLyrics(
          httpClient,
          song: song,
          durationSec: durationSec,
        );
      }

      // 4. Tier 1: Direct LRCLIB exact /api/get
      resultLyrics ??= await _queryLrclibGet(
        httpClient,
        trackName: song.title.trim(),
        artistName: rawArtist,
        albumName: rawAlbum,
        durationSec: durationSec,
      );

      // 5. Tier 2: Direct LRCLIB relaxed /api/get without album_name and normalized title/primary artist
      if (resultLyrics == null) {
        final hasAlternateParams = rawAlbum != null ||
            cleanTitle.toLowerCase() != song.title.trim().toLowerCase() ||
            primaryArtist.toLowerCase() != rawArtist.toLowerCase();

        if (hasAlternateParams) {
          resultLyrics = await _queryLrclibGet(
            httpClient,
            trackName: cleanTitle,
            artistName: primaryArtist,
            albumName: null,
            durationSec: durationSec,
          );
        }
      }

      // 6. Tier 3: Structured /api/search + general keyword fallback with ranked matching
      if (resultLyrics == null) {
        final searchCandidates = await _queryLrclibSearch(
          httpClient,
          cleanTitle: cleanTitle,
          primaryArtist: primaryArtist,
        );

        resultLyrics = selectBestSearchCandidate(
          searchCandidates,
          title: cleanTitle,
          artist: rawArtist,
          durationMs: effectiveDurationMs,
        );
      }

      // 7. Final fallback: Cloudflare Worker edge proxy even for non-cloud tracks
      // (rescues devices whose ISP or older Android CA store blocks lrclib.net directly)
      if (resultLyrics == null && client == null && !song.isCloudTrack) {
        resultLyrics = await _queryWorkerLyrics(
          httpClient,
          song: song,
          durationSec: durationSec,
        );
      }

      if (resultLyrics != null && resultLyrics.isNotEmpty) {
        await _cacheLyrics(song.id, resultLyrics);
        return resultLyrics;
      }
    } catch (e) {
      debugPrint('LRCLIB API request failed (device offline or track not found): $e');
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }

    return null;
  }

  Future<void> _cacheLyrics(String songId, String lyrics) async {
    if (_storage.isInitialized) {
      await _storage.saveLyrics(songId, lyrics);
    }
  }

  Future<String?> _readSidecarLrc(String audioFilePath) async {
    if (audioFilePath.trim().isEmpty) return null;
    try {
      final dotIndex = audioFilePath.lastIndexOf('.');
      final basePath =
          dotIndex > 0 ? audioFilePath.substring(0, dotIndex) : audioFilePath;
      final lrcFile = File('$basePath.lrc');
      if (await lrcFile.exists()) {
        final content = (await lrcFile.readAsString()).trim();
        if (content.isNotEmpty) return content;
      }
    } catch (e) {
      debugPrint('Could not read sidecar LRC for $audioFilePath: $e');
    }
    return null;
  }

  Future<String?> _queryWorkerLyrics(
    http.Client client, {
    required Song song,
    required int durationSec,
  }) async {
    try {
      final queryParams = <String, String>{
        if (song.cloudId != null && song.cloudId!.isNotEmpty) 'id': song.cloudId!,
        if (song.title.trim().isNotEmpty) 'title': song.title.trim(),
        if (song.artist.trim().isNotEmpty && song.artist != 'Unknown Artist')
          'artist': song.artist.trim(),
        if (song.album.trim().isNotEmpty && song.album != 'Unknown Album')
          'album': song.album.trim(),
        if (durationSec > 0) 'durationSec': durationSec.toString(),
      };
      if (queryParams.isEmpty) return null;

      final uri = Uri.parse('${DynamicsConstants.cloudApiBaseUrl}/api/lyrics')
          .replace(queryParameters: queryParams);
      final response =
          await client.get(uri, headers: _requestHeaders).timeout(_requestTimeout);
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) return null;
      final lyrics = (data['lyrics'] as String?)?.trim();
      return (lyrics != null && lyrics.isNotEmpty) ? lyrics : null;
    } catch (e) {
      debugPrint('Cloud worker lyrics fallback skipped: $e');
      return null;
    }
  }

  Future<String?> _queryLrclibGet(
    http.Client client, {
    required String trackName,
    required String artistName,
    String? albumName,
    required int durationSec,
  }) async {
    if (trackName.isEmpty) return null;

    final queryParams = <String, String>{
      'track_name': trackName,
      if (artistName.isNotEmpty) 'artist_name': artistName,
      if (albumName != null && albumName.isNotEmpty) 'album_name': albumName,
      if (durationSec > 0) 'duration': durationSec.toString(),
    };

    try {
      final uri = Uri.parse(DynamicsConstants.lrclibApiBase)
          .replace(queryParameters: queryParams);
      final response =
          await client.get(uri, headers: _requestHeaders).timeout(_requestTimeout);

      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) return null;
      return _extractLyricsFromRecord(data);
    } catch (e) {
      debugPrint('LRCLIB /api/get failed for $trackName: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> _queryLrclibSearch(
    http.Client client, {
    required String cleanTitle,
    required String primaryArtist,
  }) async {
    if (cleanTitle.isEmpty) return const [];

    // First try structured track_name + artist_name search
    final structuredParams = <String, String>{
      'track_name': cleanTitle,
      if (primaryArtist.isNotEmpty) 'artist_name': primaryArtist,
    };
    final structuredResults = await _fetchSearchList(client, structuredParams);
    if (structuredResults.isNotEmpty) {
      return structuredResults;
    }

    // Fallback to broad `q` search with title + artist (catches swapped or partial tags)
    final combinedQuery =
        primaryArtist.isNotEmpty ? '$cleanTitle $primaryArtist' : cleanTitle;
    final broadResults = await _fetchSearchList(client, {'q': combinedQuery});
    if (broadResults.isNotEmpty) {
      return broadResults;
    }

    // Final fallback: title-only search if artist tag was noisy (e.g. "Topic" / "Various Artists")
    if (primaryArtist.isNotEmpty && cleanTitle.length >= 3) {
      return _fetchSearchList(client, {'q': cleanTitle});
    }

    return const [];
  }

  Future<List<Map<String, dynamic>>> _fetchSearchList(
    http.Client client,
    Map<String, String> queryParams,
  ) async {
    try {
      final uri = Uri.parse(DynamicsConstants.lrclibSearchApiBase)
          .replace(queryParameters: queryParams);
      final response = await client
          .get(uri, headers: _requestHeaders)
          .timeout(_requestTimeout);

      if (response.statusCode != 200) return const [];
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const [];

      return decoded.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      debugPrint('LRCLIB search query failed for $queryParams: $e');
      return const [];
    }
  }

  static String? _extractLyricsFromRecord(Map<String, dynamic> record) {
    final syncedLyrics = (record['syncedLyrics'] as String?)?.trim();
    if (syncedLyrics != null && syncedLyrics.isNotEmpty) {
      return syncedLyrics;
    }
    final plainLyrics = (record['plainLyrics'] as String?)?.trim();
    if (plainLyrics != null && plainLyrics.isNotEmpty) {
      return plainLyrics;
    }
    return null;
  }

  /// Strips common downloader / streaming suffixes such as `(feat. ...)`,
  /// `[Official Audio]`, `- Remastered 2023`, `- Single Version` so search queries match cleanly.
  static String cleanSearchTitle(String rawTitle) {
    var clean = rawTitle.trim();
    if (clean.isEmpty) return '';

    // Remove bracketed/parenthesized annotations like (feat. X), [Official Video], (Lyrics), (Audio)
    clean = clean.replaceAll(
      RegExp(
        r'\s*[\(\[](?:(?:feat\.?|ft\.?|featuring)\b[^\)\]]*|official\s+[^\)\]]*|lyrics?|audio|music\s+video|mv|visualizer|live[^\)\]]*|remaster(?:ed)?[^\)\]]*|explicit|clean|radio\s+edit|single\s+version|acoustic[^\)\]]*|sped\s+up|slowed[^\)\]]*)[\)\]]',
        caseSensitive: false,
      ),
      '',
    );

    // Remove trailing hyphenated edition markers like " - Remastered 2023", " - Single", " - Live"
    clean = clean.replaceAll(
      RegExp(
        r'\s+-\s+(?:remaster(?:ed)?(?:\s+\d{4})?|single(?:\s+version)?|radio\s+edit|live(?:\s+.*)?|official\s+.*|explicit|clean)$',
        caseSensitive: false,
      ),
      '',
    );

    // Strip inline trailing "feat. ..." / "ft. ..."
    clean = clean.replaceAll(
      RegExp(r'\s+(?:feat\.?|ft\.?)\s+.*$', caseSensitive: false),
      '',
    );

    clean = clean.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean.isNotEmpty ? clean : rawTitle.trim();
  }

  /// Extracts primary artist from collaborative tag strings such as `"Biru Baru, Feby"`,
  /// `"Artist A; Artist B"`, or `"Artist feat. Guest"`.
  static String extractPrimaryArtist(String rawArtist) {
    var trimmed = rawArtist.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'unknown artist') {
      return '';
    }

    // Remove "- Topic" suffix common on YouTube Music auto-generated tags
    trimmed = trimmed.replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '');

    final splitParts = trimmed.split(
      RegExp(r'\s*(?:,|;|/|\s&\s|\s+feat\.?\s+|\s+ft\.?\s+|\s+featuring\s+|\s+x\s+)\s*',
          caseSensitive: false),
    );
    final primary = splitParts.firstWhere(
      (part) => part.trim().isNotEmpty,
      orElse: () => trimmed,
    );
    return primary.trim();
  }

  /// Normalizes strings for resilient matching across punctuation and casing differences.
  static String normalizeForMatch(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r"[^\w\s]"), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Picks the highest-scoring lyrics candidate from LRCLIB `/api/search` results.
  static String? selectBestSearchCandidate(
    List<Map<String, dynamic>> candidates, {
    required String title,
    required String artist,
    required int durationMs,
  }) {
    if (candidates.isEmpty) return null;

    final normTargetTitle = normalizeForMatch(cleanSearchTitle(title));
    final normTargetArtist = normalizeForMatch(artist);
    final normPrimaryArtist = normalizeForMatch(extractPrimaryArtist(artist));
    final targetDurationSec = durationMs > 0 ? (durationMs / 1000).round() : 0;

    Map<String, dynamic>? bestRecord;
    int bestScore = -1000;

    for (final candidate in candidates) {
      final lyrics = _extractLyricsFromRecord(candidate);
      if (lyrics == null || lyrics.isEmpty) continue;

      final candTrack =
          normalizeForMatch((candidate['trackName'] ?? candidate['name'] ?? '').toString());
      final candArtist =
          normalizeForMatch((candidate['artistName'] ?? '').toString());

      int score = 0;

      // Strongly prefer synced karaoke lyrics over plain text lyrics
      final synced = (candidate['syncedLyrics'] as String?)?.trim();
      if (synced != null && synced.isNotEmpty) {
        score += 50;
      } else {
        score += 15;
      }

      // Title match quality
      final titleExact = normTargetTitle.isNotEmpty && candTrack == normTargetTitle;
      final titlePartial = normTargetTitle.isNotEmpty &&
          (candTrack.contains(normTargetTitle) || normTargetTitle.contains(candTrack));
      if (titleExact) {
        score += 45;
      } else if (titlePartial) {
        score += 22;
      } else {
        score -= 20;
      }

      // Artist match quality
      if (normTargetArtist.isNotEmpty && normPrimaryArtist.isNotEmpty) {
        final artistExact =
            candArtist == normTargetArtist || candArtist == normPrimaryArtist;
        final artistPartial = candArtist.contains(normPrimaryArtist) ||
            normPrimaryArtist.contains(candArtist) ||
            normTargetArtist.contains(candArtist);
        if (artistExact) {
          score += 45;
        } else if (artistPartial) {
          score += 25;
        } else {
          score -= 35;
        }
      }

      // Duration proximity (tolerate slight YouTube/Spotify encoding offsets cleanly)
      final rawCandDur = candidate['duration'];
      final candDurationSec = rawCandDur is num ? rawCandDur.round() : 0;
      if (targetDurationSec > 0 && candDurationSec > 0) {
        final diff = (targetDurationSec - candDurationSec).abs();
        if (diff <= 3) {
          score += 30;
        } else if (diff <= 10) {
          score += 20;
        } else if (diff <= 25) {
          score += 8;
        } else if (diff > 60) {
          score -= 25;
        }
      }

      if (score > bestScore) {
        bestScore = score;
        bestRecord = candidate;
      }
    }

    if (bestRecord == null || bestScore < 45) {
      return null;
    }

    return _extractLyricsFromRecord(bestRecord);
  }

  /// Parses raw LRC string into a sorted list of timestamped [LyricLine]s.
  /// Handles timestamp formats like [mm:ss.xx], [mm:ss.xxx], [mm:ss].
  List<LyricLine> parseLrc(String rawLrc) {
    if (rawLrc.trim().isEmpty) return [];

    final lines = rawLrc.split('\n');
    final List<LyricLine> parsed = [];

    // Regex matching [mm:ss.xx] or [mm:ss.xxx] or [mm:ss]
    final regex = RegExp(r'\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\](.*)');

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      final match = regex.firstMatch(trimmed);
      if (match != null) {
        final minutes = int.parse(match.group(1)!);
        final seconds = int.parse(match.group(2)!);
        final fractionStr = match.group(3);

        int milliseconds = 0;
        if (fractionStr != null) {
          if (fractionStr.length == 1) {
            milliseconds = int.parse(fractionStr) * 100;
          } else if (fractionStr.length == 2) {
            milliseconds = int.parse(fractionStr) * 10;
          } else {
            milliseconds = int.parse(fractionStr.substring(0, 3));
          }
        }

        final duration = Duration(
          minutes: minutes,
          seconds: seconds,
          milliseconds: milliseconds,
        );

        final text = match.group(4)?.trim() ?? '';
        parsed.add(LyricLine(timestamp: duration, text: text));
      } else {
        // Plain lyric without timestamp fallback
        if (!trimmed.startsWith('[ti:') &&
            !trimmed.startsWith('[ar:') &&
            !trimmed.startsWith('[al:') &&
            !trimmed.startsWith('[by:')) {
          parsed.add(LyricLine(timestamp: Duration.zero, text: trimmed));
        }
      }
    }

    parsed.sort();
    return parsed;
  }

  /// Finds the active lyric line index for a given playback position.
  /// Returns -1 if no line has started yet or if lyrics have no timestamps (plain text).
  int getActiveLyricIndex(List<LyricLine> lyrics, Duration currentPosition) {
    if (lyrics.isEmpty) return -1;
    final hasSyncedTimestamps = lyrics.any((l) => l.timestamp > Duration.zero);
    if (!hasSyncedTimestamps) return -1;

    for (int i = lyrics.length - 1; i >= 0; i--) {
      if (currentPosition >= lyrics[i].timestamp) {
        return i;
      }
    }
    return 0;
  }
}
