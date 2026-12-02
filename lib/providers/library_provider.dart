import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';

import '../models/song.dart';
import '../services/cloud_sync_service.dart';
import '../services/storage_service.dart';

/// Live progress snapshot for batch downloading cloud tracks to app storage.
class BatchDownloadProgress {
  final bool isActive;
  final int completedCount;
  final int totalCount;
  final String currentTitle;

  const BatchDownloadProgress({
    this.isActive = false,
    this.completedCount = 0,
    this.totalCount = 0,
    this.currentTitle = '',
  });

  const BatchDownloadProgress.idle() : this();

  double get fraction =>
      totalCount > 0 ? (completedCount / totalCount).clamp(0.0, 1.0) : 0.0;
}

enum SortOption {
  dateAdded,
  title,
  artist,
  mostPlayed,
  favorites,
}

/// Aggregated artist/band summary built dynamically from library songs.
class ArtistSummary {
  final String name;
  final List<Song> songs;
  final Uint8List? coverArtBytes;
  final String? coverArtUrl;
  final int totalDurationMs;

  const ArtistSummary({
    required this.name,
    required this.songs,
    required this.coverArtBytes,
    this.coverArtUrl,
    required this.totalDurationMs,
  });
}

/// Aggregated album summary built dynamically from library songs.
class AlbumSummary {
  final String name;
  final String artist;
  final List<Song> songs;
  final Uint8List? coverArtBytes;
  final String? coverArtUrl;
  final int totalDurationMs;

  const AlbumSummary({
    required this.name,
    required this.artist,
    required this.songs,
    required this.coverArtBytes,
    this.coverArtUrl,
    required this.totalDurationMs,
  });
}

/// State management provider for global Cloud library sync and local offline downloads.
class LibraryProvider extends ChangeNotifier {
  final StorageService _storageService;
  final CloudSyncService _cloudSyncService;

  List<Song> _songs = [];
  bool _isLoading = false;
  bool _isCloudSyncing = false;
  String? _cloudSyncError;
  final Map<String, double> _downloadProgress = {};
  BatchDownloadProgress _batchDownload = const BatchDownloadProgress.idle();
  bool _cancelBatchRequested = false;
  String _searchQuery = '';
  SortOption _sortOption = SortOption.dateAdded;

  LibraryProvider({
    StorageService? storageService,
    CloudSyncService? cloudSyncService,
  })  : _storageService = storageService ?? StorageService.instance,
        _cloudSyncService = cloudSyncService ?? CloudSyncService.instance {
    loadSongs();
  }

  bool get isLoading => _isLoading;
  bool get isCloudSyncing => _isCloudSyncing;
  String? get cloudSyncError => _cloudSyncError;
  double? downloadProgressFor(String songId) => _downloadProgress[songId];
  bool isDownloading(String songId) => _downloadProgress.containsKey(songId);
  BatchDownloadProgress get batchDownloadProgress => _batchDownload;
  bool get isBatchDownloading => _batchDownload.isActive;
  String get searchQuery => _searchQuery;
  SortOption get sortOption => _sortOption;
  int get totalSongsCount => _songs.length;
  int get cloudTracksCount => _songs.where((s) => s.isCloudTrack).length;
  int get offlineTracksCount => _songs.where((s) => s.isDownloadedLocally).length;
  int get streamOnlyCount => _songs.where((s) => s.isStreamOnly).length;

  /// Returns the complete unfiltered library tracks.
  List<Song> get allSongs => List.unmodifiable(_songs);

  /// Returns all songs saved offline in the app directory.
  List<Song> get downloadedSongs =>
      songs.where((s) => s.isDownloadedLocally).toList();

  /// Returns sorted and search-filtered songs for the UI.
  List<Song> get songs {
    List<Song> result = List.from(_songs);

    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase().trim();
      result = result.where((s) {
        return s.title.toLowerCase().contains(q) ||
            s.artist.toLowerCase().contains(q) ||
            s.album.toLowerCase().contains(q);
      }).toList();
    }

