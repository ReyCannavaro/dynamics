import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/playlist.dart';
import '../models/song.dart';
import '../services/storage_service.dart';

/// Provider for managing user playlists and their contents
class PlaylistProvider extends ChangeNotifier {
  final StorageService _storage;

  PlaylistProvider({StorageService? storage})
      : _storage = storage ?? StorageService.instance {
    loadPlaylists();
  }

  List<Playlist> _playlists = [];
  List<Playlist> get playlists => List.unmodifiable(_playlists);

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  /// Loads all playlists from local storage
  void loadPlaylists() {
    _isLoading = true;
    notifyListeners();

    try {
      _playlists = _storage.getAllPlaylists();
    } catch (e) {
      debugPrint('Error loading playlists: $e');
      _playlists = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Create a new playlist
  Future<Playlist> createPlaylist(String name, {String description = ''}) async {
    final trimmedName = name.trim();
    final validName = trimmedName.isEmpty ? 'My Playlist #${_playlists.length + 1}' : trimmedName;

    final id = 'pl_${DateTime.now().millisecondsSinceEpoch}_${_playlists.length}';
    final playlist = Playlist(
      id: id,
      name: validName,
      description: description.trim(),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await _storage.savePlaylist(playlist);
    _playlists.insert(0, playlist);
    notifyListeners();
    return playlist;
  }

  /// Delete a playlist
  Future<void> deletePlaylist(String playlistId) async {
    await _storage.deletePlaylist(playlistId);
    _playlists.removeWhere((p) => p.id == playlistId);
    notifyListeners();
  }

  /// Rename, update description, or change cover of a playlist
  Future<void> updatePlaylist(
    String playlistId, {
    String? name,
    String? description,
    String? coverPath,
    bool clearCoverPath = false,
  }) async {
    final index = _playlists.indexWhere((p) => p.id == playlistId);
    if (index == -1) return;

    final current = _playlists[index];
    final updated = current.copyWith(
      name: (name != null && name.trim().isNotEmpty) ? name.trim() : current.name,
      description: description ?? current.description,
      coverPath: coverPath,
      clearCoverPath: clearCoverPath,
      updatedAt: DateTime.now(),
    );

    await _storage.savePlaylist(updated);
    _playlists[index] = updated;
    notifyListeners();
  }

  /// Pick an image file from the device gallery and save as playlist cover
  Future<bool> pickAndSetPlaylistCover(String playlistId) async {
    try {
      final pickedFiles = await FilePicker.pickFiles(
        type: FileType.image,
      );

      if (pickedFiles.isNotEmpty) {
        final pickedPath = pickedFiles.first.path;
        if (pickedPath != null) {
          final appDocDir = await getApplicationDocumentsDirectory();
          final ext = pickedPath.contains('.') ? pickedPath.split('.').last : 'jpg';
          final savedImageFile = File('${appDocDir.path}/playlist_cover_${playlistId}_${DateTime.now().millisecondsSinceEpoch}.$ext');
          await File(pickedPath).copy(savedImageFile.path);

          await updatePlaylist(
            playlistId,
            coverPath: savedImageFile.path,
          );
          return true;
        }
      }
    } catch (e) {
      debugPrint('Error picking playlist cover: $e');
    }
    return false;
  }

  /// Remove custom cover image from a playlist
  Future<void> removePlaylistCover(String playlistId) async {
    final index = _playlists.indexWhere((p) => p.id == playlistId);
    if (index == -1) return;

    final current = _playlists[index];
    if (current.coverPath != null) {
      try {
        final file = File(current.coverPath!);
        if (file.existsSync()) {
          await file.delete();
        }
      } catch (e) {
        debugPrint('Error deleting playlist cover file: $e');
      }
    }

    await updatePlaylist(playlistId, clearCoverPath: true);
  }

  /// Add a song to a playlist
  Future<bool> addSongToPlaylist(String playlistId, String songId) async {
    final index = _playlists.indexWhere((p) => p.id == playlistId);
    if (index == -1) return false;

    final current = _playlists[index];
    if (current.containsSong(songId)) return false; // Already in playlist

    final updatedSongIds = List<String>.from(current.songIds)..add(songId);
    final updated = current.copyWith(
      songIds: updatedSongIds,
      updatedAt: DateTime.now(),
    );

    await _storage.savePlaylist(updated);
    _playlists[index] = updated;
    notifyListeners();
    return true;
  }

  /// Remove a song from a playlist
  Future<void> removeSongFromPlaylist(String playlistId, String songId) async {
    final index = _playlists.indexWhere((p) => p.id == playlistId);
    if (index == -1) return;

    final current = _playlists[index];
    final updatedSongIds = List<String>.from(current.songIds)..remove(songId);
    final updated = current.copyWith(
      songIds: updatedSongIds,
      updatedAt: DateTime.now(),
    );

    await _storage.savePlaylist(updated);
    _playlists[index] = updated;
    notifyListeners();
  }

  /// Check whether a song is already in a given playlist
  bool isSongInPlaylist(String playlistId, String songId) {
    final playlist = _playlists.firstWhere(
      (p) => p.id == playlistId,
      orElse: () => Playlist(id: '', name: ''),
    );
    return playlist.containsSong(songId);
  }

  /// Resolves the ordered list of [Song] objects from a [Playlist] and available tracks
  List<Song> getSongsForPlaylist(Playlist playlist, List<Song> allSongs) {
    final songMap = {for (final s in allSongs) s.id: s};
    final List<Song> result = [];
    for (final id in playlist.songIds) {
      final song = songMap[id];
      if (song != null) {
        result.add(song);
      }
    }
    return result;
  }
}
