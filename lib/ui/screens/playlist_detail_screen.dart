import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../models/playlist.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../widgets/album_art_image.dart';
import '../widgets/song_tile.dart';
import 'player_screen.dart';

/// Screen displaying a specific playlist with track listing, playback controls, and cover editing
class PlaylistDetailScreen extends StatelessWidget {
  final String playlistId;

  const PlaylistDetailScreen({
    super.key,
    required this.playlistId,
  });

  void _openFullPlayer(BuildContext context) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (context, animation, secondaryAnimation) => const PlayerScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final tween = Tween<Offset>(
            begin: const Offset(0.0, 1.0),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeOutCubic));

          return SlideTransition(
            position: animation.drive(tween),
            child: child,
          );
        },
      ),
    );
  }

  void _showRenameDialog(BuildContext context, Playlist playlist) {
    final textController = TextEditingController(text: playlist.name);

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: DynamicsTheme.darkSurface,
        shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
        title: const Text(
          'Rename Playlist',
          style: TextStyle(color: DynamicsTheme.textBase, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: textController,
          autofocus: true,
          style: const TextStyle(color: DynamicsTheme.textBase),
          cursorColor: DynamicsTheme.spotifyGreen,
          decoration: const InputDecoration(
            hintText: 'Playlist name',
            hintStyle: TextStyle(color: DynamicsTheme.textSubtle),
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: DynamicsTheme.divider)),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: DynamicsTheme.spotifyGreen, width: 2)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel', style: TextStyle(color: DynamicsTheme.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: DynamicsTheme.spotifyGreen,
              foregroundColor: DynamicsTheme.nearBlack,
              shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
            ),
            onPressed: () async {
              final newName = textController.text.trim();
              if (newName.isNotEmpty) {
                await Provider.of<PlaylistProvider>(context, listen: false).updatePlaylist(playlist.id, name: newName);
                if (dialogCtx.mounted) {
                  Navigator.of(dialogCtx).pop();
                }
              }
            },
            child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, Playlist playlist) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: DynamicsTheme.darkSurface,
        shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
        title: const Text(
          'Delete Playlist?',
          style: TextStyle(color: DynamicsTheme.textBase, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Are you sure you want to delete "${playlist.name}"? Your audio files will not be deleted.',
          style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel', style: TextStyle(color: DynamicsTheme.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: DynamicsTheme.negativeRed,
              foregroundColor: DynamicsTheme.textBase,
              shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
            ),
            onPressed: () async {
              await Provider.of<PlaylistProvider>(context, listen: false).deletePlaylist(playlist.id);
              if (dialogCtx.mounted) {
                Navigator.of(dialogCtx).pop();
              }
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
            child: const Text('Delete', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _showCoverOptions(BuildContext context, Playlist playlist, PlaylistProvider playlistProvider) {
    showModalBottomSheet(
      context: context,
      backgroundColor: DynamicsTheme.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: DynamicsTheme.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Playlist Photo',
                    style: TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: DynamicsTheme.textBase),
                title: const Text('Choose photo from gallery', style: TextStyle(color: DynamicsTheme.textBase)),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  final success = await playlistProvider.pickAndSetPlaylistCover(playlist.id);
                  if (success && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Playlist cover updated'),
                        backgroundColor: DynamicsTheme.spotifyGreen,
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
              if (playlist.coverPath != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: DynamicsTheme.negativeRed),
                  title: const Text('Remove custom photo', style: TextStyle(color: DynamicsTheme.negativeRed)),
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await playlistProvider.removePlaylistCover(playlist.id);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Playlist cover removed'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTotalDuration(int totalMs) {
    final totalSeconds = totalMs ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    if (hours > 0) {
      return '$hours hr ${minutes > 0 ? '$minutes min' : ''}';
    } else if (minutes > 0) {
      return '$minutes min ${seconds > 0 ? '$seconds sec' : ''}';
    } else {
      return '$seconds sec';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLikedSongs = playlistId == DynamicsConstants.likedSongsPlaylistId;

    return Consumer2<PlaylistProvider, LibraryProvider>(
      builder: (context, playlistProvider, libraryProvider, _) {
        final Playlist playlist;
        final List<Song> songs;

        if (isLikedSongs) {
          final favSongs = libraryProvider.songs.where((s) => s.isFavorite).toList();
          playlist = Playlist(
            id: DynamicsConstants.likedSongsPlaylistId,
            name: 'Liked Songs',
            description: 'Your favorite tracks',
            songIds: favSongs.map((s) => s.id).toList(),
          );
          songs = favSongs;
        } else {
          playlist = playlistProvider.playlists.firstWhere(
            (p) => p.id == playlistId,
            orElse: () => Playlist(id: '', name: 'Not Found'),
          );
          if (playlist.id.isEmpty) {
            return const Scaffold(
              body: Center(
                child: Text('Playlist not found', style: TextStyle(color: DynamicsTheme.textMuted)),
              ),
            );
          }
          songs = playlistProvider.getSongsForPlaylist(playlist, libraryProvider.songs);
        }

        final totalDurationMs = songs.fold<int>(0, (sum, s) => sum + s.durationMs);

        final firstSongWithArt = songs.firstWhere(
          (s) => s.coverArtBytes != null && s.coverArtBytes!.isNotEmpty,
          orElse: () => const Song(id: '', title: '', artist: '', album: '', durationMs: 0, filePath: ''),
        );

        return Scaffold(
          backgroundColor: DynamicsTheme.nearBlack,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded, color: DynamicsTheme.textBase),
              onPressed: () => Navigator.of(context).pop(),
            ),
            actions: [
              if (!isLikedSongs)
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded, color: DynamicsTheme.textBase),
                  color: DynamicsTheme.darkSurface,
                  shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
                  onSelected: (val) {
                    if (val == 'rename') {
                      _showRenameDialog(context, playlist);
                    } else if (val == 'delete') {
                      _confirmDelete(context, playlist);
                    } else if (val == 'cover') {
                      _showCoverOptions(context, playlist, playlistProvider);
                    }
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(
                      value: 'cover',
                      child: Row(
                        children: [
                          Icon(Icons.photo_camera_rounded, color: DynamicsTheme.textMuted, size: 18),
                          SizedBox(width: 10),
                          Text('Edit playlist photo', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'rename',
                      child: Row(
                        children: [
                          Icon(Icons.edit_rounded, color: DynamicsTheme.textMuted, size: 18),
                          SizedBox(width: 10),
                          Text('Rename playlist', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded, color: DynamicsTheme.negativeRed, size: 18),
                          SizedBox(width: 10),
                          Text('Delete playlist', style: TextStyle(color: DynamicsTheme.negativeRed, fontSize: 13)),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          body: CustomScrollView(
            slivers: [
              // Playlist Header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: GestureDetector(
                          onTap: () {
                            if (!isLikedSongs) {
                              _showCoverOptions(context, playlist, playlistProvider);
                            }
                          },
                          child: Stack(
                            children: [
                              Container(
                                width: 170,
                                height: 170,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x80000000),
                                      blurRadius: 20,
                                      offset: Offset(0, 10),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: playlist.coverPath != null && File(playlist.coverPath!).existsSync()
                                      ? Image.file(
                                          File(playlist.coverPath!),
                                          width: 170,
                                          height: 170,
                                          fit: BoxFit.cover,
                                        )
                                      : isLikedSongs
                                          ? Container(
                                              decoration: const BoxDecoration(
                                                gradient: LinearGradient(
                                                  begin: Alignment.topLeft,
                                                  end: Alignment.bottomRight,
                                                  colors: [
                                                    Color(0xFF450AF5),
                                                    Color(0xFF8E8EE5),
                                                  ],
                                                ),
                                              ),
                                              child: const Center(
                                                child: Icon(
                                                  Icons.favorite_rounded,
                                                  size: 72,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            )
                                          : firstSongWithArt.coverArtBytes != null
                                              ? AlbumArtImage(
                                                  bytes: firstSongWithArt.coverArtBytes,
                                                  size: 170,
                                                )
                                              : Container(
                                                  color: DynamicsTheme.darkSurface,
                                                  child: const Icon(
                                                    Icons.queue_music_rounded,
                                                    size: 72,
                                                    color: DynamicsTheme.textSubtle,
                                                  ),
                                                ),
                                ),
                              ),
                              if (!isLikedSongs)
                                Positioned(
                                  bottom: 8,
                                  right: 8,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: DynamicsTheme.nearBlack.withValues(alpha: 0.8),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: DynamicsTheme.borderGray, width: 1),
                                    ),
                                    child: const Icon(
                                      Icons.camera_alt_rounded,
                                      size: 16,
                                      color: DynamicsTheme.spotifyGreen,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Playlist Title
                      Text(
                        playlist.name,
                        style: const TextStyle(
                          color: DynamicsTheme.textBase,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 6),

                      // Track count & total duration
                      Text(
                        'Offline Playlist • ${songs.length} ${songs.length == 1 ? 'song' : 'songs'} • ${_formatTotalDuration(totalDurationMs)}',
                        style: const TextStyle(
                          color: DynamicsTheme.textMuted,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Playback Action Controls (Shuffle, Repeat, and Play/Pause)
                      if (songs.isNotEmpty)
                        Consumer<PlayerProvider>(
                          builder: (context, player, _) {
                            final isThisPlaylistPlaying = player.currentSong != null &&
                                songs.any((s) => s.id == player.currentSong!.id) &&
                                (player.contextTitle == playlist.name);

                            return Row(
                              children: [
                                // Shuffle Button with visual active indicator
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.shuffle_rounded, size: 26),
                                      color: player.isShuffle ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                                      onPressed: () => player.toggleShuffle(),
                                    ),
                                    Container(
                                      width: 4,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: player.isShuffle ? DynamicsTheme.spotifyGreen : Colors.transparent,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 8),

                                // Repeat / Loop Button with visual active indicator
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: Icon(
                                        player.loopMode == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                                        size: 26,
                                      ),
                                      color: player.loopMode != LoopMode.off ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                                      onPressed: () => player.toggleRepeat(),
                                    ),
                                    Container(
                                      width: 4,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: player.loopMode != LoopMode.off ? DynamicsTheme.spotifyGreen : Colors.transparent,
                                      ),
                                    ),
                                  ],
                                ),
                                const Spacer(),

                                // Big Spotify Green Play/Pause Button
                                GestureDetector(
                                  onTap: () {
                                    if (isThisPlaylistPlaying && player.isPlaying) {
                                      player.pause();
                                    } else if (isThisPlaylistPlaying && !player.isPlaying) {
                                      player.play();
                                    } else {
                                      final queueToPlay = player.isShuffle
                                          ? (List<Song>.from(songs)..shuffle(Random()))
                                          : songs;
                                      player.playQueue(
                                        queueToPlay,
                                        initialIndex: 0,
                                        contextTitle: playlist.name,
                                      );
                                    }
                                  },
                                  child: Container(
                                    width: 52,
                                    height: 52,
                                    decoration: const BoxDecoration(
                                      color: DynamicsTheme.spotifyGreen,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      isThisPlaylistPlaying && player.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      color: DynamicsTheme.nearBlack,
                                      size: 34,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),

              // Songs List
              if (songs.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isLikedSongs ? Icons.favorite_border_rounded : Icons.music_note_rounded,
                            size: 48,
                            color: DynamicsTheme.textSubtle,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            isLikedSongs ? 'No Liked Songs yet' : 'This playlist is empty',
                            style: const TextStyle(
                              color: DynamicsTheme.textBase,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isLikedSongs
                                ? 'Tap the heart icon on any song to add it to your Liked Songs.'
                                : 'Tap the three dots on any song to add it to "${playlist.name}".',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                Consumer<PlayerProvider>(
                  builder: (context, player, _) {
                    return SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final song = songs[index];
                          final isCurrent = player.currentSong?.id == song.id;

                          return SongTile(
                            song: song,
                            isCurrent: isCurrent,
                            isPlaying: isCurrent && player.isPlaying,
                            onTap: () {
                              if (isCurrent) {
                                _openFullPlayer(context);
                              } else {
                                final queueToPlay = player.isShuffle
                                    ? (List<Song>.from(songs)..shuffle(Random()))
                                    : songs;
                                final targetIndex = queueToPlay.indexWhere((s) => s.id == song.id);
                                player.playQueue(
                                  queueToPlay,
                                  initialIndex: targetIndex >= 0 ? targetIndex : 0,
                                  contextTitle: playlist.name,
                                );
                              }
                            },
                            onToggleFavorite: () {
                              libraryProvider.toggleFavorite(song.id);
                            },
                            onRemoveFromPlaylist: isLikedSongs
                                ? null
                                : () async {
                                    await playlistProvider.removeSongFromPlaylist(playlist.id, song.id);
                                  },
                          );
                        },
                        childCount: songs.length,
                      ),
                    );
                  },
                ),

              // Bottom padding for MiniPlayer
              const SliverToBoxAdapter(
                child: SizedBox(height: 100),
              ),
            ],
          ),
        );
      },
    );
  }
}
