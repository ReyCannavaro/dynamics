import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../models/song.dart';
import '../services/cloud_sync_service.dart';
import '../services/metadata_service.dart';
import '../services/storage_service.dart';

enum ImportPhase {
  idle,
  scanning,
  importing,
  saving,
  completed,
  failed,
}

/// Real-time progress snapshot for folder & file audio imports.
class ImportProgress {
  final ImportPhase phase;
  final int discoveredCount;
  final int processedCount;
  final int totalCount;
  final int importedCount;
  final int skippedCount;
  final String currentFileName;
  final String? message;

  const ImportProgress({
    this.phase = ImportPhase.idle,
    this.discoveredCount = 0,
    this.processedCount = 0,
    this.totalCount = 0,
    this.importedCount = 0,
    this.skippedCount = 0,
    this.currentFileName = '',
    this.message,
  });

  const ImportProgress.idle() : this();

  bool get isActive =>
      phase == ImportPhase.scanning ||
      phase == ImportPhase.importing ||
      phase == ImportPhase.saving;

  double? get fraction =>
      totalCount > 0 ? (processedCount / totalCount).clamp(0.0, 1.0) : null;
}

enum SortOption {
  dateAdded,
  title,
  artist,
  mostPlayed,
  favorites,
}

/// Aggregated artist/band summary built dynamically from imported songs.
class ArtistSummary {
  final String name;
  final List<Song> songs;
  final Uint8List? coverArtBytes;
  final int totalDurationMs;

  const ArtistSummary({
    required this.name,
    required this.songs,
    required this.coverArtBytes,
    required this.totalDurationMs,
  });
}

/// Aggregated album summary built dynamically from imported songs.
class AlbumSummary {
  final String name;
  final String artist;
  final List<Song> songs;
  final Uint8List? coverArtBytes;
  final int totalDurationMs;

  const AlbumSummary({
    required this.name,
    required this.artist,
    required this.songs,
    required this.coverArtBytes,
    required this.totalDurationMs,
  });
}

/// State management provider for song library, file importing, searching, and sorting
class LibraryProvider extends ChangeNotifier {
  final StorageService _storageService;
  final MetadataService _metadataService;
  final CloudSyncService _cloudSyncService;

  List<Song> _songs = [];
  bool _isLoading = false;
  bool _isCloudSyncing = false;
  String? _cloudSyncError;
  final Map<String, double> _downloadProgress = {};
  final Set<String> _uploadingSongIds = {};
  ImportProgress _importProgress = const ImportProgress.idle();
  String _searchQuery = '';
  SortOption _sortOption = SortOption.dateAdded;

  LibraryProvider({
    StorageService? storageService,
    MetadataService? metadataService,
    CloudSyncService? cloudSyncService,
  })  : _storageService = storageService ?? StorageService.instance,
        _metadataService = metadataService ?? MetadataService.instance,
        _cloudSyncService = cloudSyncService ?? CloudSyncService.instance {
    loadSongs();
  }

  bool get isLoading => _isLoading;
  bool get isCloudSyncing => _isCloudSyncing;
  String? get cloudSyncError => _cloudSyncError;
  double? downloadProgressFor(String songId) => _downloadProgress[songId];
  bool isDownloading(String songId) => _downloadProgress.containsKey(songId);
  bool isUploading(String songId) => _uploadingSongIds.contains(songId);
  ImportProgress get importProgress => _importProgress;
  bool get isImporting => _importProgress.isActive;
  String get searchQuery => _searchQuery;
  SortOption get sortOption => _sortOption;
  int get totalSongsCount => _songs.length;
  int get cloudTracksCount => _songs.where((s) => s.isCloudTrack).length;
  int get offlineTracksCount => _songs.where((s) => s.isDownloadedLocally).length;

  /// Clears completion/failure import status banner/toast flag
  void clearImportStatus() {
    if (_importProgress.phase == ImportPhase.completed ||
        _importProgress.phase == ImportPhase.failed) {
      _importProgress = const ImportProgress.idle();
      notifyListeners();
    }
  }

  /// Fetches catalog from Cloudflare D1 + R2 and merges seamlessly into the local library.
  /// Preserves local file paths, favorites, play counts, and timestamps.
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
        final identity = '${s.title.trim().toLowerCase()}::${s.artist.trim().toLowerCase()}';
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

      // Clean up stream-only tracks removed from cloud (keep local/downloaded tracks intact)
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

  /// Downloads a stream-only cloud song to device storage for permanent offline playback.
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

