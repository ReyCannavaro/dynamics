import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import 'add_to_playlist_sheet.dart';
import 'album_art_image.dart';
import 'desktop_shell_scope.dart';

/// Desktop-native track table (# | Title | Album | Plays | Duration) modeled
/// cleanly after Spotify Desktop's multi-column list view.
class DesktopTrackTable extends StatelessWidget {
  final List<Song> songs;
  final String contextTitle;
  final bool showAlbumColumn;
  final ValueChanged<Song>? onSongTap;
  final ValueChanged<Song>? onRemoveFromPlaylist;
  final ValueChanged<Song>? onDelete;
  final String emptyTitle;
  final String emptySubtitle;

  const DesktopTrackTable({
    super.key,
    required this.songs,
    required this.contextTitle,
    this.showAlbumColumn = true,
    this.onSongTap,
    this.onRemoveFromPlaylist,
    this.onDelete,
    this.emptyTitle = 'No songs yet',
    this.emptySubtitle = 'Add tracks to see them listed here.',
  });

  @override
  Widget build(BuildContext context) {
    if (songs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.music_note_rounded, color: DynamicsTheme.textSubtle, size: 42),
            const SizedBox(height: 12),
            Text(
              emptyTitle,
              style: const TextStyle(
                color: DynamicsTheme.textBase,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              emptySubtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 13),
            ),
          ],
        ),
      );
    }

    final player = context.watch<PlayerProvider>();
    final library = context.watch<LibraryProvider>();
    final desktop = DesktopShellScope.maybeOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final showAlbum = showAlbumColumn && constraints.maxWidth >= 560;
        final showPlays = constraints.maxWidth >= 460;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Table Header Row
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 4, 28, 8),
              child: Row(
                children: [
                  const SizedBox(
                    width: 34,
                    child: Text(
                      '#',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: DynamicsTheme.textMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    flex: 5,
                    child: Text(
                      'Title',
                      style: TextStyle(
                        color: DynamicsTheme.textMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (showAlbum)
                    const Expanded(
                      flex: 3,
                      child: Padding(
                        padding: EdgeInsets.only(left: 12),
                        child: Text(
                          'Album',
                          style: TextStyle(
                            color: DynamicsTheme.textMuted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  if (showPlays)
                    const SizedBox(
                      width: 68,
                      child: Text(
                        'Plays',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: DynamicsTheme.textMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(
                    width: 148,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: EdgeInsets.only(right: 36),
                        child: Icon(
                          Icons.access_time_rounded,
                          color: DynamicsTheme.textMuted,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Divider(height: 1, thickness: 0.6, color: DynamicsTheme.darkCard),
            ),
            const SizedBox(height: 6),

            // Table Rows
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: songs.length,
              itemBuilder: (context, index) {
                final song = songs[index];
                final isCurrent = player.currentSong?.id == song.id;

                return _DesktopTrackRow(
                  index: index,
                  song: song,
                  isCurrent: isCurrent,
                  isPlaying: player.isPlaying,
                  showAlbum: showAlbum,
                  showPlays: showPlays,
                  downloadProgress: library.downloadProgressFor(song.id),
                  onPlayTap: () {
                    if (onSongTap != null) {
                      onSongTap!(song);
                    } else if (isCurrent) {
                      player.togglePlayPause();
                    } else {
                      player.playSong(
                        song,
                        contextQueue: songs,
                        contextTitle: contextTitle,
                      );
                    }
                  },
                  onOpenTrack: desktop != null ? () => desktop.openTrack(song) : null,
                  onOpenArtist: desktop != null
                      ? () {
                          final primary = LibraryProvider.extractArtistNames(song.artist).first;
                          desktop.openArtist(primary);
                        }
                      : null,
                  onToggleFavorite: () => library.toggleFavorite(song.id),
                  onPlayNext: () {
                    player.playNext(song);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Playing next: "${song.title}"'),
                        backgroundColor: DynamicsTheme.darkSurface,
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  },
                  onAddToQueue: () {
                    player.addToQueue(song);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Added to queue: "${song.title}"'),
                        backgroundColor: DynamicsTheme.darkSurface,
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  },
                  onAddToPlaylist: () => AddToPlaylistSheet.show(context, song),
                  onDownloadOffline: song.isStreamOnly
                      ? () => library.downloadCloudSong(song)
                      : null,
                  onRemoveOffline: (song.isCloudTrack && song.isDownloadedLocally)
                      ? () => library.removeOfflineCopy(song)
                      : null,
                  onRemoveFromPlaylist: onRemoveFromPlaylist != null
                      ? () => onRemoveFromPlaylist!(song)
                      : null,
                  onDelete: onDelete != null ? () => onDelete!(song) : null,
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _DesktopTrackRow extends StatefulWidget {
  final int index;
  final Song song;
  final bool isCurrent;
  final bool isPlaying;
  final bool showAlbum;
  final bool showPlays;
  final double? downloadProgress;
  final VoidCallback onPlayTap;
  final VoidCallback? onOpenTrack;
  final VoidCallback? onOpenArtist;
  final VoidCallback onToggleFavorite;
  final VoidCallback onPlayNext;
  final VoidCallback onAddToQueue;
  final VoidCallback onAddToPlaylist;
  final VoidCallback? onDownloadOffline;
  final VoidCallback? onRemoveOffline;
  final VoidCallback? onRemoveFromPlaylist;
  final VoidCallback? onDelete;

  const _DesktopTrackRow({
    required this.index,
    required this.song,
    required this.isCurrent,
    required this.isPlaying,
    required this.showAlbum,
    required this.showPlays,
    required this.downloadProgress,
    required this.onPlayTap,
    required this.onOpenTrack,
    required this.onOpenArtist,
    required this.onToggleFavorite,
    required this.onPlayNext,
    required this.onAddToQueue,
    required this.onAddToPlaylist,
    required this.onDownloadOffline,
    required this.onRemoveOffline,
    required this.onRemoveFromPlaylist,
    required this.onDelete,
  });

  @override
  State<_DesktopTrackRow> createState() => _DesktopTrackRowState();
}

class _DesktopTrackRowState extends State<_DesktopTrackRow> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final titleColor =
        widget.isCurrent ? DynamicsTheme.spotifyGreen : DynamicsTheme.textBase;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 1),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: Material(
          color: _isHovered ? DynamicsTheme.midDark : Colors.transparent,
          borderRadius: DynamicsTheme.radiusSmall,
          child: InkWell(
            borderRadius: DynamicsTheme.radiusSmall,
            onTap: widget.onPlayTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                children: [
                  // # Index or Play/Pause Hover Icon
                  SizedBox(
                    width: 34,
                    child: Center(
                      child: _isHovered
                          ? Icon(
                              widget.isCurrent && widget.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: DynamicsTheme.textBase,
                              size: 19,
                            )
                          : widget.isCurrent
                              ? Icon(
                                  widget.isPlaying
                                      ? Icons.graphic_eq_rounded
                                      : Icons.pause_rounded,
                                  color: DynamicsTheme.spotifyGreen,
                                  size: 18,
                                )
                              : Text(
                                  '${widget.index + 1}',
                                  style: const TextStyle(
                                    color: DynamicsTheme.textMuted,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Cover + Title + Artist
                  Expanded(
                    flex: 5,
                    child: Row(
                      children: [
                        AlbumArtImage(
                          bytes: song.coverArtBytes,
                          imageUrl: song.remoteCoverUrl,
                          size: 40,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: widget.onOpenTrack ?? widget.onPlayTap,
                                child: Text(
                                  song.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: titleColor,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  if (song.isStreamOnly) ...[
                                    const Icon(
                                      Icons.cloud_outlined,
                                      size: 12,
                                      color: DynamicsTheme.textMuted,
                                    ),
                                    const SizedBox(width: 4),
                                  ] else if (song.isCloudTrack &&
                                      song.isDownloadedLocally) ...[
                                    const Icon(
                                      Icons.offline_pin_rounded,
                                      size: 12,
                                      color: DynamicsTheme.spotifyGreen,
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Expanded(
                                    child: InkWell(
                                      onTap: widget.onOpenArtist,
                                      child: Text(
                                        song.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: DynamicsTheme.textMuted,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Album Column
                  if (widget.showAlbum)
                    Expanded(
                      flex: 3,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Text(
                          song.album,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: DynamicsTheme.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),

                  // Real Play Count
                  if (widget.showPlays)
                    SizedBox(
                      width: 68,
                      child: Text(
                        '${song.playCount}',
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: DynamicsTheme.textMuted,
                          fontSize: 13,
                        ),
                      ),
                    ),

                  // Right Utilities: Offline Status + Favorite + Duration + Menu
                  SizedBox(
                    width: 148,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (widget.downloadProgress != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                value: widget.downloadProgress! > 0
                                    ? widget.downloadProgress
                                    : null,
                                strokeWidth: 2,
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  DynamicsTheme.spotifyGreen,
                                ),
                              ),
                            ),
                          )
                        else if (widget.onDownloadOffline != null)
                          IconButton(
                            tooltip: 'Download for offline',
                            icon: const Icon(
                              Icons.download_for_offline_outlined,
                              size: 18,
                            ),
                            color: DynamicsTheme.textMuted,
                            padding: EdgeInsets.zero,
                            constraints:
                                const BoxConstraints.tightFor(width: 28, height: 28),
                            onPressed: widget.onDownloadOffline,
                          ),
                        IconButton(
                          tooltip: song.isFavorite
                              ? 'Remove from Liked Songs'
                              : 'Save to Liked Songs',
                          icon: Icon(
                            song.isFavorite
                                ? Icons.check_circle_rounded
                                : Icons.add_circle_outline_rounded,
                            size: 18,
                          ),
                          color: song.isFavorite
                              ? DynamicsTheme.spotifyGreen
                              : (_isHovered
                                  ? DynamicsTheme.textBase
                                  : DynamicsTheme.textMuted),
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints.tightFor(width: 28, height: 28),
                          onPressed: widget.onToggleFavorite,
                        ),
                        SizedBox(
                          width: 44,
                          child: Text(
                            song.formattedDuration,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              color: DynamicsTheme.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'More track options',
                          icon: const Icon(
                            Icons.more_horiz_rounded,
                            color: DynamicsTheme.textMuted,
                            size: 18,
                          ),
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints.tightFor(width: 30, height: 28),
                          color: DynamicsTheme.darkSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: DynamicsTheme.radiusCard,
                          ),
                          onSelected: (value) {
                            if (value == 'track') {
                              widget.onOpenTrack?.call();
                            } else if (value == 'play_next') {
                              widget.onPlayNext();
                            } else if (value == 'queue') {
                              widget.onAddToQueue();
                            } else if (value == 'artist') {
                              widget.onOpenArtist?.call();
                            } else if (value == 'playlist') {
                              widget.onAddToPlaylist();
                            } else if (value == 'download') {
                              widget.onDownloadOffline?.call();
                            } else if (value == 'remove_offline') {
                              widget.onRemoveOffline?.call();
                            } else if (value == 'remove_playlist') {
                              widget.onRemoveFromPlaylist?.call();
                            } else if (value == 'delete') {
                              widget.onDelete?.call();
                            }
                          },
                          itemBuilder: (ctx) => [
                            if (widget.onOpenTrack != null)
                              const PopupMenuItem(
                                value: 'track',
                                child: Text(
                                  'View track details',
                                  style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
                                ),
                              ),
                            const PopupMenuItem(
                              value: 'play_next',
                              child: Text(
                                'Play next',
                                style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'queue',
                              child: Text(
                                'Add to queue',
                                style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'playlist',
                              child: Text(
                                'Add to playlist',
                                style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
                              ),
                            ),
                            if (widget.onOpenArtist != null)
                              const PopupMenuItem(
                                value: 'artist',
                                child: Text(
                                  'Go to artist',
                                  style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
                                ),
                              ),
                            if (widget.onDownloadOffline != null)
                              const PopupMenuItem(
                                value: 'download',
                                child: Text(
                                  'Download for offline',
                                  style: TextStyle(color: DynamicsTheme.spotifyGreen, fontSize: 13),
                                ),
                              ),
                            if (widget.onRemoveOffline != null)
                              const PopupMenuItem(
                                value: 'remove_offline',
                                child: Text(
                                  'Remove offline copy',
                                  style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 13),
                                ),
                              ),
                            if (widget.onRemoveFromPlaylist != null)
                              const PopupMenuItem(
                                value: 'remove_playlist',
                                child: Text(
                                  'Remove from playlist',
                                  style: TextStyle(color: DynamicsTheme.negativeRed, fontSize: 13),
                                ),
                              ),
                            if (widget.onDelete != null)
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  'Delete track',
                                  style: TextStyle(color: DynamicsTheme.negativeRed, fontSize: 13),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
