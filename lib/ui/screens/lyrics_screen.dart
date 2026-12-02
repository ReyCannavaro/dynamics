import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/color_extractor.dart';
import '../../core/theme.dart';
import '../../models/lyric_line.dart';
import '../../models/song.dart';
import '../../providers/player_provider.dart';
import '../../services/lyrics_service.dart';

/// Real-time karaoke synchronized lyrics screen with auto-scroll and tap-to-seek
class LyricsScreen extends StatefulWidget {
  final Song song;
  final bool embeddedDesktop;
  final VoidCallback? onCloseEmbedded;

  const LyricsScreen({
    super.key,
    required this.song,
    this.embeddedDesktop = false,
    this.onCloseEmbedded,
  });

  @override
  State<LyricsScreen> createState() => _LyricsScreenState();
}

class _LyricsScreenState extends State<LyricsScreen> {
  final LyricsService _lyricsService = LyricsService.instance;
  final ScrollController _scrollController = ScrollController();

  late Song _activeSong;
  List<LyricLine> _lyrics = [];
  bool _isLoading = true;
  int _lastActiveIndex = -1;
  Color _backdropColor = DynamicsTheme.nearBlack;

  @override
  void initState() {
    super.initState();
    _activeSong = widget.song;
    _backdropColor = AlbumColorExtractor.getCachedColor(_activeSong.id) ?? DynamicsTheme.nearBlack;
    _resolveBackdropColor();
    _fetchLyrics();
  }

  Future<void> _resolveBackdropColor() async {
    final targetSong = _activeSong;
    final extracted = await AlbumColorExtractor.extractDominantColor(
      targetSong.id,
      targetSong.coverArtBytes,
    );
    if (mounted && targetSong.id == _activeSong.id && extracted != _backdropColor) {
      setState(() => _backdropColor = extracted);
    }
  }

