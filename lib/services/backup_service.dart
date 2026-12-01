import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/playlist.dart';
import '../models/song.dart';
import 'storage_service.dart';

/// Summary returned after restoring a Dynamics JSON backup.
class BackupRestoreResult {
  final int playlistsRestored;
  final int songsMatched;
  final int favoritesRestored;

  const BackupRestoreResult({
    required this.playlistsRestored,
    required this.songsMatched,
    required this.favoritesRestored,
  });
}

/// Offline-first JSON backup & restore service for playlists, favorites, and listening stats.
class BackupService {
  static BackupService? _instance;
  static BackupService get instance {
    _instance ??= BackupService._internal();
    return _instance!;
  }

  BackupService._internal();

  /// Normalizes artist + title into a resilient cross-device matching key.
  static String normalizeKey(String artist, String title) {
    final cleanArtist = artist.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final cleanTitle = title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return '$cleanArtist|$cleanTitle';
  }

  /// Builds a portable JSON backup string from local Hive storage.
  String buildBackupJson(StorageService storage) {
    final profile = storage.getUserProfile();
    final songs = storage.getAllSongs();
    final playlists = storage.getAllPlaylists();
    final songMap = {for (final s in songs) s.id: s};

    final playlistEntries = playlists.map((p) {
      final resolvedSongs = p.songIds.map((id) {
        final s = songMap[id];
        return {
          'id': id,
          'title': s?.title ?? '',
          'artist': s?.artist ?? '',
        };
      }).toList();

      return {
        'id': p.id,
        'name': p.name,
        'description': p.description,
        'songs': resolvedSongs,
      };
    }).toList();

    final songStats = songs
        .where((s) => s.playCount > 0 || s.isFavorite)
        .map((s) => {
              'id': s.id,
              'title': s.title,
              'artist': s.artist,
              'playCount': s.playCount,
              'isFavorite': s.isFavorite,
            })
        .toList();

    final payload = {
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'profile': {
        'displayName': profile.displayName,
        'bio': profile.bio,
        'totalListeningSeconds': profile.totalListeningSeconds,
      },
      'playlists': playlistEntries,
      'songStats': songStats,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Writes the backup JSON into a temporary file ready for sharing.
  Future<File> exportToTempFile(StorageService storage) async {
    final jsonString = buildBackupJson(storage);
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File('${dir.path}/dynamics_backup_$stamp.json');
    await file.writeAsString(jsonString, flush: true);
    return file;
  }

  /// Exports and opens the native OS share sheet for the JSON backup file.
  Future<void> shareBackup(StorageService storage) async {
    final file = await exportToTempFile(storage);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'Dynamics Music Backup',
        text: 'Dynamics offline playlists & listening stats backup',
      ),
    );
  }

  /// Restores playlists, favorites, and play counts from a JSON backup string.
  /// Matches tracks by ID first, then falls back to normalized (artist + title)
  /// so backups remain portable across different devices and folder paths.
  Future<BackupRestoreResult> restoreBackupFromJson(
    String jsonString,
    StorageService storage,
  ) async {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic> || !decoded.containsKey('version')) {
      throw const FormatException('Invalid Dynamics backup file format.');
    }

    final localSongs = storage.getAllSongs();
    final byId = {for (final s in localSongs) s.id: s};
    final byMeta = {for (final s in localSongs) normalizeKey(s.artist, s.title): s};

    Song? matchSong(String? id, String? artist, String? title) {
      if (id != null && byId.containsKey(id)) {
        return byId[id];
      }
      if (artist != null && title != null && artist.isNotEmpty && title.isNotEmpty) {
        return byMeta[normalizeKey(artist, title)];
      }
      return null;
    }

    int songsMatched = 0;
    int favoritesRestored = 0;
    final updatedSongs = <Song>[];