  /// Uploads a local song (audio + artwork + cached lyrics) to Cloudflare R2 + D1.
  Future<Song?> uploadSongToCloud(
    Song song, {
    required String uploadKey,
    String uploadedBy = 'rey',
    dynamic httpClient,
  }) async {
    if (_uploadingSongIds.contains(song.id)) return null;
    _uploadingSongIds.add(song.id);
    notifyListeners();

    try {
      final uploaded = await _cloudSyncService.uploadLocalTrack(
        song,
        uploadKey: uploadKey,
        uploadedBy: uploadedBy,
        client: httpClient,
      );

      final idx = _songs.indexWhere((s) => s.id == song.id);
      if (idx >= 0) {
        _songs[idx] = uploaded;
      }
      if (_storageService.isInitialized) {
        await _storageService.saveSong(uploaded);
      }
      return uploaded;
    } catch (e) {
      debugPrint('Error uploading song ${song.title} to cloud: $e');
      _cloudSyncError = 'Gagal upload "${song.title}" ke R2: $e';
      return null;
    } finally {
      _uploadingSongIds.remove(song.id);
      notifyListeners();
    }
  }

  /// Returns sorted and search-filtered songs for the UI
  List<Song> get songs {
    List<Song> result = List.from(_songs);

    // Apply search filter
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase().trim();
      result = result.where((s) {
        return s.title.toLowerCase().contains(q) ||
            s.artist.toLowerCase().contains(q) ||
            s.album.toLowerCase().contains(q);
      }).toList();
    }