    switch (_sortOption) {
      case SortOption.title:
        result.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case SortOption.artist:
        result.sort((a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
        break;
      case SortOption.mostPlayed:
        result.sort((a, b) => b.playCount.compareTo(a.playCount));
        break;
      case SortOption.favorites:
        result = result.where((s) => s.isFavorite).toList()
          ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case SortOption.dateAdded:
        break;
    }

    return result;
  }

  /// Load all cached/downloaded songs from Hive.
  Future<void> loadSongs() async {
    if (!_storageService.isInitialized) return;

    _isLoading = true;
    notifyListeners();

    try {
      _songs = _storageService.getAllSongs();
    } catch (e) {
      debugPrint('Error loading songs from storage: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Fetches catalog from Cloudflare D1 + R2 and merges seamlessly into the library.
  /// Preserves local downloaded paths, favorites, play counts, and timestamps.
  Future<int> syncCloudLibrary({
    bool silent = false,
    dynamic httpClient,
  }) async {
    if (_isCloudSyncing) return 0;

    _isCloudSyncing = true;
    _cloudSyncError = null;
    if (!silent) notifyListeners();

    try {
      final remoteTracks = await _cloudSyncService.fetchCloudTracks(
        client: httpClient,
      );

      final existingByCloudId = <String, int>{};
      final existingByIdentity = <String, int>{};
      for (int i = 0; i < _songs.length; i++) {
        final s = _songs[i];
        if (s.cloudId != null && s.cloudId!.isNotEmpty) {
          existingByCloudId[s.cloudId!] = i;
        }
        final identity =
            '${s.title.trim().toLowerCase()}::${s.artist.trim().toLowerCase()}';
        existingByIdentity[identity] = i;
      }

      final remoteCloudIds = <String>{};
      final toPersist = <Song>[];
      int addedCount = 0;

      for (final remote in remoteTracks) {
        final rCloudId = remote.cloudId;
        if (rCloudId != null) remoteCloudIds.add(rCloudId);

        final identity =
            '${remote.title.trim().toLowerCase()}::${remote.artist.trim().toLowerCase()}';
        final existingIdx = (rCloudId != null ? existingByCloudId[rCloudId] : null) ??
            existingByIdentity[identity];

        if (existingIdx != null) {
          final existing = _songs[existingIdx];
          final merged = existing.copyWith(
            cloudId: rCloudId ?? existing.cloudId,
            remoteUrl: remote.remoteUrl,
            remoteCoverUrl: remote.remoteCoverUrl,
            durationMs: existing.durationMs > 0 ? existing.durationMs : remote.durationMs,
          );
          _songs[existingIdx] = merged;
          toPersist.add(merged);
        } else {
          _songs.add(remote);
          toPersist.add(remote);
          addedCount++;
        }
      }

      // Clean up stream-only tracks removed from Cloud (preserve downloaded offline tracks)
      final staleIds = <String>[];
      _songs.removeWhere((s) {
        if (s.isStreamOnly && s.cloudId != null && !remoteCloudIds.contains(s.cloudId)) {
          staleIds.add(s.id);
          return true;
        }
        return false;
      });

      if (_storageService.isInitialized) {
        if (toPersist.isNotEmpty) {
          await _storageService.saveSongs(toPersist);
        }
        for (final staleId in staleIds) {
          await _storageService.deleteSong(staleId);
        }
      }

      return addedCount;
    } catch (e) {
      debugPrint('Cloud library sync error: $e');
      if (!silent) {
        _cloudSyncError = 'Gagal sinkronisasi Cloud: $e';
      }
      return 0;
    } finally {
      _isCloudSyncing = false;
      notifyListeners();
    }
  }

  /// Downloads a single stream-only cloud song into the app's offline directory.
  Future<Song?> downloadCloudSong(
    Song song, {
    Directory? targetDirOverride,
    dynamic httpClient,
  }) async {
    if (!song.isCloudTrack || isDownloading(song.id)) return null;

    _downloadProgress[song.id] = 0.0;
    notifyListeners();

    try {
      final downloaded = await _cloudSyncService.downloadCloudTrack(
        song,
        targetDirOverride: targetDirOverride,
        client: httpClient,
        onProgress: (fraction) {
          _downloadProgress[song.id] = fraction;
          notifyListeners();
        },
      );

      final idx = _songs.indexWhere((s) => s.id == song.id);
      if (idx >= 0) {
        _songs[idx] = downloaded;
      }
      if (_storageService.isInitialized) {
        await _storageService.saveSong(downloaded);
      }
      return downloaded;
    } catch (e) {
      debugPrint('Error downloading cloud song ${song.title}: $e');
      _cloudSyncError = 'Gagal mengunduh "${song.title}": $e';
      return null;
    } finally {
      _downloadProgress.remove(song.id);
      notifyListeners();
    }
  }

  /// Downloads all currently stream-only songs into the app's offline storage.
  Future<int> downloadAllCloudSongs({
    Directory? targetDirOverride,
    dynamic httpClient,
  }) async {
    if (_batchDownload.isActive) return 0;

    final pending = _songs.where((s) => s.isStreamOnly).toList();
    if (pending.isEmpty) return 0;

    _cancelBatchRequested = false;
    int successCount = 0;

    for (int i = 0; i < pending.length; i++) {
      if (_cancelBatchRequested) break;
      final song = pending[i];
      _batchDownload = BatchDownloadProgress(
        isActive: true,
        completedCount: i,
        totalCount: pending.length,
        currentTitle: '${song.artist} - ${song.title}',
      );
      notifyListeners();

      final result = await downloadCloudSong(
        song,
        targetDirOverride: targetDirOverride,
        httpClient: httpClient,
      );
      if (result != null) {
        successCount++;
      }
    }

    _batchDownload = const BatchDownloadProgress.idle();
    _cancelBatchRequested = false;
    notifyListeners();
    return successCount;
  }

  void cancelBatchDownload() {
    if (_batchDownload.isActive) {
      _cancelBatchRequested = true;
    }
  }

  /// Removes a downloaded offline copy while keeping the track streamable from Cloud.
  Future<void> removeOfflineCopy(Song song) async {
    if (!song.isCloudTrack || !song.isDownloadedLocally) return;

    try {
      final file = File(song.filePath);
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('Failed deleting local copy ${song.filePath}: $e');
    }

    final reverted = song.copyWith(filePath: '');
    final idx = _songs.indexWhere((s) => s.id == song.id);
    if (idx >= 0) {
      _songs[idx] = reverted;
    }
    if (_storageService.isInitialized) {
      await _storageService.saveSong(reverted);
    }
    notifyListeners();
  }

  /// Delete a song from storage and library
  Future<void> deleteSong(String songId) async {
    await _storageService.deleteSong(songId);
    _songs.removeWhere((s) => s.id == songId);
    notifyListeners();
  }

  /// Toggle favorite on a song
  Future<void> toggleFavorite(String songId) async {
    final newStatus = await _storageService.toggleFavorite(songId);
    final index = _songs.indexWhere((s) => s.id == songId);
    if (index >= 0) {
      _songs[index] = _songs[index].copyWith(isFavorite: newStatus);
      notifyListeners();
    }
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setSortOption(SortOption option) {
    _sortOption = option;
    notifyListeners();
  }

  /// Splits collaborative artist strings (e.g. "Biru Baru, Feby Putri") into individual names.
  static List<String> extractArtistNames(String rawArtist) {
    final parts = rawArtist
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return parts.isEmpty ? const ['Unknown Artist'] : parts;
  }

  /// Formats cumulative millisecond duration concisely (e.g. "45 min" or "1 hr 15 min").
  static String formatTotalRuntime(int totalMs) {
    final totalSec = totalMs ~/ 1000;
    final hours = totalSec ~/ 3600;
    final minutes = (totalSec % 3600) ~/ 60;
    final seconds = totalSec % 60;

    if (hours > 0) {
      return '$hours hr $minutes min';
    }
    if (minutes > 0) {
      return seconds > 0 ? '$minutes min $seconds sec' : '$minutes min';
    }
    return '$seconds sec';
  }

  /// Groups all library songs by artist/band, sorted by track count then A-Z.
  List<ArtistSummary> get artists {
    final Map<String, String> canonicalNames = {};
    final Map<String, List<Song>> grouped = {};

    for (final song in _songs) {
      final seenInSong = <String>{};
      for (final name in extractArtistNames(song.artist)) {
        final key = name.toLowerCase();
        if (!seenInSong.add(key)) continue;
        canonicalNames.putIfAbsent(key, () => name);
        grouped.putIfAbsent(key, () => []).add(song);
      }
    }

    final list = grouped.entries.map((entry) {
      final songsList = entry.value
        ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      final totalMs = songsList.fold<int>(0, (sum, s) => sum + s.durationMs);
      final art = songsList
          .map((s) => s.coverArtBytes)
          .firstWhere((b) => b != null && b.isNotEmpty, orElse: () => null);
      final artUrl = songsList
          .map((s) => s.remoteCoverUrl)
          .firstWhere((u) => u != null && u.isNotEmpty, orElse: () => null);
      return ArtistSummary(
        name: canonicalNames[entry.key] ?? entry.key,
        songs: List.unmodifiable(songsList),
        coverArtBytes: art,
        coverArtUrl: artUrl,
        totalDurationMs: totalMs,
      );
    }).toList();

    list.sort((a, b) {
      final countCmp = b.songs.length.compareTo(a.songs.length);
      return countCmp != 0 ? countCmp : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  /// Groups all library songs by album, sorted by track count then A-Z.
  List<AlbumSummary> get albums {
    final Map<String, String> canonicalNames = {};
    final Map<String, List<Song>> grouped = {};

    for (final song in _songs) {
      final albumName =
          song.album.trim().isNotEmpty ? song.album.trim() : 'Unknown Album';
      final key = albumName.toLowerCase();
      canonicalNames.putIfAbsent(key, () => albumName);
      grouped.putIfAbsent(key, () => []).add(song);
    }

    final list = grouped.entries.map((entry) {
      final songsList = entry.value
        ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      final totalMs = songsList.fold<int>(0, (sum, s) => sum + s.durationMs);
      final art = songsList
          .map((s) => s.coverArtBytes)
          .firstWhere((b) => b != null && b.isNotEmpty, orElse: () => null);
      final artUrl = songsList
          .map((s) => s.remoteCoverUrl)
          .firstWhere((u) => u != null && u.isNotEmpty, orElse: () => null);
      final distinctArtists = songsList.map((s) => s.artist.trim()).toSet();
      final artistLabel =
          distinctArtists.length == 1 ? distinctArtists.first : 'Various Artists';

      return AlbumSummary(
        name: canonicalNames[entry.key] ?? entry.key,
        artist: artistLabel,
        songs: List.unmodifiable(songsList),
        coverArtBytes: art,
        coverArtUrl: artUrl,
        totalDurationMs: totalMs,
      );
    }).toList();

    list.sort((a, b) {
      final countCmp = b.songs.length.compareTo(a.songs.length);
      return countCmp != 0 ? countCmp : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  /// Returns all songs featuring [artistName] (case-insensitive).
  List<Song> getSongsByArtist(String artistName) {
    final target = artistName.trim().toLowerCase();
    return _songs.where((s) {
      return extractArtistNames(s.artist).any((a) => a.toLowerCase() == target) ||
          s.artist.trim().toLowerCase() == target;
    }).toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  }

  /// Returns all songs belonging to [albumName] (case-insensitive).
  List<Song> getSongsByAlbum(String albumName) {
    final target = albumName.trim().toLowerCase();
    return _songs.where((s) {
      final album = s.album.trim().isNotEmpty ? s.album.trim() : 'Unknown Album';
      return album.toLowerCase() == target;
    }).toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  }
}