    // 1. Restore Song Stats & Favorites
    final rawStats = decoded['songStats'];
    if (rawStats is List) {
      for (final item in rawStats) {
        if (item is! Map) continue;
        final matched = matchSong(
          item['id'] as String?,
          item['artist'] as String?,
          item['title'] as String?,
        );
        if (matched == null) continue;

        songsMatched++;
        final backupPlayCount = (item['playCount'] as num?)?.toInt() ?? 0;
        final backupFavorite = (item['isFavorite'] as bool?) ?? false;

        final mergedPlayCount = max(matched.playCount, backupPlayCount);
        final mergedFavorite = matched.isFavorite || backupFavorite;
        if (!matched.isFavorite && backupFavorite) {
          favoritesRestored++;
        }

        if (mergedPlayCount != matched.playCount || mergedFavorite != matched.isFavorite) {
          final updated = matched.copyWith(
            playCount: mergedPlayCount,
            isFavorite: mergedFavorite,
          );
          byId[updated.id] = updated;
          updatedSongs.add(updated);
        }
      }
    }

    if (updatedSongs.isNotEmpty) {
      await storage.saveSongs(updatedSongs);
    }

    // 2. Restore Profile Stats
    final rawProfile = decoded['profile'];
    if (rawProfile is Map) {
      final current = storage.getUserProfile();
      final backupSeconds = (rawProfile['totalListeningSeconds'] as num?)?.toInt() ?? 0;
      final backupName = (rawProfile['displayName'] as String?)?.trim();
      final backupBio = (rawProfile['bio'] as String?)?.trim();

      final mergedProfile = current.copyWith(
        displayName: (backupName != null && backupName.isNotEmpty) ? backupName : current.displayName,
        bio: (backupBio != null && backupBio.isNotEmpty) ? backupBio : current.bio,
        totalListeningSeconds: max(current.totalListeningSeconds, backupSeconds),
      );
      await storage.saveUserProfile(mergedProfile);
    }

    // 3. Restore Playlists
    int playlistsRestored = 0;
    final rawPlaylists = decoded['playlists'];
    if (rawPlaylists is List) {
      final existingPlaylists = storage.getAllPlaylists();
      final existingById = {for (final p in existingPlaylists) p.id: p};
      final existingByName = {for (final p in existingPlaylists) p.name.toLowerCase(): p};

      for (final item in rawPlaylists) {
        if (item is! Map) continue;
        final name = (item['name'] as String?)?.trim() ?? '';
        if (name.isEmpty) continue;

        final rawSongs = item['songs'];
        final resolvedIds = <String>[];
        if (rawSongs is List) {
          for (final s in rawSongs) {
            if (s is! Map) continue;
            final matched = matchSong(
              s['id'] as String?,
              s['artist'] as String?,
              s['title'] as String?,
            );
            if (matched != null && !resolvedIds.contains(matched.id)) {
              resolvedIds.add(matched.id);
            }
          }
        }

        final backupId = (item['id'] as String?)?.trim();
        final existing = (backupId != null ? existingById[backupId] : null) ??
            existingByName[name.toLowerCase()];

        if (existing != null) {
          final mergedIds = List<String>.from(existing.songIds);
          for (final id in resolvedIds) {
            if (!mergedIds.contains(id)) {
              mergedIds.add(id);
            }
          }
          await storage.savePlaylist(existing.copyWith(songIds: mergedIds));
        } else {
          final now = DateTime.now();
          final newPlaylist = Playlist(
            id: (backupId != null && backupId.isNotEmpty)
                ? backupId
                : 'pl_${now.microsecondsSinceEpoch}',
            name: name,
            description: (item['description'] as String?) ?? '',
            songIds: resolvedIds,
            createdAt: now,
            updatedAt: now,
          );
          await storage.savePlaylist(newPlaylist);
        }
        playlistsRestored++;
      }
    }

    return BackupRestoreResult(
      playlistsRestored: playlistsRestored,
      songsMatched: songsMatched,
      favoritesRestored: favoritesRestored,
    );
  }

  /// Opens file picker to select a `.json` backup file and restores it.
  Future<BackupRestoreResult?> pickAndRestoreBackup(StorageService storage) async {
    final pickedFiles = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (pickedFiles.isEmpty) return null;

    final path = pickedFiles.first.path;
    if (path == null) return null;

    final content = await File(path).readAsString();
    return restoreBackupFromJson(content, storage);
  }
}
