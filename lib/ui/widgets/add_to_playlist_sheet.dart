import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/playlist_provider.dart';

/// Modal bottom sheet for adding or removing a song from custom playlists
class AddToPlaylistSheet extends StatelessWidget {
  final Song song;

  const AddToPlaylistSheet({
    super.key,
    required this.song,
  });

  /// Static helper to display the sheet
  static Future<void> show(BuildContext context, Song song) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AddToPlaylistSheet(song: song),
    );
  }

  void _showCreatePlaylistDialog(BuildContext context) {
    final textController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: DynamicsTheme.darkSurface,
        shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
        title: const Text(
          'New Playlist',
          style: TextStyle(
            color: DynamicsTheme.textBase,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        content: TextField(
          controller: textController,
          autofocus: true,
          style: const TextStyle(color: DynamicsTheme.textBase),
          cursorColor: DynamicsTheme.spotifyGreen,
          decoration: const InputDecoration(
            hintText: 'Give your playlist a name',
            hintStyle: TextStyle(color: DynamicsTheme.textSubtle),
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: DynamicsTheme.divider),
            ),
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: DynamicsTheme.spotifyGreen, width: 2),
            ),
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
              final name = textController.text.trim();
              if (name.isNotEmpty) {
                final playlistProvider = Provider.of<PlaylistProvider>(context, listen: false);
                final newPlaylist = await playlistProvider.createPlaylist(name);
                await playlistProvider.addSongToPlaylist(newPlaylist.id, song.id);

                if (context.mounted) {
                  Navigator.of(dialogCtx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Added to "$name"'),
                      backgroundColor: DynamicsTheme.darkSurface,
                      behavior: SnackBarBehavior.floating,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              }
            },
            child: const Text('Create', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: DynamicsTheme.darkSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: DynamicsTheme.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Add to playlist',
                      style: TextStyle(
                        color: DynamicsTheme.textBase,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: DynamicsTheme.textMuted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => _showCreatePlaylistDialog(context),
                icon: const Icon(Icons.add, color: DynamicsTheme.spotifyGreen, size: 20),
                label: const Text(
                  'New',
                  style: TextStyle(
                    color: DynamicsTheme.spotifyGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(color: DynamicsTheme.divider, height: 1),
          const SizedBox(height: 8),

          // Playlists list
          Consumer<PlaylistProvider>(
            builder: (context, provider, _) {
              final playlists = provider.playlists;

              if (playlists.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Center(
                    child: Column(
                      children: [
                        const Icon(
                          Icons.queue_music_rounded,
                          color: DynamicsTheme.textSubtle,
                          size: 48,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'No playlists yet',
                          style: TextStyle(
                            color: DynamicsTheme.textMuted,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: DynamicsTheme.spotifyGreen,
                            foregroundColor: DynamicsTheme.nearBlack,
                            shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
                          ),
                          onPressed: () => _showCreatePlaylistDialog(context),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Create Playlist', style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: playlists.length,
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    final isAdded = playlist.containsSong(song.id);

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      leading: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: DynamicsTheme.midDark,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Icon(
                          Icons.queue_music_rounded,
                          color: DynamicsTheme.textMuted,
                          size: 24,
                        ),
                      ),
                      title: Text(
                        playlist.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: DynamicsTheme.textBase,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      subtitle: Text(
                        '${playlist.songCount} ${playlist.songCount == 1 ? 'song' : 'songs'}',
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
                            await provider.removeSongFromPlaylist(playlist.id, song.id);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Removed from "${playlist.name}"'),
                                  backgroundColor: DynamicsTheme.darkSurface,
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                            }
                          } else {
                            await provider.addSongToPlaylist(playlist.id, song.id);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Added to "${playlist.name}"'),
                                  backgroundColor: DynamicsTheme.darkSurface,
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                            }
                          }
                        },
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
