import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/player_provider.dart';
import '../screens/lyrics_screen.dart';
import 'album_art_image.dart';

/// Full-width bottom playback bar modeled after Spotify Desktop for wide/Windows viewports.
class DesktopPlayerBar extends StatelessWidget {
  final PlayerProvider player;
  final VoidCallback onOpenFullPlayer;
  final VoidCallback onOpenQueue;

  const DesktopPlayerBar({
    super.key,
    required this.player,
    required this.onOpenFullPlayer,
    required this.onOpenQueue,
  });

  IconData _volumeIcon(double volume) {
    if (volume <= 0.0) return Icons.volume_off_rounded;
    if (volume < 0.5) return Icons.volume_down_rounded;
    return Icons.volume_up_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final Song? song = player.currentSong;
    final hasSong = song != null;
    final maxMs = player.duration.inMilliseconds > 0
        ? player.duration.inMilliseconds.toDouble()
        : 1.0;
    final posMs = player.position.inMilliseconds.toDouble().clamp(0.0, maxMs);

    return Container(
      height: 92,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: const BoxDecoration(
        color: DynamicsTheme.darkSurface,
        border: Border(
          top: BorderSide(color: DynamicsTheme.darkCard, width: 1),
        ),
      ),
      child: Row(
        children: [
          // Left: Current Track Art, Title, Artist, Favorite
          Expanded(
            flex: 3,
            child: hasSong
                ? Row(
                    children: [
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: onOpenFullPlayer,
                          child: AlbumArtImage(
                            bytes: song.coverArtBytes,
                            imageUrl: song.remoteCoverUrl,
                            size: 56,
                            borderRadius: DynamicsTheme.radiusSmall,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: onOpenFullPlayer,
                          borderRadius: DynamicsTheme.radiusSmall,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: DynamicsTheme.textBase,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                song.artist,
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
                      ),
                      IconButton(
                        tooltip: song.isFavorite ? 'Remove from Liked Songs' : 'Save to Liked Songs',
                        icon: Icon(
                          song.isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          color: song.isFavorite ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                          size: 20,
                        ),
                        onPressed: () => player.toggleFavorite(),
                      ),
                    ],
                  )
                : const Row(
                    children: [
                      Icon(Icons.music_note_rounded, color: DynamicsTheme.textSubtle, size: 22),
                      SizedBox(width: 10),
                      Text(
                        'Select a track to play',
                        style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 13),
                      ),
                    ],
                  ),
          ),

          // Center: Playback Transport + Interactive Scrubber
          Expanded(
            flex: 4,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Shuffle',
                      icon: Icon(
                        Icons.shuffle_rounded,
                        color: player.isShuffle ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                        size: 19,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                      onPressed: hasSong ? () => player.toggleShuffle() : null,
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Previous',
                      icon: const Icon(Icons.skip_previous_rounded, size: 24),
                      color: hasSong ? DynamicsTheme.textBase : DynamicsTheme.textSubtle,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                      onPressed: hasSong ? () => player.previous() : null,
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: hasSong ? () => player.togglePlayPause() : null,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: hasSong ? DynamicsTheme.spotifyGreen : DynamicsTheme.midDark,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: (player.isBuffering && !player.isPlaying)
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                                  ),
                                )
                              : Icon(
                                  player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  color: hasSong ? Colors.black : DynamicsTheme.textSubtle,
                                  size: 22,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Next',
                      icon: const Icon(Icons.skip_next_rounded, size: 24),
                      color: hasSong ? DynamicsTheme.textBase : DynamicsTheme.textSubtle,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                      onPressed: hasSong ? () => player.next() : null,
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Repeat',
                      icon: Icon(
                        player.loopMode == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                        color: player.loopMode != LoopMode.off ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                        size: 19,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                      onPressed: hasSong ? () => player.toggleRepeat() : null,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 24,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 42,
                        child: Text(
                          player.formattedPosition,
                          textAlign: TextAlign.right,
                          style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 11),
                        ),
                      ),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                            overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                            activeTrackColor: DynamicsTheme.spotifyGreen,
                            inactiveTrackColor: DynamicsTheme.midDark,
                            thumbColor: DynamicsTheme.textBase,
                          ),
                          child: Slider(
                            min: 0.0,
                            max: maxMs,
                            value: hasSong ? posMs : 0.0,
                            onChanged: hasSong
                                ? (val) => player.seek(Duration(milliseconds: val.toInt()))
                                : null,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 42,
                        child: Text(
                          player.formattedDuration,
                          style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Right: Lyrics, Queue, and Volume Control
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Lyrics',
                  icon: const Icon(Icons.lyrics_outlined, size: 20),
                  color: hasSong ? DynamicsTheme.textMuted : DynamicsTheme.textSubtle,
                  onPressed: hasSong
                      ? () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => LyricsScreen(song: song),
                            ),
                          );
                        }
                      : null,
                ),
                IconButton(
                  tooltip: 'Queue',
                  icon: const Icon(Icons.queue_music_rounded, size: 20),
                  color: DynamicsTheme.textMuted,
                  onPressed: onOpenQueue,
                ),
                IconButton(
                  tooltip: player.volume > 0 ? 'Mute' : 'Unmute',
                  icon: Icon(_volumeIcon(player.volume), size: 20),
                  color: DynamicsTheme.textMuted,
                  onPressed: () => player.toggleMute(),
                ),
                SizedBox(
                  width: 100,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                      activeTrackColor: DynamicsTheme.spotifyGreen,
                      inactiveTrackColor: DynamicsTheme.midDark,
                      thumbColor: DynamicsTheme.textBase,
                    ),
                    child: Slider(
                      min: 0.0,
                      max: 1.0,
                      value: player.volume,
                      onChanged: (v) => player.setVolume(v),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Open Full Player',
                  icon: const Icon(Icons.open_in_full_rounded, size: 17),
                  color: hasSong ? DynamicsTheme.textMuted : DynamicsTheme.textSubtle,
                  onPressed: hasSong ? onOpenFullPlayer : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
