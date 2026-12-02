import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../../core/color_extractor.dart';
import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../models/playlist.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/profile_provider.dart';
import '../widgets/album_art_image.dart';
import '../widgets/desktop_media_hero.dart';
import '../widgets/desktop_shell_scope.dart';
import '../widgets/desktop_track_table.dart';
import '../widgets/playlist_art_box.dart';
import '../widgets/song_tile.dart';
import 'player_screen.dart';

/// Screen displaying a specific playlist with track listing, playback controls, and cover editing
class PlaylistDetailScreen extends StatelessWidget {
  final String playlistId;
  final bool embeddedDesktop;

  const PlaylistDetailScreen({
    super.key,
    required this.playlistId,
    this.embeddedDesktop = false,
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
                final desktop = DesktopShellScope.maybeOf(context);
                if (desktop != null) {
                  desktop.openHome();
                } else {
                  Navigator.of(context).pop();
                }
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

  void _showAddSongsSheet(BuildContext context, Playlist playlist) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddSongsToPlaylistSheet(playlistId: playlist.id),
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
          (s) =>
              (s.coverArtBytes != null && s.coverArtBytes!.isNotEmpty) ||
              (s.remoteCoverUrl != null && s.remoteCoverUrl!.isNotEmpty),
          orElse: () => const Song(id: '', title: '', artist: '', album: '', durationMs: 0, filePath: ''),
        );

        if (embeddedDesktop) {
          return _DesktopPlaylistBody(
            playlist: playlist,
            songs: songs,
            isLikedSongs: isLikedSongs,
            totalDurationLabel: _formatTotalDuration(totalDurationMs),
            artSampleSong: firstSongWithArt.id.isNotEmpty ? firstSongWithArt : null,
            onShowAddSongs: () => _showAddSongsSheet(context, playlist),
            onEditCover: () => _showCoverOptions(context, playlist, playlistProvider),
            onRename: () => _showRenameDialog(context, playlist),
            onDelete: () => _confirmDelete(context, playlist),
            onRemoveSong: isLikedSongs
                ? null
                : (song) async {
                    await playlistProvider.removeSongFromPlaylist(playlist.id, song.id);
                  },
          );
        }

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
                    if (val == 'add_songs') {
                      _showAddSongsSheet(context, playlist);
                    } else if (val == 'rename') {
                      _showRenameDialog(context, playlist);
                    } else if (val == 'delete') {
                      _confirmDelete(context, playlist);
                    } else if (val == 'cover') {
                      _showCoverOptions(context, playlist, playlistProvider);
                    }
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(
                      value: 'add_songs',
                      child: Row(
                        children: [
                          Icon(Icons.add_circle_outline_rounded, color: DynamicsTheme.spotifyGreen, size: 18),
                          SizedBox(width: 10),
                          Text('Add songs', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                        ],
                      ),
                    ),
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
                                          : (firstSongWithArt.coverArtBytes != null ||
                                                  (firstSongWithArt.remoteCoverUrl != null &&
                                                      firstSongWithArt.remoteCoverUrl!.isNotEmpty))
                                              ? AlbumArtImage(
                                                  bytes: firstSongWithArt.coverArtBytes,
                                                  imageUrl: firstSongWithArt.remoteCoverUrl,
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
                                  if (!isLikedSongs) ...[
                                    const SizedBox(width: 10),
                                    OutlinedButton.icon(
                                      onPressed: () => _showAddSongsSheet(context, playlist),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: DynamicsTheme.textBase,
                                        side: const BorderSide(color: DynamicsTheme.borderGray),
                                        shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      ),
                                      icon: const Icon(Icons.add_rounded, size: 18, color: DynamicsTheme.spotifyGreen),
                                      label: const Text(
                                        'Add songs',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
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
                                : 'Add songs directly from your catalog to "${playlist.name}".',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 13),
                          ),
                          if (!isLikedSongs) ...[
                            const SizedBox(height: 20),
                            ElevatedButton.icon(
                              onPressed: () => _showAddSongsSheet(context, playlist),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: DynamicsTheme.textBase,
                                foregroundColor: DynamicsTheme.nearBlack,
                                shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                elevation: 0,
                              ),
                              icon: const Icon(Icons.add_rounded, size: 20),
                              label: const Text(
                                'ADD SONGS',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                          ],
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

class _DesktopPlaylistBody extends StatefulWidget {
  final Playlist playlist;
  final List<Song> songs;
  final bool isLikedSongs;
  final String totalDurationLabel;
  final Song? artSampleSong;
  final VoidCallback onShowAddSongs;
  final VoidCallback onEditCover;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final ValueChanged<Song>? onRemoveSong;

  const _DesktopPlaylistBody({
    required this.playlist,
    required this.songs,
    required this.isLikedSongs,
    required this.totalDurationLabel,
    required this.artSampleSong,
    required this.onShowAddSongs,
    required this.onEditCover,
    required this.onRename,
    required this.onDelete,
    required this.onRemoveSong,
  });

  @override
  State<_DesktopPlaylistBody> createState() => _DesktopPlaylistBodyState();
}

class _DesktopPlaylistBodyState extends State<_DesktopPlaylistBody> {
  final TextEditingController _filterController = TextEditingController();
  bool _showSearch = false;
  Color _accentColor = const Color(0xFF282828);
  String? _resolvedArtKey;

  @override
  void initState() {
    super.initState();
    _resolveAccent();
  }

  @override
  void didUpdateWidget(covariant _DesktopPlaylistBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playlist.id != widget.playlist.id ||
        oldWidget.artSampleSong?.id != widget.artSampleSong?.id) {
      _filterController.clear();
      _showSearch = false;
      _resolveAccent();
    }
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  Future<void> _resolveAccent() async {
    if (widget.isLikedSongs) {
      if (mounted) setState(() => _accentColor = const Color(0xFF450AF5));
      return;
    }
    final sample = widget.artSampleSong;
    if (sample == null) {
      if (mounted) setState(() => _accentColor = const Color(0xFF282828));
      return;
    }
    if (_resolvedArtKey == sample.id) return;
    _resolvedArtKey = sample.id;
    final extracted = await AlbumColorExtractor.extractDominantColor(
      sample.id,
      sample.coverArtBytes,
    );
    if (mounted && _resolvedArtKey == sample.id) {
      setState(() => _accentColor = extracted);
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final library = context.watch<LibraryProvider>();
    final profile = context.watch<ProfileProvider>();

    final query = _filterController.text.trim().toLowerCase();
    final filteredSongs = query.isEmpty
        ? widget.songs
        : widget.songs
            .where(
              (s) =>
                  s.title.toLowerCase().contains(query) ||
                  s.artist.toLowerCase().contains(query) ||
                  s.album.toLowerCase().contains(query),
            )
            .toList();

    final isThisPlaylistPlaying = player.currentSong != null &&
        widget.songs.any((s) => s.id == player.currentSong!.id) &&
        player.contextTitle == widget.playlist.name;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: DesktopMediaHero(
            accentColor: _accentColor,
            typeLabel: widget.isLikedSongs ? 'Playlist' : 'Offline Playlist',
            title: widget.playlist.name,
            onArtworkTap: widget.isLikedSongs ? null : widget.onEditCover,
            artwork: Stack(
              children: [
                PlaylistArtBox(
                  playlist: widget.playlist,
                  songs: widget.songs,
                  isLikedSongs: widget.isLikedSongs,
                  size: 188,
                  borderRadius: DynamicsTheme.radiusCard,
                ),
                if (!widget.isLikedSongs)
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: DynamicsTheme.nearBlack.withValues(alpha: 0.8),
                        shape: BoxShape.circle,
                        border: Border.all(color: DynamicsTheme.borderGray),
                      ),
                      child: const Icon(
                        Icons.photo_camera_rounded,
                        size: 15,
                        color: DynamicsTheme.spotifyGreen,
                      ),
                    ),
                  ),
              ],
            ),
            subtitle: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  profile.displayName,
                  style: const TextStyle(
                    color: DynamicsTheme.textBase,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text('•', style: TextStyle(color: DynamicsTheme.textMuted)),
                Text(
                  '${widget.songs.length} ${widget.songs.length == 1 ? 'song' : 'songs'}, ${widget.totalDurationLabel}',
                  style: const TextStyle(
                    color: DynamicsTheme.textMuted,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
        ),

        // Desktop Action Bar: Big Green Play, Shuffle, Repeat, + Add songs, Filter, Menu
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 8, 28, 16),
            child: Row(
              children: [
                Tooltip(
                  message: isThisPlaylistPlaying && player.isPlaying ? 'Pause' : 'Play playlist',
                  child: Material(
                    color: widget.songs.isNotEmpty
                        ? DynamicsTheme.spotifyGreen
                        : DynamicsTheme.midDark,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: widget.songs.isEmpty
                          ? null
                          : () {
                              if (isThisPlaylistPlaying && player.isPlaying) {
                                player.pause();
                              } else if (isThisPlaylistPlaying && !player.isPlaying) {
                                player.play();
                              } else {
                                final queueToPlay = player.isShuffle
                                    ? (List<Song>.from(widget.songs)..shuffle(Random()))
                                    : widget.songs;
                                player.playQueue(
                                  queueToPlay,
                                  initialIndex: 0,
                                  contextTitle: widget.playlist.name,
                                );
                              }
                            },
                      child: SizedBox(
                        width: 54,
                        height: 54,
                        child: Icon(
                          isThisPlaylistPlaying && player.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: widget.songs.isNotEmpty
                              ? Colors.black
                              : DynamicsTheme.textSubtle,
                          size: 34,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                IconButton(
                  tooltip: 'Shuffle',
                  icon: const Icon(Icons.shuffle_rounded, size: 24),
                  color: player.isShuffle
                      ? DynamicsTheme.spotifyGreen
                      : DynamicsTheme.textMuted,
                  onPressed: () => player.toggleShuffle(),
                ),
                IconButton(
                  tooltip: 'Repeat',
                  icon: Icon(
                    player.loopMode == LoopMode.one
                        ? Icons.repeat_one_rounded
                        : Icons.repeat_rounded,
                    size: 24,
                  ),
                  color: player.loopMode != LoopMode.off
                      ? DynamicsTheme.spotifyGreen
                      : DynamicsTheme.textMuted,
                  onPressed: () => player.toggleRepeat(),
                ),
                if (!widget.isLikedSongs) ...[
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: widget.onShowAddSongs,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: DynamicsTheme.textBase,
                      side: const BorderSide(color: DynamicsTheme.borderGray),
                      shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18, color: DynamicsTheme.spotifyGreen),
                    label: const Text(
                      'Add songs',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    tooltip: 'More options for ${widget.playlist.name}',
                    icon: const Icon(Icons.more_horiz_rounded, color: DynamicsTheme.textMuted, size: 24),
                    color: DynamicsTheme.darkSurface,
                    shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
                    onSelected: (val) {
                      if (val == 'cover') {
                        widget.onEditCover();
                      } else if (val == 'rename') {
                        widget.onRename();
                      } else if (val == 'delete') {
                        widget.onDelete();
                      }
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'cover',
                        child: Text('Edit playlist photo', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                      ),
                      const PopupMenuItem(
                        value: 'rename',
                        child: Text('Rename playlist', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete playlist', style: TextStyle(color: DynamicsTheme.negativeRed, fontSize: 13)),
                      ),
                    ],
                  ),
                ],
                const Spacer(),
                if (_showSearch)
                  Container(
                    width: 220,
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: DynamicsTheme.midDark,
                      borderRadius: DynamicsTheme.radiusSmall,
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.search_rounded, size: 17, color: DynamicsTheme.textMuted),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _filterController,
                            autofocus: true,
                            style: const TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
                            cursorColor: DynamicsTheme.spotifyGreen,
                            decoration: const InputDecoration(
                              hintText: 'Find in playlist',
                              hintStyle: TextStyle(color: DynamicsTheme.textSubtle, fontSize: 12.5),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                  ),
                IconButton(
                  tooltip: _showSearch ? 'Close filter' : 'Search in playlist',
                  icon: Icon(_showSearch ? Icons.close_rounded : Icons.search_rounded, size: 20),
                  color: _showSearch ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                  onPressed: () {
                    setState(() {
                      _showSearch = !_showSearch;
                      if (!_showSearch) _filterController.clear();
                    });
                  },
                ),
              ],
            ),
          ),
        ),

        // Empty State or Track Table
        if (widget.songs.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.isLikedSongs ? Icons.favorite_border_rounded : Icons.music_note_rounded,
                      size: 48,
                      color: DynamicsTheme.textSubtle,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.isLikedSongs ? 'No Liked Songs yet' : 'This playlist is empty',
                      style: const TextStyle(
                        color: DynamicsTheme.textBase,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.isLikedSongs
                          ? 'Save tracks to Liked Songs to see them collected here.'
                          : 'Add songs directly from your library into "${widget.playlist.name}".',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 13),
                    ),
                    if (!widget.isLikedSongs) ...[
                      const SizedBox(height: 18),
                      ElevatedButton.icon(
                        onPressed: widget.onShowAddSongs,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: DynamicsTheme.textBase,
                          foregroundColor: DynamicsTheme.nearBlack,
                          shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 20),
                        label: const Text(
                          'ADD SONGS',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 1.2),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          )
        else
          SliverToBoxAdapter(
            child: DesktopTrackTable(
              songs: filteredSongs,
              contextTitle: widget.playlist.name,
              emptyTitle: 'No matching songs in playlist',
              emptySubtitle: 'Try clearing the filter inside "${widget.playlist.name}".',
              onRemoveFromPlaylist: widget.onRemoveSong,
              onDelete: (s) => library.deleteSong(s.id),
            ),
          ),

        const SliverToBoxAdapter(child: SizedBox(height: 36)),
      ],
    );
  }
}

/// Modal bottom sheet allowing users to search and add/remove tracks directly from a playlist
class _AddSongsToPlaylistSheet extends StatefulWidget {
  final String playlistId;

  const _AddSongsToPlaylistSheet({required this.playlistId});

  @override
  State<_AddSongsToPlaylistSheet> createState() => _AddSongsToPlaylistSheetState();
}

class _AddSongsToPlaylistSheetState extends State<_AddSongsToPlaylistSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Consumer2<PlaylistProvider, LibraryProvider>(
      builder: (context, playlistProvider, libraryProvider, _) {
        final playlist = playlistProvider.playlists.firstWhere(
          (p) => p.id == widget.playlistId,
          orElse: () => Playlist(id: '', name: 'Playlist'),
        );
        final inPlaylistIds = playlist.songIds.toSet();
        final trimmed = _query.trim().toLowerCase();

        final filteredSongs = trimmed.isEmpty
            ? libraryProvider.songs
            : libraryProvider.songs.where((s) {
                return s.title.toLowerCase().contains(trimmed) ||
                    s.artist.toLowerCase().contains(trimmed) ||
                    s.album.toLowerCase().contains(trimmed);
              }).toList();

        return Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Material(
            color: DynamicsTheme.darkSurface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.85,
              child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: DynamicsTheme.borderGray,
                    borderRadius: DynamicsTheme.radiusPill,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Add to "${playlist.name}"',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: DynamicsTheme.textBase,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${inPlaylistIds.length} ${inPlaylistIds.length == 1 ? 'song' : 'songs'} in playlist',
                              style: const TextStyle(
                                color: DynamicsTheme.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text(
                          'DONE',
                          style: TextStyle(
                            color: DynamicsTheme.spotifyGreen,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(color: DynamicsTheme.textBase, fontSize: 14),
                    cursorColor: DynamicsTheme.spotifyGreen,
                    onChanged: (val) => setState(() => _query = val),
                    decoration: InputDecoration(
                      hintText: 'Search songs, artists, albums...',
                      hintStyle: const TextStyle(color: DynamicsTheme.textSubtle, fontSize: 14),
                      prefixIcon: const Icon(Icons.search_rounded, color: DynamicsTheme.textMuted, size: 20),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, color: DynamicsTheme.textMuted, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: DynamicsTheme.midDark,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: DynamicsTheme.radiusPill,
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: filteredSongs.isEmpty
                      ? const Center(
                          child: Text(
                            'No matching songs found',
                            style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 14),
                          ),
                        )
                      : ListView.builder(
                          itemCount: filteredSongs.length,
                          padding: const EdgeInsets.only(bottom: 20),
                          itemBuilder: (context, index) {
                            final song = filteredSongs[index];
                            final isAdded = inPlaylistIds.contains(song.id);

                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                              leading: AlbumArtImage(
                                bytes: song.coverArtBytes,
                                imageUrl: song.remoteCoverUrl,
                                size: 46,
                                borderRadius: DynamicsTheme.radiusSmall,
                              ),
                              title: Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: DynamicsTheme.textBase,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: DynamicsTheme.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                              trailing: IconButton(
                                icon: Icon(
                                  isAdded ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                                  color: isAdded ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                                  size: 26,
                                ),
                                onPressed: () async {
                                  if (isAdded) {
                                    await playlistProvider.removeSongFromPlaylist(widget.playlistId, song.id);
                                  } else {
                                    await playlistProvider.addSongToPlaylist(widget.playlistId, song.id);
                                  }
                                },
                              ),
                              onTap: () async {
                                if (isAdded) {
                                  await playlistProvider.removeSongFromPlaylist(widget.playlistId, song.id);
                                } else {
                                  await playlistProvider.addSongToPlaylist(widget.playlistId, song.id);
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
      },
    );
  }
}
