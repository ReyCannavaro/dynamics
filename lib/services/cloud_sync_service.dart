import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/constants.dart';
import '../models/song.dart';
import 'storage_service.dart';

/// Synchronizes Dynamics global track catalog, streaming URLs, and in-app offline
/// downloads with Cloudflare Worker (`dynamics-cloud-api`) backed by R2 + D1.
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

  /// Downloads a cloud track (and cover art) into the app's internal documents
  /// directory (`cloud_downloads/`) so it plays 100% offline.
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

      // Download cover art so offline playback renders artwork with zero network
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