  @override
  void didUpdateWidget(covariant LyricsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id && widget.song.id != _activeSong.id) {
      _activeSong = widget.song;
      _lastActiveIndex = -1;
      _backdropColor = AlbumColorExtractor.getCachedColor(_activeSong.id) ??
          DynamicsTheme.nearBlack;
      _resolveBackdropColor();
      _fetchLyrics();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchLyrics({bool forceRefresh = false}) async {
    final targetSong = _activeSong;
    setState(() => _isLoading = true);

    final playerDurationMs = context.read<PlayerProvider>().duration.inMilliseconds;
    final raw = await _lyricsService.getLyrics(
      targetSong,
      fallbackDurationMs: playerDurationMs,
      forceRefresh: forceRefresh,
    );

    if (mounted && targetSong.id == _activeSong.id) {
      setState(() {
        _lyrics = raw != null ? _lyricsService.parseLrc(raw) : [];
        _isLoading = false;
      });
    }
  }

  void _scrollToActiveLine(int activeIndex) {
    if (!_scrollController.hasClients || activeIndex < 0 || _lyrics.isEmpty) return;

    // Approximate line height ~58px. Center active line vertically.
    final screenHeight = MediaQuery.of(context).size.height;
    final targetOffset = (activeIndex * 58.0) - (screenHeight * 0.35);
    final maxScroll = _scrollController.position.maxScrollExtent;
    final clampedOffset = targetOffset.clamp(0.0, maxScroll);

    _scrollController.animateTo(
      clampedOffset,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final currentPlayerSong = player.currentSong;
    if (currentPlayerSong != null && currentPlayerSong.id != _activeSong.id) {
      _activeSong = currentPlayerSong;
      _lastActiveIndex = -1;
      _backdropColor = AlbumColorExtractor.getCachedColor(_activeSong.id) ??
          DynamicsTheme.nearBlack;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _resolveBackdropColor();
        _fetchLyrics();
      });
    }
    final activeIndex = _lyricsService.getActiveLyricIndex(_lyrics, player.position);

    // Auto-scroll when active lyric line advances
    if (activeIndex != _lastActiveIndex && activeIndex >= 0) {
      _lastActiveIndex = activeIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToActiveLine(activeIndex);
      });
    }

    final content = AnimatedContainer(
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
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: SafeArea(
        top: !widget.embeddedDesktop,
        bottom: !widget.embeddedDesktop,
        child: Column(
          children: [
            if (!widget.embeddedDesktop)
              _buildTopBar(context)
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 16, 20, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_activeSong.title}  •  ${_activeSong.artist}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (widget.onCloseEmbedded != null)
                      IconButton(
                        tooltip: 'Close lyrics view',
                        icon: const Icon(Icons.close_rounded, size: 20),
                        color: DynamicsTheme.textMuted,
                        onPressed: widget.onCloseEmbedded,
                      ),
                  ],
                ),
              ),

            // Lyrics List or Empty/Loading State
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(DynamicsTheme.spotifyGreen),
                      ),
                    )
                  : _lyrics.isEmpty
                      ? _buildEmptyLyricsState()
                      : _buildLyricsList(player, activeIndex),
            ),

            if (!widget.embeddedDesktop) _buildBottomControls(player),
          ],
        ),
      ),
    );

    if (widget.embeddedDesktop) {
      return content;
    }

    return Scaffold(
      backgroundColor: DynamicsTheme.nearBlack,
      body: content,
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
            color: DynamicsTheme.textBase,
            onPressed: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _activeSong.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: DynamicsTheme.textBase,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  _activeSong.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: DynamicsTheme.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: DynamicsTheme.darkSurface,
              borderRadius: DynamicsTheme.radiusBadge,
              border: Border.all(color: DynamicsTheme.borderGray, width: 0.5),
            ),
            child: const Row(
              children: [
                Icon(Icons.mic_rounded, size: 12, color: DynamicsTheme.spotifyGreen),
                SizedBox(width: 4),
                Text(
                  'KARAOKE',
                  style: TextStyle(
                    color: DynamicsTheme.spotifyGreen,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLyricsList(PlayerProvider player, int activeIndex) {
    final horizontalPad = widget.embeddedDesktop ? 56.0 : 24.0;
    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsets.symmetric(horizontal: horizontalPad, vertical: 36.0),
      itemCount: _lyrics.length,
      itemBuilder: (context, index) {
        final line = _lyrics[index];
        final isActive = index == activeIndex;
        final isPast = index < activeIndex;

        Color textColor;
        double fontSize;
        FontWeight fontWeight;

        if (isActive) {
          textColor = DynamicsTheme.textBase;
          fontSize = widget.embeddedDesktop ? 28.0 : 22.0;
          fontWeight = FontWeight.w800;
        } else if (isPast) {
          textColor = Colors.white.withValues(alpha: 0.72);
          fontSize = widget.embeddedDesktop ? 22.0 : 17.0;
          fontWeight = FontWeight.w600;
        } else {
          textColor = Colors.white.withValues(alpha: 0.42);
          fontSize = widget.embeddedDesktop ? 22.0 : 17.0;
          fontWeight = FontWeight.w600;
        }

        return MouseRegion(
          cursor: line.timestamp > Duration.zero
              ? SystemMouseCursors.click
              : MouseCursor.defer,
          child: GestureDetector(
            onTap: () {
              // Instant seek to tapped lyric line
              if (line.timestamp > Duration.zero) {
                player.seek(line.timestamp);
              }
            },
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: widget.embeddedDesktop ? 14.0 : 12.0,
              ),
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                style: TextStyle(
                  color: textColor,
                  fontSize: fontSize,
                  fontWeight: fontWeight,
                  height: 1.35,
                  letterSpacing: -0.3,
                ),
                child: Text(
                  line.text.isNotEmpty ? line.text : '♪',
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyLyricsState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: DynamicsTheme.darkSurface,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lyrics_outlined,
                size: 32,
                color: DynamicsTheme.textMuted,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'No Lyrics Available',
              style: TextStyle(
                color: DynamicsTheme.textBase,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'We could not find synchronized lyrics for this song on LRCLIB. Once lyrics are fetched online, they are saved permanently for offline playback.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: DynamicsTheme.textMuted,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            TextButton.icon(
              onPressed: () => _fetchLyrics(forceRefresh: true),
              icon: const Icon(Icons.refresh_rounded, color: DynamicsTheme.spotifyGreen, size: 18),
              label: const Text(
                'RETRY SEARCH',
                style: TextStyle(
                  color: DynamicsTheme.spotifyGreen,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomControls(PlayerProvider player) {
    final maxMs = player.duration.inMilliseconds > 0
        ? player.duration.inMilliseconds.toDouble()
        : 1.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(20.0, 8.0, 20.0, 14.0),
      decoration: const BoxDecoration(
        color: DynamicsTheme.darkSurface,
        border: Border(top: BorderSide(color: DynamicsTheme.darkCard, width: 0.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                player.formattedPosition,
                style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 11),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2.5,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4.5),
                    activeTrackColor: DynamicsTheme.spotifyGreen,
                    inactiveTrackColor: DynamicsTheme.borderGray,
                    thumbColor: DynamicsTheme.textBase,
                  ),
                  child: Slider(
                    min: 0.0,
                    max: maxMs,
                    value: player.position.inMilliseconds.toDouble().clamp(0.0, maxMs),
                    onChanged: (val) => player.seek(Duration(milliseconds: val.toInt())),
                  ),
                ),
              ),
              Text(
                player.formattedDuration,
                style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous Track',
                icon: const Icon(
                  Icons.skip_previous_rounded,
                  color: DynamicsTheme.textBase,
                  size: 32,
                ),
                splashRadius: 24,
                onPressed: () => player.previous(),
              ),
              const SizedBox(width: 22),
              GestureDetector(
                onTap: () => player.togglePlayPause(),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(
                    color: DynamicsTheme.spotifyGreen,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: (player.isBuffering && !player.isPlaying)
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                            ),
                          )
                        : Icon(
                            player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            color: Colors.black,
                            size: 26,
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 22),
              IconButton(
                tooltip: 'Next Track',
                icon: const Icon(
                  Icons.skip_next_rounded,
                  color: DynamicsTheme.textBase,
                  size: 32,
                ),
                splashRadius: 24,
                onPressed: () => player.next(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
