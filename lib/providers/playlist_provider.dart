import 'package:flutter/foundation.dart';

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

  /// Rename or update description of a playlist
  Future<void> updatePlaylist(String playlistId, {required String name, String? description}) async {
    final index = _playlists.indexWhere((p) => p.id == playlistId);
    if (index == -1) return;

    final current = _playlists[index];
    final updated = current.copyWith(
      name: name.trim().isNotEmpty ? name.trim() : current.name,
      description: description ?? current.description,
      updatedAt: DateTime.now(),
    );

    await _storage.savePlaylist(updated);
    _playlists[index] = updated;
    notifyListeners();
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