    // Apply sorting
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
        // Default order
        break;
    }

    return result;
  }

  /// Load all stored songs from Hive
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

  /// Import one or multiple audio files via file picker
  Future<int> importFiles() async {
    if (isImporting) return 0;

    try {
      final pickedFiles = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: DynamicsConstants.supportedAudioExtensions,
      );

      if (pickedFiles.isEmpty) return 0;

      final paths = pickedFiles.map((f) => f.path).whereType<String>().toList();
      return await processPaths(paths);
    } catch (e) {
      debugPrint('Error picking files: $e');
      _setImportFailed('Gagal memilih file audio: $e');
      return 0;
    }
  }

  /// Pick and scan an entire folder recursively for audio files with live progress
  Future<int> importFolder() async {
    if (isImporting) return 0;

    try {
      final uri = await FilePicker.pickDirectory();
      if (uri == null) return 0;

      final directoryPath = uri.hasScheme && uri.scheme == 'file'
          ? uri.toFilePath()
          : uri.path;

      return await importDirectoryPath(directoryPath);
    } catch (e) {
      debugPrint('Error importing folder: $e');
      _setImportFailed('Gagal memindai folder: $e');
      return 0;
    }
  }

  /// Scans [directoryPath] recursively for supported audio files and imports them
  /// while publishing live scanning, extraction, and saving progress.
  Future<int> importDirectoryPath(String directoryPath) async {
    if (isImporting) return 0;

    final dir = Directory(directoryPath);
    if (!dir.existsSync()) {
      _setImportFailed('Folder tidak ditemukan atau tidak dapat diakses.');
      return 0;
    }

    _isLoading = true;
    _importProgress = const ImportProgress(
      phase: ImportPhase.scanning,
      message: 'Memindai folder musik...',
    );
    notifyListeners();
    await Future<void>.delayed(Duration.zero);

    try {
      final paths = <String>[];
      final allowed =
          DynamicsConstants.supportedAudioExtensions.map((e) => '.$e').toSet();

      var scannedEntries = 0;
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          final lowerPath = entity.path.toLowerCase();
          if (allowed.any((ext) => lowerPath.endsWith(ext))) {
            paths.add(entity.path);
          }
        }
        scannedEntries++;
        // Yield every 8 entries so UI scanning animation & file counter remain responsive
        if (scannedEntries % 8 == 0) {
          _importProgress = ImportProgress(
            phase: ImportPhase.scanning,
            discoveredCount: paths.length,
            currentFileName: entity.path.split(Platform.pathSeparator).last,
            message: 'Memindai folder... ${paths.length} lagu ditemukan',
          );
          notifyListeners();
          await Future<void>.delayed(Duration.zero);
        }
      }

      if (paths.isEmpty) {
        _isLoading = false;
        _importProgress = const ImportProgress(
          phase: ImportPhase.completed,
          discoveredCount: 0,
          totalCount: 0,
          importedCount: 0,
          message:
              'Tidak ada file audio (.mp3, .flac, .m4a, .wav, .aac, .ogg) di folder tersebut.',
        );
        notifyListeners();
        return 0;
      }

      return await processPaths(paths);
    } catch (e) {
      debugPrint('Error scanning folder $directoryPath: $e');
      _setImportFailed('Gagal membaca isi folder: $e');
      return 0;
    }
  }

  /// Extracts metadata and persists newly found audio [paths] with per-track progress.
  Future<int> processPaths(List<String> paths) async {
    if (paths.isEmpty) return 0;

    _isLoading = true;
    final total = paths.length;
    final existingIds = _songs.map((s) => s.id).toSet();
    final batchSongs = <Song>[];
    int importedCount = 0;
    int skippedCount = 0;

    _importProgress = ImportProgress(
      phase: ImportPhase.importing,
      discoveredCount: total,
      processedCount: 0,
      totalCount: total,
      message: 'Mempersiapkan impor $total lagu...',
    );
    notifyListeners();
    await Future<void>.delayed(Duration.zero);

    try {
      for (int i = 0; i < paths.length; i++) {
        final path = paths[i];
        final fileName = _basenameOf(path);

        _importProgress = ImportProgress(
          phase: ImportPhase.importing,
          discoveredCount: total,
          processedCount: i,
          totalCount: total,
          importedCount: importedCount,
          skippedCount: skippedCount,
          currentFileName: fileName,
          message: 'Memuat ${i + 1}/$total • $fileName',
        );
        notifyListeners();
        await Future<void>.delayed(Duration.zero);

        final deterministicId = sha1.convert(utf8.encode(path)).toString();
        if (existingIds.contains(deterministicId)) {
          skippedCount++;
          continue;
        }

        try {
          final song = await _metadataService.extractMetadata(path);
          if (!existingIds.contains(song.id)) {
            batchSongs.add(song);
            existingIds.add(song.id);
            importedCount++;
          } else {
            skippedCount++;
          }
        } catch (e) {
          debugPrint('Could not extract metadata for $path: $e');
          skippedCount++;
        }

        // Flush batches periodically so large folders update library progressively
        if (batchSongs.length >= 15) {
          await _storageService.saveSongs(batchSongs);
          _songs.addAll(batchSongs);
          batchSongs.clear();
          notifyListeners();
        }
      }

      if (batchSongs.isNotEmpty) {
        _importProgress = ImportProgress(
          phase: ImportPhase.saving,
          discoveredCount: total,
          processedCount: total,
          totalCount: total,
          importedCount: importedCount,
          skippedCount: skippedCount,
          message: 'Menyimpan $importedCount lagu ke library...',
        );
        notifyListeners();
        await _storageService.saveSongs(batchSongs);
        _songs.addAll(batchSongs);
        batchSongs.clear();
      }

      final summaryMessage = importedCount > 0
          ? (skippedCount > 0
              ? 'Berhasil mengimpor $importedCount lagu baru ($skippedCount sudah ada)'
              : 'Berhasil mengimpor $importedCount lagu baru')
          : 'Semua $skippedCount lagu sudah ada di library';

      _isLoading = false;
      _importProgress = ImportProgress(
        phase: ImportPhase.completed,
        discoveredCount: total,
        processedCount: total,
        totalCount: total,
        importedCount: importedCount,
        skippedCount: skippedCount,
        message: summaryMessage,
      );
      notifyListeners();
      return importedCount;
    } catch (e) {
      debugPrint('Error processing audio paths: $e');
      _setImportFailed('Terjadi kesalahan saat mengimpor lagu: $e');
      return importedCount;
    }
  }

  void _setImportFailed(String message) {
    _isLoading = false;
    _importProgress = ImportProgress(
      phase: ImportPhase.failed,
      message: message,
    );
    notifyListeners();
  }

  static String _basenameOf(String filePath) {
    final segments = filePath.split(RegExp(r'[/\\]'));
    return segments.isNotEmpty && segments.last.isNotEmpty
        ? segments.last
        : filePath;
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
      final songsList = entry.value..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      final totalMs = songsList.fold<int>(0, (sum, s) => sum + s.durationMs);
      final art = songsList.map((s) => s.coverArtBytes).firstWhere((b) => b != null && b.isNotEmpty, orElse: () => null);
      return ArtistSummary(
        name: canonicalNames[entry.key] ?? entry.key,
        songs: List.unmodifiable(songsList),
        coverArtBytes: art,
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
      final albumName = song.album.trim().isNotEmpty ? song.album.trim() : 'Unknown Album';
      final key = albumName.toLowerCase();
      canonicalNames.putIfAbsent(key, () => albumName);
      grouped.putIfAbsent(key, () => []).add(song);
    }

    final list = grouped.entries.map((entry) {
      final songsList = entry.value..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      final totalMs = songsList.fold<int>(0, (sum, s) => sum + s.durationMs);
      final art = songsList.map((s) => s.coverArtBytes).firstWhere((b) => b != null && b.isNotEmpty, orElse: () => null);
      final distinctArtists = songsList.map((s) => s.artist.trim()).toSet();
      final artistLabel = distinctArtists.length == 1 ? distinctArtists.first : 'Various Artists';

      return AlbumSummary(
        name: canonicalNames[entry.key] ?? entry.key,
        artist: artistLabel,
        songs: List.unmodifiable(songsList),
        coverArtBytes: art,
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
