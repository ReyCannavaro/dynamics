import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/color_extractor.dart';
import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import 'add_to_playlist_sheet.dart';
import 'album_art_image.dart';
import 'desktop_media_hero.dart';
import 'desktop_shell_scope.dart';
import 'desktop_track_table.dart';

/// Spotify Desktop Track/Single detail view rendered inside the center workspace
/// when clicking the current track in the bottom player bar or picking a track.
class DesktopTrackDetailView extends StatefulWidget {
  final Song initialSong;

  const DesktopTrackDetailView({
    super.key,
    required this.initialSong,
  });

  @override
  State<DesktopTrackDetailView> createState() => _DesktopTrackDetailViewState();
}

class _DesktopTrackDetailViewState extends State<DesktopTrackDetailView> {
  Color _heroColor = DynamicsTheme.darkSurface;
  String? _resolvedSongId;

  @override
  void initState() {
    super.initState();
    _resolveHeroColor(widget.initialSong);
  }

  @override
  void didUpdateWidget(covariant DesktopTrackDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSong.id != widget.initialSong.id) {
      _resolveHeroColor(widget.initialSong);
    }
  }

  Future<void> _resolveHeroColor(Song song) async {
    if (_resolvedSongId == song.id) return;
    _resolvedSongId = song.id;
    final cached = AlbumColorExtractor.getCachedColor(song.id);
    if (cached != null && mounted) {
      setState(() => _heroColor = cached);
      return;
    }
    final extracted = await AlbumColorExtractor.extractDominantColor(
      song.id,
      song.coverArtBytes,
    );
    if (mounted && _resolvedSongId == song.id) {
      setState(() => _heroColor = extracted);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final player = context.watch<PlayerProvider>();
    final desktop = DesktopShellScope.maybeOf(context);

    final liveSong = library.allSongs.cast<Song?>().firstWhere(
          (s) => s?.id == widget.initialSong.id,
          orElse: () => widget.initialSong,
        ) ??
        widget.initialSong;

    final primaryArtist = LibraryProvider.extractArtistNames(liveSong.artist).first;
    final artistSongs = library
        .getSongsByArtist(primaryArtist)
        .where((s) => s.id != liveSong.id)
        .toList();
    final isCurrentPlaying = player.currentSong?.id == liveSong.id && player.isPlaying;
    final isCurrent = player.currentSong?.id == liveSong.id;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: DesktopMediaHero(
            accentColor: _heroColor,
            typeLabel: liveSong.album != 'Unknown Album' ? 'Single / Track' : 'Track',
            title: liveSong.title,
            artwork: AlbumArtImage(
              bytes: liveSong.coverArtBytes,
              imageUrl: liveSong.remoteCoverUrl,
              size: 184,
              borderRadius: DynamicsTheme.radiusCard,
            ),
            subtitle: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                InkWell(
                  onTap: desktop != null ? () => desktop.openArtist(primaryArtist) : null,
                  child: Text(
                    liveSong.artist,
                    style: const TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Text('•', style: TextStyle(color: DynamicsTheme.textMuted)),
                InkWell(
                  onTap: desktop != null && liveSong.album != 'Unknown Album'
                      ? () => desktop.openAlbum(liveSong.album)
                      : null,
                  child: Text(
                    liveSong.album,
                    style: const TextStyle(
                      color: DynamicsTheme.textMuted,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                const Text('•', style: TextStyle(color: DynamicsTheme.textMuted)),
                Text(
                  liveSong.formattedDuration,
                  style: const TextStyle(
                    color: DynamicsTheme.textMuted,
                    fontSize: 13.5,
                  ),
                ),
                const Text('•', style: TextStyle(color: DynamicsTheme.textMuted)),
                Text(
                  liveSong.isDownloadedLocally || !liveSong.isCloudTrack
                      ? 'Available Offline'
                      : 'Cloud Stream',
                  style: TextStyle(
                    color: liveSong.isDownloadedLocally || !liveSong.isCloudTrack
                        ? DynamicsTheme.spotifyGreen
                        : DynamicsTheme.textMuted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),

        // Action Bar
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 8, 28, 18),
            child: Row(
              children: [
                Tooltip(
                  message: isCurrentPlaying ? 'Pause' : 'Play track',
                  child: Material(
                    color: DynamicsTheme.spotifyGreen,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        if (isCurrent) {
                          player.togglePlayPause();
                        } else {
                          player.playSong(
                            liveSong,
                            contextQueue: [liveSong, ...artistSongs],
                            contextTitle: liveSong.title,
                          );
                        }
                      },
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: Icon(
                          isCurrentPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.black,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                IconButton(
                  tooltip: liveSong.isFavorite
                      ? 'Remove from Liked Songs'
                      : 'Save to Liked Songs',
                  icon: Icon(
                    liveSong.isFavorite
                        ? Icons.check_circle_rounded
                        : Icons.add_circle_outline_rounded,
                    size: 28,
                  ),
                  color: liveSong.isFavorite
                      ? DynamicsTheme.spotifyGreen
                      : DynamicsTheme.textMuted,
                  onPressed: () => library.toggleFavorite(liveSong.id),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    if (!isCurrent) {
                      player.playSong(liveSong, contextTitle: liveSong.title);
                    }
                    desktop?.toggleLyrics();
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: DynamicsTheme.textBase,
                    side: const BorderSide(color: DynamicsTheme.borderGray),
                    shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                  icon: const Icon(Icons.lyrics_outlined, size: 18, color: DynamicsTheme.spotifyGreen),
                  label: const Text(
                    'Lyrics & Queue',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => AddToPlaylistSheet.show(context, liveSong),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: DynamicsTheme.textBase,
                    side: const BorderSide(color: DynamicsTheme.borderGray),
                    shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                  icon: const Icon(Icons.playlist_add_rounded, size: 18),
                  label: const Text(
                    'Add to playlist',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Single Track Table
        SliverToBoxAdapter(
          child: DesktopTrackTable(
            songs: [liveSong],
            contextTitle: liveSong.title,
            showAlbumColumn: false,
            onDelete: (s) => library.deleteSong(s.id),
          ),
        ),

        if (artistSongs.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 28, 28, 10),
              child: Row(
                children: [
                  Text(
                    'More by $primaryArtist',
                    style: const TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: desktop != null ? () => desktop.openArtist(primaryArtist) : null,
                    child: const Text(
                      'See discography',
                      style: TextStyle(
                        color: DynamicsTheme.textMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: DesktopTrackTable(
              songs: artistSongs,
              contextTitle: primaryArtist,
              showAlbumColumn: true,
              onDelete: (s) => library.deleteSong(s.id),
            ),
          ),
        ],

        const SliverToBoxAdapter(child: SizedBox(height: 36)),
      ],
    );
  }
}
