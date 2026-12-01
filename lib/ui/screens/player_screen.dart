import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../../core/color_extractor.dart';
import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../widgets/add_to_playlist_sheet.dart';
import '../widgets/album_art_image.dart';
import '../widgets/equalizer_sheet.dart';
import '../widgets/sleep_timer_sheet.dart';
import 'artist_detail_screen.dart';
import 'lyrics_screen.dart';
import 'queue_screen.dart';

/// Full-screen Spotify-styled Now Playing player screen with adaptive backdrop,
/// swipeable artwork carousel, sleep timer, and artist navigation.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  /// Slides up the full-screen player route smoothly from the bottom edge.
  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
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

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  double? _dragValue;
  Color _backdropColor = DynamicsTheme.nearBlack;
  String? _lastColorSongId;
  PageController? _pageController;
  int _lastSyncedQueueIndex = -1;
  bool _isProgrammaticPageChange = false;

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  Future<void> _updateBackdropColor(Song song) async {
    if (_lastColorSongId == song.id) return;
    _lastColorSongId = song.id;

    final cached = AlbumColorExtractor.getCachedColor(song.id);
    if (cached != null) {
      if (mounted && cached != _backdropColor) {
        setState(() => _backdropColor = cached);
      }
      return;
    }

    final extracted = await AlbumColorExtractor.extractDominantColor(
      song.id,
      song.coverArtBytes,
    );
    if (mounted && _lastColorSongId == song.id && extracted != _backdropColor) {
      setState(() => _backdropColor = extracted);
    }
  }

  void _syncPageController(int targetIndex, int queueLength) {
    if (queueLength <= 0) return;
    final clampedIndex = targetIndex.clamp(0, queueLength - 1);

    if (_pageController == null) {
      _pageController = PageController(initialPage: clampedIndex);
      _lastSyncedQueueIndex = clampedIndex;
      return;
    }

    if (_lastSyncedQueueIndex != clampedIndex && _pageController!.hasClients) {
      _lastSyncedQueueIndex = clampedIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _pageController == null || !_pageController!.hasClients) return;
        if ((_pageController!.page?.round() ?? -1) == clampedIndex) return;
        _isProgrammaticPageChange = true;
        _pageController!
            .animateToPage(
              clampedIndex,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
            )
            .whenComplete(() => _isProgrammaticPageChange = false);
      });
    }
  }

  void _openArtist(BuildContext context, Song song) {
    final primaryArtist = LibraryProvider.extractArtistNames(song.artist).first;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ArtistDetailScreen(title: primaryArtist),
      ),
    );
  }

  void _showMoreOptionsSheet(BuildContext context, Song song, PlayerProvider player) {
    showModalBottomSheet(
      context: context,
      backgroundColor: DynamicsTheme.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: DynamicsTheme.borderGray,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add_rounded, color: DynamicsTheme.textBase),
                title: const Text('Add to playlist', style: TextStyle(color: DynamicsTheme.textBase)),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  AddToPlaylistSheet.show(context, song);
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_search_rounded, color: DynamicsTheme.textBase),
                title: const Text('Go to artist', style: TextStyle(color: DynamicsTheme.textBase)),
                subtitle: Text(
                  LibraryProvider.extractArtistNames(song.artist).first,
                  style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _openArtist(context, song);
                },
              ),
              if (song.album.trim().isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.album_rounded, color: DynamicsTheme.textBase),
                  title: const Text('Go to album', style: TextStyle(color: DynamicsTheme.textBase)),
                  subtitle: Text(
                    song.album,
                    style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ArtistDetailScreen(title: song.album, isAlbum: true),
                      ),
                    );
                  },
                ),
              ListTile(
                leading: Icon(
                  Icons.graphic_eq_rounded,
                  color: (player.eqEnabled || player.playbackSpeed != 1.0)
                      ? DynamicsTheme.spotifyGreen
                      : DynamicsTheme.textBase,
                ),
                title: const Text('Equalizer & Speed', style: TextStyle(color: DynamicsTheme.textBase)),
                subtitle: Text(
                  '${player.eqEnabled ? player.eqPreset : 'EQ Off'} • ${player.playbackSpeed}x',
                  style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  EqualizerSheet.show(context);
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.bedtime_outlined,
                  color: player.isSleepTimerActive ? DynamicsTheme.spotifyGreen : DynamicsTheme.textBase,
                ),
                title: const Text('Sleep timer', style: TextStyle(color: DynamicsTheme.textBase)),
                trailing: player.isSleepTimerActive
                    ? Text(
                        player.formattedSleepRemaining,
                        style: const TextStyle(
                          color: DynamicsTheme.spotifyGreen,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : null,
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  SleepTimerSheet.show(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final song = player.currentSong;

    if (song == null) {
      return const Scaffold(
        backgroundColor: DynamicsTheme.nearBlack,
        body: Center(
          child: Text(
            'No song currently playing',
            style: TextStyle(color: DynamicsTheme.textMuted),
          ),
        ),
      );
    }

    if (_lastColorSongId != song.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _updateBackdropColor(song));
    }

    final queue = player.queue;
    _syncPageController(player.currentIndex, queue.length);

    final screenWidth = MediaQuery.of(context).size.width;
    final artSize = (screenWidth * 0.82).clamp(240.0, 340.0);

    return Scaffold(
      backgroundColor: DynamicsTheme.nearBlack,
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _backdropColor,
              Color.lerp(_backdropColor, DynamicsTheme.nearBlack, 0.55) ?? DynamicsTheme.nearBlack,
              DynamicsTheme.nearBlack,
            ],
            stops: const [0.0, 0.48, 1.0],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
            child: Column(
              children: [
                // Top Bar (Dismiss Chevron, Source Label, Options)
                _buildTopBar(context, song, player),

                const Spacer(flex: 1),

                // Swipeable Album Art Carousel with Heavy Elevation Shadow
                SizedBox(
                  height: artSize,
                  child: queue.length > 1 && _pageController != null
                      ? PageView.builder(
                          controller: _pageController,
                          itemCount: queue.length,
                          onPageChanged: (newIndex) {
                            if (_isProgrammaticPageChange) return;
                            _lastSyncedQueueIndex = newIndex;
                            player.skipToQueueItem(newIndex);
                          },
                          itemBuilder: (context, index) {
                            final item = queue[index];
                            return Center(
                              child: AlbumArtImage(
                                bytes: item.coverArtBytes,
                                imageUrl: item.remoteCoverUrl,
                                size: artSize,
                                borderRadius: DynamicsTheme.radiusCard,
                                boxShadow: DynamicsTheme.heavyShadow,
                              ),
                            );
                          },
                        )
                      : Center(
                          child: AlbumArtImage(
                            bytes: song.coverArtBytes,
                            imageUrl: song.remoteCoverUrl,
                            size: artSize,
                            borderRadius: DynamicsTheme.radiusCard,
                            boxShadow: DynamicsTheme.heavyShadow,
                          ),
                        ),
                ),

                const Spacer(flex: 1),

                // Track Title, Artist & Favorite Toggle Row
                _buildTrackDetails(context, song, player),

                const SizedBox(height: 16),

                // Scrubber / Seekbar & Time Labels
                _buildScrubber(player),

                const SizedBox(height: 8),

                // Playback Controls Row (Shuffle, Prev, Play/Pause, Next, Repeat)
                _buildControlBar(player),

                const SizedBox(height: 16),

                // Bottom Actions Bar (Sleep Timer, Queue, Lyrics)
                _buildBottomActions(context, song, player),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, Song song, PlayerProvider player) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
          color: DynamicsTheme.textBase,
          splashRadius: 22,
          onPressed: () => Navigator.of(context).pop(),
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'PLAYING FROM ${player.contextTitle.toUpperCase()}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: DynamicsTheme.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                song.album.isNotEmpty ? song.album : 'Dynamics Offline',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: DynamicsTheme.textBase,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.more_vert_rounded, size: 22),
          color: DynamicsTheme.textBase,
          splashRadius: 22,
          onPressed: () => _showMoreOptionsSheet(context, song, player),
        ),
      ],
    );
  }

  Widget _buildTrackDetails(BuildContext context, Song song, PlayerProvider player) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: DynamicsTheme.textBase,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              GestureDetector(
                onTap: () => _openArtist(context, song),
                child: Text(
                  song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: DynamicsTheme.textMuted,
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(
            Icons.playlist_add_rounded,
            color: DynamicsTheme.textBase,
            size: 26,
          ),
          splashRadius: 24,
          onPressed: () => AddToPlaylistSheet.show(context, song),
        ),
        IconButton(
          icon: Icon(
            song.isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: song.isFavorite ? DynamicsTheme.spotifyGreen : DynamicsTheme.textBase,
            size: 26,
          ),
          splashRadius: 24,
          onPressed: () => player.toggleFavorite(),
        ),
      ],
    );
  }

  Widget _buildScrubber(PlayerProvider player) {
    final totalDurationMs = player.duration.inMilliseconds.toDouble();
    final currentPositionMs = player.position.inMilliseconds.toDouble();

    // Use drag value if user is scrubbing, otherwise current playback position
    final sliderValue = (_dragValue ?? currentPositionMs).clamp(0.0, totalDurationMs > 0 ? totalDurationMs : 1.0);

    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3.5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14.0),
            activeTrackColor: DynamicsTheme.textBase,
            inactiveTrackColor: DynamicsTheme.borderGray,
            thumbColor: DynamicsTheme.textBase,
            overlayColor: DynamicsTheme.textBase.withValues(alpha: 0.15),
          ),
          child: Slider(
            min: 0.0,
            max: totalDurationMs > 0 ? totalDurationMs : 1.0,
            value: sliderValue,
            onChanged: (value) {
              setState(() {
                _dragValue = value;
              });
            },
            onChangeEnd: (value) {
              player.seek(Duration(milliseconds: value.toInt()));
              setState(() {
                _dragValue = null;
              });
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                player.formattedPosition,
                style: const TextStyle(
                  color: DynamicsTheme.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                player.formattedDuration,
                style: const TextStyle(
                  color: DynamicsTheme.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildControlBar(PlayerProvider player) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Shuffle Button
        IconButton(
          icon: Icon(
            Icons.shuffle_rounded,
            color: player.isShuffle ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
            size: 24,
          ),
          splashRadius: 22,
          onPressed: () => player.toggleShuffle(),
        ),

        // Skip Previous
        IconButton(
          icon: const Icon(
            Icons.skip_previous_rounded,
            color: DynamicsTheme.textBase,
            size: 38,
          ),
          splashRadius: 26,
          onPressed: () => player.previous(),
        ),

        // Big Circular Play/Pause Button (50% radius, Spotify Green)
        GestureDetector(
          onTap: () => player.togglePlayPause(),
          child: Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: DynamicsTheme.spotifyGreen,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: (player.isBuffering && !player.isPlaying)
                  ? const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.6,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                      ),
                    )
                  : Icon(
                      player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: Colors.black,
                      size: 36,
                    ),
            ),
          ),
        ),

        // Skip Next
        IconButton(
          icon: const Icon(
            Icons.skip_next_rounded,
            color: DynamicsTheme.textBase,
            size: 38,
          ),
          splashRadius: 26,
          onPressed: () => player.next(),
        ),

        // Repeat Mode Button
        IconButton(
          icon: Icon(
            player.loopMode == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
            color: player.loopMode != LoopMode.off ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
            size: 24,
          ),
          splashRadius: 22,
          onPressed: () => player.toggleRepeat(),
        ),
      ],
    );
  }

  Widget _buildBottomActions(BuildContext context, Song song, PlayerProvider player) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        InkWell(
          borderRadius: DynamicsTheme.radiusCard,
          onTap: () => SleepTimerSheet.show(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: player.isSleepTimerActive
                  ? DynamicsTheme.spotifyGreen.withValues(alpha: 0.15)
                  : DynamicsTheme.midDark,
              borderRadius: DynamicsTheme.radiusBadge,
            ),
            child: Row(
              children: [
                Icon(
                  player.isSleepTimerActive ? Icons.bedtime_rounded : Icons.bedtime_outlined,
                  size: 14,
                  color: player.isSleepTimerActive ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  player.isSleepTimerActive ? player.formattedSleepRemaining.toUpperCase() : 'TIMER',
                  style: TextStyle(
                    color: player.isSleepTimerActive ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
        ),
        Row(
          children: [
            // Equalizer & Speed icon button
            InkWell(
              borderRadius: DynamicsTheme.radiusCard,
              onTap: () => EqualizerSheet.show(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: (player.eqEnabled || player.playbackSpeed != 1.0)
                      ? DynamicsTheme.spotifyGreen.withValues(alpha: 0.15)
                      : DynamicsTheme.midDark,
                  borderRadius: DynamicsTheme.radiusBadge,
                ),
                child: Icon(
                  Icons.tune_rounded,
                  size: 16,
                  color: (player.eqEnabled || player.playbackSpeed != 1.0)
                      ? DynamicsTheme.spotifyGreen
                      : DynamicsTheme.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Queue button
            InkWell(
              borderRadius: DynamicsTheme.radiusCard,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const QueueScreen(),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: DynamicsTheme.midDark,
                  borderRadius: DynamicsTheme.radiusBadge,
                ),
                child: const Row(
                  children: [
                    Icon(Icons.queue_music_rounded, size: 14, color: DynamicsTheme.spotifyGreen),
                    SizedBox(width: 6),
                    Text(
                      'QUEUE',
                      style: TextStyle(
                        color: DynamicsTheme.spotifyGreen,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Lyrics shortcut button (opens Stage 6 Karaoke view)
            InkWell(
              borderRadius: DynamicsTheme.radiusCard,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => LyricsScreen(song: song),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: DynamicsTheme.midDark,
                  borderRadius: DynamicsTheme.radiusBadge,
                ),
                child: const Row(
                  children: [
                    Icon(Icons.lyrics_outlined, size: 14, color: DynamicsTheme.spotifyGreen),
                    SizedBox(width: 6),
                    Text(
                      'LYRICS',
                      style: TextStyle(
                        color: DynamicsTheme.spotifyGreen,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
