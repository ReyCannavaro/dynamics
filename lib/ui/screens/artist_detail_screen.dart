import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../../core/color_extractor.dart';
import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../widgets/album_art_image.dart';
import '../widgets/desktop_media_hero.dart';
import '../widgets/desktop_track_table.dart';
import '../widgets/song_tile.dart';
import 'player_screen.dart';

/// Unified Spotify-styled detail view for browsing an Artist/Band or Album discography.
class ArtistDetailScreen extends StatefulWidget {
  final String title;
  final bool isAlbum;
  final bool embeddedDesktop;

  const ArtistDetailScreen({
    super.key,
    required this.title,
    this.isAlbum = false,
    this.embeddedDesktop = false,
  });

  @override
  State<ArtistDetailScreen> createState() => _ArtistDetailScreenState();
}

class _ArtistDetailScreenState extends State<ArtistDetailScreen> {
  Color _headerColor = DynamicsTheme.darkSurface;
  String? _resolvedArtSongId;

  Future<void> _resolveColor(Song? sampleSong) async {
    if (sampleSong == null || _resolvedArtSongId == sampleSong.id) return;
    _resolvedArtSongId = sampleSong.id;
    final extracted = await AlbumColorExtractor.extractDominantColor(
      sampleSong.id,
      sampleSong.coverArtBytes,
    );
    if (mounted && extracted != _headerColor) {
      setState(() => _headerColor = extracted);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final player = context.watch<PlayerProvider>();

    final List<Song> songs = widget.isAlbum
        ? library.getSongsByAlbum(widget.title)
        : library.getSongsByArtist(widget.title);

    final sampleWithArt = songs.cast<Song?>().firstWhere(
          (s) => s?.coverArtBytes != null && s!.coverArtBytes!.isNotEmpty,
          orElse: () => songs.isNotEmpty ? songs.first : null,
        );
    final Uint8List? heroBytes = sampleWithArt?.coverArtBytes;

    if (sampleWithArt != null && _resolvedArtSongId != sampleWithArt.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resolveColor(sampleWithArt));
    }

    final totalMs = songs.fold<int>(0, (sum, s) => sum + s.durationMs);
    final durationLabel = LibraryProvider.formatTotalRuntime(totalMs);
    final isContextPlaying = player.currentSong != null &&
        player.contextTitle == widget.title &&
        songs.any((s) => s.id == player.currentSong!.id);

    if (widget.embeddedDesktop) {
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: DesktopMediaHero(
              accentColor: _headerColor,
              typeLabel: widget.isAlbum ? 'Album' : 'Artist',
              title: widget.title,
              artwork: AlbumArtImage(
                bytes: heroBytes,
                imageUrl: sampleWithArt?.remoteCoverUrl,
                size: 184,
                borderRadius: widget.isAlbum
                    ? DynamicsTheme.radiusCard
                    : DynamicsTheme.radiusFullPill,
              ),
              subtitle: Text(
                '${songs.length} ${songs.length == 1 ? 'song' : 'songs'}${songs.isNotEmpty ? ' • $durationLabel' : ''}',
                style: const TextStyle(
                  color: DynamicsTheme.textMuted,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          if (songs.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 8, 28, 18),
                child: Row(
                  children: [
                    Tooltip(
                      message: isContextPlaying && player.isPlaying ? 'Pause' : 'Play',
                      child: Material(
                        color: DynamicsTheme.spotifyGreen,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () {
                            if (isContextPlaying && player.isPlaying) {
                              player.pause();
                            } else if (isContextPlaying && !player.isPlaying) {
                              player.play();
                            } else {
                              final queueToPlay = player.isShuffle
                                  ? (List<Song>.from(songs)..shuffle(Random()))
                                  : songs;
                              player.playQueue(
                                queueToPlay,
                                initialIndex: 0,
                                contextTitle: widget.title,
                              );
                            }
                          },
                          child: SizedBox(
                            width: 52,
                            height: 52,
                            child: Icon(
                              isContextPlaying && player.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.black,
                              size: 32,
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
                  ],
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: DesktopTrackTable(
              songs: songs,
              contextTitle: widget.title,
              showAlbumColumn: !widget.isAlbum,
              emptyTitle: 'No tracks found',
              emptySubtitle: 'No tracks matched "${widget.title}" in your library.',
              onDelete: (s) => library.deleteSong(s.id),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 36)),
        ],
      );
    }

    return Scaffold(
      backgroundColor: DynamicsTheme.nearBlack,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 270,
            pinned: true,
            backgroundColor: _headerColor,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded, color: DynamicsTheme.textBase),
              onPressed: () => Navigator.of(context).pop(),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [_headerColor, DynamicsTheme.nearBlack],
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Hero(
                      tag: '${widget.isAlbum ? 'album' : 'artist'}_${widget.title}',
                      child: AlbumArtImage(
                        bytes: heroBytes,
                        size: 148,
                        borderRadius: widget.isAlbum
                            ? DynamicsTheme.radiusCard
                            : DynamicsTheme.radiusFullPill,
                        boxShadow: DynamicsTheme.heavyShadow,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),

          // Title, Stats & Controls Header
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${widget.isAlbum ? 'Album' : 'Artist'} • ${songs.length} ${songs.length == 1 ? 'song' : 'songs'}${songs.isNotEmpty ? ' • $durationLabel' : ''}',
                    style: const TextStyle(
                      color: DynamicsTheme.textMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (songs.isNotEmpty)
                    Row(
                      children: [
                        // Shuffle Toggle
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

                        // Repeat Toggle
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

                        // Big Spotify Green Play/Pause Circle
                        GestureDetector(
                          onTap: () {
                            if (isContextPlaying && player.isPlaying) {
                              player.pause();
                            } else if (isContextPlaying && !player.isPlaying) {
                              player.play();
                            } else {
                              final queueToPlay = player.isShuffle
                                  ? (List<Song>.from(songs)..shuffle(Random()))
                                  : songs;
                              player.playQueue(
                                queueToPlay,
                                initialIndex: 0,
                                contextTitle: widget.title,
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
                              isContextPlaying && player.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: DynamicsTheme.nearBlack,
                              size: 34,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),

          if (songs.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  'No tracks found',
                  style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 15),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final song = songs[index];
                  final isCurrent = player.currentSong?.id == song.id;

                  return SongTile(
                    song: song,
                    isCurrent: isCurrent,
                    isPlaying: player.isPlaying,
                    onTap: () {
                      if (isCurrent) {
                        PlayerScreen.open(context);
                      } else {
                        player.playSong(song, contextQueue: songs, contextTitle: widget.title);
                      }
                    },
                    onToggleFavorite: () => library.toggleFavorite(song.id),
                    onDelete: () => library.deleteSong(song.id),
                  );
                },
                childCount: songs.length,
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 80)),
        ],
      ),
    );
  }
}
