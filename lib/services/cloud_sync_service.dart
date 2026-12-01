import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/constants.dart';
import '../models/song.dart';
import 'storage_service.dart';

/// Synchronizes Dynamics track catalog, streaming URLs, offline downloads, and
/// uploads with Cloudflare Worker (`dynamics-cloud-api`) backed by R2 + D1.
class CloudSyncService {
  static CloudSyncService? _instance;
  static CloudSyncService get instance {
    _instance ??= CloudSyncService._internal();
    return _instance!;
  }

  CloudSyncService._internal();

  final StorageService _storage = StorageService.instance;

  static const Map<String, String> _defaultHeaders = {
    'User-Agent': 'Dynamics/1.0.0 (Cloud Audio Player)',
    'Accept': 'application/json',
  };

  String get _resolvedBaseUrl {
    if (_storage.isInitialized) {
      return _storage.getCloudApiUrl();
    }
    return DynamicsConstants.cloudApiBaseUrl;
  }

  /// Fetches all tracks registered in Cloudflare D1 (`GET /api/tracks`).
  /// Also pre-caches any shared lyrics returned by D1 into local Hive storage.
  Future<List<Song>> fetchCloudTracks({
    String? baseUrlOverride,
    http.Client? client,
  }) async {
    final baseUrl = _normalizeBaseUrl(baseUrlOverride ?? _resolvedBaseUrl);
    final uri = Uri.parse('$baseUrl/api/tracks');

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();

    try {
      final response = await httpClient
          .get(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        throw HttpException(
          'Cloud catalog returned HTTP ${response.statusCode}',
          uri: uri,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return const [];

      final rawTracks = decoded['tracks'];
      if (rawTracks is! List) return const [];

      final songs = <Song>[];
      for (final item in rawTracks) {
        if (item is! Map<String, dynamic>) continue;
        final cloudId = (item['id'] as String?)?.trim() ?? '';
        final streamUrl = (item['streamUrl'] as String?)?.trim() ?? '';
        if (cloudId.isEmpty || streamUrl.isEmpty) continue;

        final songId = cloudId.startsWith('cloud_') ? cloudId : 'cloud_$cloudId';
        final song = Song(
          id: songId,
          cloudId: cloudId,
          title: (item['title'] as String?)?.trim().isNotEmpty == true
              ? (item['title'] as String).trim()
              : 'Unknown Title',
          artist: (item['artist'] as String?)?.trim().isNotEmpty == true
              ? (item['artist'] as String).trim()
              : 'Unknown Artist',
          album: (item['album'] as String?)?.trim().isNotEmpty == true
              ? (item['album'] as String).trim()
              : 'Unknown Album',
          durationMs: (item['durationMs'] as num?)?.toInt() ?? 0,
          filePath: '',
          remoteUrl: streamUrl,
          remoteCoverUrl: (item['coverUrl'] as String?)?.trim(),
        );
        songs.add(song);

        final lyrics = (item['lyrics'] as String?)?.trim();
        if (lyrics != null &&
            lyrics.isNotEmpty &&
            _storage.isInitialized &&
            !_storage.hasLyrics(songId)) {
          await _storage.saveLyrics(songId, lyrics);
        }
      }

      return songs;
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Downloads a cloud-only track (and optional cover art) to device storage for
  /// permanent offline playback, emitting progress fractions from `0.0` to `1.0`.
  Future<Song> downloadCloudTrack(
    Song song, {
    Directory? targetDirOverride,
    http.Client? client,
    void Function(double progress)? onProgress,
  }) async {
    final remoteUrl = song.remoteUrl;
    if (remoteUrl == null || remoteUrl.isEmpty) {
      throw StateError('Song "${song.title}" does not have a remoteUrl.');
    }

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();

    try {
      final targetDir = targetDirOverride ?? await _ensureDownloadsDirectory();
      final request = http.Request('GET', Uri.parse(remoteUrl));
      request.headers.addAll(_defaultHeaders);

      final streamedResponse =
          await httpClient.send(request).timeout(const Duration(seconds: 30));

      if (streamedResponse.statusCode != 200) {
        throw HttpException(
          'Download failed with HTTP ${streamedResponse.statusCode}',
          uri: Uri.parse(remoteUrl),
        );
      }

      final contentType = streamedResponse.headers['content-type'] ?? '';
      final ext = _inferAudioExtension(contentType, remoteUrl);
      final safeId = (song.cloudId ?? song.id).replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final outFile = File('${targetDir.path}${Platform.pathSeparator}$safeId.$ext');
      final sink = outFile.openWrite();

      final totalBytes = streamedResponse.contentLength ?? 0;
      var receivedBytes = 0;

      try {
        await for (final chunk in streamedResponse.stream) {
          sink.add(chunk);
          receivedBytes += chunk.length;
          if (onProgress != null && totalBytes > 0) {
            onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      // Download cover art too so offline mode displays album artwork cleanly
      Uint8List? coverBytes = song.coverArtBytes;
      if ((coverBytes == null || coverBytes.isEmpty) &&
          song.remoteCoverUrl != null &&
          song.remoteCoverUrl!.isNotEmpty) {
        try {
          final coverResp = await httpClient
              .get(Uri.parse(song.remoteCoverUrl!), headers: _defaultHeaders)
              .timeout(const Duration(seconds: 10));
          if (coverResp.statusCode == 200 && coverResp.bodyBytes.isNotEmpty) {
            coverBytes = coverResp.bodyBytes;
          }
        } catch (e) {
          debugPrint('Optional cover download skipped: $e');
        }
      }

      onProgress?.call(1.0);
      return song.copyWith(
        filePath: outFile.path,
        coverArtBytes: coverBytes,
      );
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Uploads a local audio track (plus embedded cover art & cached lyrics) to
  /// Cloudflare R2 + D1 so it becomes streamable across all devices.
  Future<Song> uploadLocalTrack(
    Song song, {
    required String uploadKey,
    String uploadedBy = 'rey',
    String? lyrics,
    String? baseUrlOverride,
    http.Client? client,
  }) async {
    if (!song.isDownloadedLocally || !File(song.filePath).existsSync()) {
      throw StateError('Local audio file does not exist for "${song.title}".');
    }
    if (uploadKey.trim().isEmpty) {
      throw StateError('Upload key is required to upload songs to Cloudflare R2.');
    }

    final baseUrl = _normalizeBaseUrl(baseUrlOverride ?? _resolvedBaseUrl);
    final uri = Uri.parse('$baseUrl/api/tracks');
    final ownsClient = client == null;
    final httpClient = client ?? http.Client();

    try {
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll({
        ..._defaultHeaders,
        'X-Dynamics-Key': uploadKey.trim(),
      });

      final cloudTrackId = song.cloudId ?? song.id;
      request.fields['id'] = cloudTrackId;
      request.fields['title'] = song.title;
      request.fields['artist'] = song.artist;
      request.fields['album'] = song.album;
      request.fields['durationMs'] = song.durationMs.toString();
      request.fields['uploadedBy'] = uploadedBy;

      final cachedLyrics = lyrics ??
          (_storage.isInitialized ? _storage.getCachedLyrics(song.id) : null);
      if (cachedLyrics != null && cachedLyrics.trim().isNotEmpty) {
        request.fields['lyrics'] = cachedLyrics.trim();
      }

      request.files.add(await http.MultipartFile.fromPath('audio', song.filePath));

      if (song.coverArtBytes != null && song.coverArtBytes!.isNotEmpty) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'cover',
            song.coverArtBytes!,
            filename: 'cover.jpg',
          ),
        );
      }

      final streamedResponse =
          await httpClient.send(request).timeout(const Duration(seconds: 120));
      final bodyText = await streamedResponse.stream.bytesToString();

      if (streamedResponse.statusCode != 200 && streamedResponse.statusCode != 201) {
        throw HttpException(
          'Upload failed (${streamedResponse.statusCode}): $bodyText',
          uri: uri,
        );
      }

      final decoded = jsonDecode(bodyText) as Map<String, dynamic>;
      final track = decoded['track'] as Map<String, dynamic>? ?? const {};
      final resolvedId = (track['id'] as String?) ?? cloudTrackId;
      final streamUrl = (track['streamUrl'] as String?) ??
          '$baseUrl/stream/${Uri.encodeComponent(resolvedId)}';
      final coverUrl = track['coverUrl'] as String?;

      return song.copyWith(
        cloudId: resolvedId,
        remoteUrl: streamUrl,
        remoteCoverUrl: coverUrl,
      );
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Deletes a track from Cloudflare R2 and D1.
  Future<void> deleteCloudTrack(
    String cloudId, {
    required String uploadKey,
    String? baseUrlOverride,
    http.Client? client,
  }) async {
    final baseUrl = _normalizeBaseUrl(baseUrlOverride ?? _resolvedBaseUrl);
    final uri = Uri.parse('$baseUrl/api/tracks/${Uri.encodeComponent(cloudId)}');
    final ownsClient = client == null;
    final httpClient = client ?? http.Client();

    try {
      final response = await httpClient
          .delete(
            uri,
            headers: {
              ..._defaultHeaders,
              'X-Dynamics-Key': uploadKey.trim(),
            },
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        throw HttpException(
          'Delete cloud track failed (${response.statusCode}): ${response.body}',
          uri: uri,
        );
      }
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  Future<Directory> _ensureDownloadsDirectory() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final downloadsDir =
        Directory('${docsDir.path}${Platform.pathSeparator}cloud_downloads');
    if (!downloadsDir.existsSync()) {
      await downloadsDir.create(recursive: true);
    }
    return downloadsDir;
  }

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  static String _inferAudioExtension(String contentType, String url) {
    final lowerType = contentType.toLowerCase();
    if (lowerType.contains('flac')) return 'flac';
    if (lowerType.contains('mp4') || lowerType.contains('m4a') || lowerType.contains('aac')) {
      return 'm4a';
    }
    if (lowerType.contains('wav')) return 'wav';
    if (lowerType.contains('ogg')) return 'ogg';
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    for (final ext in DynamicsConstants.supportedAudioExtensions) {
      if (path.endsWith('.$ext')) return ext;
    }
    return 'mp3';
  }
}
