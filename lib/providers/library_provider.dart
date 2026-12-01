import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../models/song.dart';
import '../services/metadata_service.dart';
import '../services/storage_service.dart';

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

  List<Song> _songs = [];
  bool _isLoading = false;
  String _searchQuery = '';
  SortOption _sortOption = SortOption.dateAdded;

  LibraryProvider({
    StorageService? storageService,
    MetadataService? metadataService,
  })  : _storageService = storageService ?? StorageService.instance,
        _metadataService = metadataService ?? MetadataService.instance {
    loadSongs();
  }

  bool get isLoading => _isLoading;
  String get searchQuery => _searchQuery;
  SortOption get sortOption => _sortOption;
  int get totalSongsCount => _songs.length;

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
    try {
      final pickedFiles = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: DynamicsConstants.supportedAudioExtensions,
      );

      if (pickedFiles.isEmpty) return 0;

      final paths = pickedFiles.map((f) => f.path).whereType<String>().toList();
      return await _processAndSavePaths(paths);
    } catch (e) {
      debugPrint('Error picking files: $e');
      return 0;
    }
  }

  /// Pick and scan an entire folder recursively for audio files
  Future<int> importFolder() async {
    try {
      final uri = await FilePicker.pickDirectory();
      if (uri == null) return 0;

      final directoryPath = uri.hasScheme && uri.scheme == 'file'
          ? uri.toFilePath()
          : uri.path;

      final dir = Directory(directoryPath);
      if (!dir.existsSync()) return 0;

      final paths = <String>[];
      final allowed = DynamicsConstants.supportedAudioExtensions.map((e) => '.$e').toSet();

      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          final ext = entity.path.toLowerCase();
          if (allowed.any((a) => ext.endsWith(a))) {
            paths.add(entity.path);
          }
        }
      }

      return await _processAndSavePaths(paths);
    } catch (e) {
      debugPrint('Error importing folder: $e');
      return 0;
    }
  }

  /// Helper to extract metadata and persist newly found audio paths
  Future<int> _processAndSavePaths(List<String> paths) async {
    if (paths.isEmpty) return 0;

    _isLoading = true;
    notifyListeners();

    final existingIds = _songs.map((s) => s.id).toSet();
    final newSongs = <Song>[];

    for (final path in paths) {
      try {
        final song = await _metadataService.extractMetadata(path);
        if (!existingIds.contains(song.id)) {
          newSongs.add(song);
          existingIds.add(song.id);
        }
      } catch (e) {
        debugPrint('Could not extract metadata for $path: $e');
      }
    }

    if (newSongs.isNotEmpty) {
      await _storageService.saveSongs(newSongs);
      _songs.addAll(newSongs);
    }

    _isLoading = false;
    notifyListeners();
    return newSongs.length;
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
