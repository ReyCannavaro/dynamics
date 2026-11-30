import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/playlist.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../widgets/album_art_image.dart';
import '../widgets/song_tile.dart';

/// Screen displaying a specific custom playlist with track listing, playback, and editing
class PlaylistDetailScreen extends StatelessWidget {
  final String playlistId;

  const PlaylistDetailScreen({
    super.key,
    required this.playlistId,
  });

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

  @override
  Widget build(BuildContext context) {
    return Consumer2<PlaylistProvider, LibraryProvider>(
      builder: (context, playlistProvider, libraryProvider, _) {
        final playlist = playlistProvider.playlists.firstWhere(
          (p) => p.id == playlistId,
          orElse: () => Playlist(id: '', name: 'Not Found'),
        );

        if (playlist.id.isEmpty) {
          return const Scaffold(
            body: Center(child: Text('Playlist not found', style: TextStyle(color: DynamicsTheme.textMuted))),
          );
        }

        final songs = playlistProvider.getSongsForPlaylist(playlist, libraryProvider.songs);
        final firstSongWithArt = songs.firstWhere(
          (s) => s.coverArtBytes != null && s.coverArtBytes!.isNotEmpty,
          orElse: () => Song(id: '', title: '', artist: '', album: '', durationMs: 0, filePath: ''),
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
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, color: DynamicsTheme.textBase),
                color: DynamicsTheme.darkSurface,
                shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
                onSelected: (val) {
                  if (val == 'rename') {
                    _showRenameDialog(context, playlist);
                  } else if (val == 'delete') {
                    _confirmDelete(context, playlist);
                  }
                },
                itemBuilder: (ctx) => [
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
                        child: Container(
                          width: 170,
                          height: 170,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x80000000),
                                blurRadius: 20,
                                offset: Offset(0, 10),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: firstSongWithArt.coverArtBytes != null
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

                      // Track count & metadata
                      Text(
                        'Offline Playlist • ${songs.length} ${songs.length == 1 ? 'song' : 'songs'}',
                        style: const TextStyle(
                          color: DynamicsTheme.textMuted,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Action Buttons (Play & Shuffle)
                      if (songs.isNotEmpty)
                        Consumer<PlayerProvider>(
                          builder: (context, player, _) {
                            return Row(
                              children: [
                                // Shuffle Button
                                IconButton(
                                  icon: const Icon(Icons.shuffle_rounded, size: 28),
                                  color: player.isShuffle ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                                  onPressed: () {
                                    final shuffled = List<Song>.from(songs)..shuffle(Random());
                                    player.playQueue(shuffled, contextTitle: playlist.name);
                                  },
                                ),
                                const Spacer(),

                                // Big Spotify Green Play Button
                                GestureDetector(
                                  onTap: () {
                                    player.playQueue(songs, initialIndex: 0, contextTitle: playlist.name);
                                  },
                                  child: Container(
                                    width: 52,
                                    height: 52,
                                    decoration: const BoxDecoration(
                                      color: DynamicsTheme.spotifyGreen,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.play_arrow_rounded,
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
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.music_off_rounded,
                            color: DynamicsTheme.textSubtle,
                            size: 48,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Playlist is empty',
                            style: TextStyle(
                              color: DynamicsTheme.textBase,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Add songs by tapping the three dots ⋮ on any song in your library.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: DynamicsTheme.textMuted,
                              fontSize: 13,
                            ),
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
                              player.playSong(song, contextQueue: songs, contextTitle: playlist.name);
                            },
                            onToggleFavorite: () {
                              libraryProvider.toggleFavorite(song.id);
                            },
                            onRemoveFromPlaylist: () async {
                              await playlistProvider.removeSongFromPlaylist(playlist.id, song.id);
                            },
                          );
                        },
                        childCount: songs.length,
                      ),
                    );
                  },
                ),

              // Bottom padding for docked MiniPlayer
              const SliverToBoxAdapter(
                child: SizedBox(height: 110),
              ),
            ],
          ),
        );
      },
    );
  }
}
