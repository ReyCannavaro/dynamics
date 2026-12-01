import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../services/storage_service.dart';
import '../screens/artist_detail_screen.dart';
import 'add_to_playlist_sheet.dart';
import 'album_art_image.dart';

/// Spotify-styled song row with thumbnail, title, artist, active playback indicator, and options menu
class SongTile extends StatelessWidget {
  final Song song;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onDelete;
  final VoidCallback? onRemoveFromPlaylist;
  final VoidCallback? onAddToQueue;
  final bool enableSwipeToQueue;

  const SongTile({
    super.key,
    required this.song,
    this.isCurrent = false,
    this.isPlaying = false,
    required this.onTap,
    this.onToggleFavorite,
    this.onDelete,
    this.onRemoveFromPlaylist,
    this.onAddToQueue,
    this.enableSwipeToQueue = true,
  });

  void _triggerAddToQueue(BuildContext context) {
    if (onAddToQueue != null) {
      onAddToQueue!();
    } else {
      final player = Provider.of<PlayerProvider?>(context, listen: false);
      player?.addToQueue(song);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added to queue: "${song.title}"'),
        backgroundColor: DynamicsTheme.darkSurface,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Future<void> _downloadForOffline(
    BuildContext context,
    LibraryProvider library,
  ) async {
    final downloaded = await library.downloadCloudSong(song);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          downloaded != null
              ? 'Downloaded "${song.title}" for offline playback'
              : (library.cloudSyncError ?? 'Failed to download "${song.title}"'),
        ),
        backgroundColor: DynamicsTheme.darkSurface,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _uploadToCloud(
    BuildContext context,
    LibraryProvider library,
  ) async {
    final storage = StorageService.instance;
    var key = storage.isInitialized ? storage.getCloudUploadKey() : '';

    if (key.isEmpty) {
      final controller = TextEditingController();
      final entered = await showDialog<String>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          backgroundColor: DynamicsTheme.darkSurface,
          shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
          title: const Text(
            'Cloudflare R2 Upload Key',
            style: TextStyle(color: DynamicsTheme.textBase, fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: TextField(
            controller: controller,
            obscureText: true,
            style: const TextStyle(color: DynamicsTheme.textBase),
            cursorColor: DynamicsTheme.spotifyGreen,
            decoration: const InputDecoration(
              hintText: 'Paste X-Dynamics-Key (dyn_...)',
              hintStyle: TextStyle(color: DynamicsTheme.textSubtle),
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
              onPressed: () => Navigator.of(dialogCtx).pop(controller.text.trim()),
              child: const Text('Upload', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
      if (entered == null || entered.isEmpty) return;
      key = entered;
      if (storage.isInitialized) {
        await storage.setCloudUploadKey(key);
      }
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Uploading "${song.title}" to Cloudflare R2...'),
        backgroundColor: DynamicsTheme.darkSurface,
        duration: const Duration(seconds: 2),
      ),
    );

    final uploaded = await library.uploadSongToCloud(song, uploadKey: key);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          uploaded != null
              ? 'Uploaded "${song.title}" to Dynamics Cloud!'
              : (library.cloudSyncError ?? 'Upload failed'),
        ),
        backgroundColor: DynamicsTheme.darkSurface,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleColor = isCurrent ? DynamicsTheme.spotifyGreen : DynamicsTheme.textBase;
    final library = Provider.of<LibraryProvider?>(context);
    final downloadProgress = library?.downloadProgressFor(song.id);
    final isDownloading = downloadProgress != null;
    final isUploading = library?.isUploading(song.id) ?? false;

    final tileContent = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: DynamicsTheme.radiusCard,
        splashColor: DynamicsTheme.darkCard.withValues(alpha: 0.5),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            children: [
              // Album Art Thumbnail
              AlbumArtImage(
                bytes: song.coverArtBytes,
                imageUrl: song.remoteCoverUrl,
                size: 48,
                borderRadius: DynamicsTheme.radiusSmall,
              ),
              const SizedBox(width: 14),

              // Title and Artist Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 15,
                        fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (song.isStreamOnly) ...[
                          const Icon(
                            Icons.cloud_outlined,
                            size: 13,
                            color: DynamicsTheme.textMuted,
                          ),
                          const SizedBox(width: 4),
                        ] else if (song.isCloudTrack && song.isDownloadedLocally) ...[
                          const Icon(
                            Icons.offline_pin_rounded,
                            size: 13,
                            color: DynamicsTheme.spotifyGreen,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            '${song.artist} • ${song.formattedDuration}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: DynamicsTheme.textMuted,
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Active Playing Indicator
              if (isCurrent) ...[
                Icon(
                  isPlaying ? Icons.volume_up_rounded : Icons.pause_rounded,
                  color: DynamicsTheme.spotifyGreen,
                  size: 20,
                ),
                const SizedBox(width: 8),
              ],

              // Cloud Download / Progress Control
              if (isDownloading || isUploading)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      value: isDownloading && downloadProgress > 0 ? downloadProgress : null,
                      strokeWidth: 2.0,
                      valueColor: const AlwaysStoppedAnimation<Color>(DynamicsTheme.spotifyGreen),
                    ),
                  ),
                )
              else if (song.isStreamOnly && library != null)
                IconButton(
                  icon: const Icon(
                    Icons.download_for_offline_outlined,
                    color: DynamicsTheme.textMuted,
                    size: 20,
                  ),
                  tooltip: 'Download for offline',
                  splashRadius: 20,
                  onPressed: () => _downloadForOffline(context, library),
                ),

              // Favorite Heart Button
              IconButton(
                icon: Icon(
                  song.isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  color: song.isFavorite ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                  size: 20,
                ),
                splashRadius: 20,
                onPressed: onToggleFavorite,
              ),

              // Options Menu
              PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: DynamicsTheme.textMuted,
                  size: 20,
                ),
                color: DynamicsTheme.darkSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: DynamicsTheme.radiusCard,
                ),
                onSelected: (value) {
                  if (value == 'play_next') {
                    final player = Provider.of<PlayerProvider>(context, listen: false);
                    player.playNext(song);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Playing next: "${song.title}"'),
                        backgroundColor: DynamicsTheme.darkSurface,
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  } else if (value == 'add_to_queue') {
                    _triggerAddToQueue(context);
                  } else if (value == 'download_offline' && library != null) {
                    _downloadForOffline(context, library);
                  } else if (value == 'remove_offline' && library != null) {
                    library.removeOfflineCopy(song);
                  } else if (value == 'upload_cloud' && library != null) {
                    _uploadToCloud(context, library);
                  } else if (value == 'go_to_artist') {
                    final primaryArtist = LibraryProvider.extractArtistNames(song.artist).first;
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ArtistDetailScreen(title: primaryArtist),
                      ),
                    );
                  } else if (value == 'playlist') {
                    AddToPlaylistSheet.show(context, song);
                  } else if (value == 'remove_from_playlist') {
                    onRemoveFromPlaylist?.call();
                  } else if (value == 'delete') {
                    onDelete?.call();
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'play_next',
                    child: Row(
                      children: [
                        Icon(Icons.playlist_play_rounded, color: DynamicsTheme.spotifyGreen, size: 20),
                        SizedBox(width: 10),
                        Text('Play next', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'add_to_queue',
                    child: Row(
                      children: [
                        Icon(Icons.queue_music_rounded, color: DynamicsTheme.spotifyGreen, size: 20),
                        SizedBox(width: 10),
                        Text('Add to queue', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                      ],
                    ),
                  ),
                  if (song.isStreamOnly && library != null)
                    const PopupMenuItem(
                      value: 'download_offline',
                      child: Row(
                        children: [
                          Icon(Icons.download_for_offline_outlined, color: DynamicsTheme.spotifyGreen, size: 20),
                          SizedBox(width: 10),
                          Text('Download for offline', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                        ],
                      ),
                    ),
                  if (song.isCloudTrack && song.isDownloadedLocally && library != null)
                    const PopupMenuItem(
                      value: 'remove_offline',
                      child: Row(
                        children: [
                          Icon(Icons.cloud_done_outlined, color: DynamicsTheme.textMuted, size: 20),
                          SizedBox(width: 10),
                          Text('Remove offline copy', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                        ],
                      ),
                    ),
                  if (!song.isCloudTrack && song.isDownloadedLocally && library != null)
                    const PopupMenuItem(
                      value: 'upload_cloud',
                      child: Row(
                        children: [
                          Icon(Icons.cloud_upload_outlined, color: DynamicsTheme.spotifyGreen, size: 20),
                          SizedBox(width: 10),
                          Text('Upload to Cloud (R2)', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                        ],
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'playlist',
                    child: Row(
                      children: [
                        Icon(Icons.playlist_add_rounded, color: DynamicsTheme.textMuted, size: 20),
                        SizedBox(width: 10),
                        Text('Add to playlist', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'go_to_artist',
                    child: Row(
                      children: [
                        Icon(Icons.person_search_rounded, color: DynamicsTheme.textMuted, size: 20),
                        SizedBox(width: 10),
                        Text('Go to artist', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                      ],
                    ),
                  ),
                  if (onRemoveFromPlaylist != null)
                    const PopupMenuItem(
                      value: 'remove_from_playlist',
                      child: Row(
                        children: [
                          Icon(Icons.playlist_remove_rounded, color: DynamicsTheme.negativeRed, size: 20),
                          SizedBox(width: 10),
                          Text('Remove from playlist', style: TextStyle(color: DynamicsTheme.negativeRed, fontSize: 13)),
                        ],
                      ),
                    ),
                  PopupMenuItem(
                    value: 'info',
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, color: DynamicsTheme.textMuted, size: 18),
                        const SizedBox(width: 10),
                        Text('Plays: ${song.playCount}', style: const TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline_rounded, color: DynamicsTheme.negativeRed, size: 18),
                        SizedBox(width: 10),
                        Text('Remove from library', style: TextStyle(color: DynamicsTheme.negativeRed, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    final hasPlayer = onAddToQueue != null || Provider.of<PlayerProvider?>(context, listen: false) != null;
    if (!enableSwipeToQueue || !hasPlayer) {
      return tileContent;
    }

    return Dismissible(
      key: ValueKey('swipe_queue_${song.id}'),
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: 0.25},
      confirmDismiss: (_) async {
        HapticFeedback.mediumImpact();
        _triggerAddToQueue(context);
        return false;
      },
      background: Container(
        color: DynamicsTheme.spotifyGreen,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20.0),
        child: const Row(
          children: [
            Icon(Icons.queue_music_rounded, color: DynamicsTheme.nearBlack, size: 22),
            SizedBox(width: 8),
            Text(
              'Add to queue',
              style: TextStyle(
                color: DynamicsTheme.nearBlack,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      child: tileContent,
    );
  }
}
