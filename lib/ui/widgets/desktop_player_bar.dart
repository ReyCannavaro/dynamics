import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/player_provider.dart';
import 'album_art_image.dart';

/// Full-width bottom playback bar modeled after Spotify Desktop.
class DesktopPlayerBar extends StatelessWidget {
  final PlayerProvider player;
  final bool isTrackDetailActive;
  final bool isLyricsOpen;
  final bool isQueueOpen;
  final VoidCallback onOpenTrackDetail;
  final VoidCallback onToggleLyrics;
  final VoidCallback onToggleQueue;
  final VoidCallback onOpenFullPlayer;

  const DesktopPlayerBar({
    super.key,
    required this.player,
    this.isTrackDetailActive = false,
    this.isLyricsOpen = false,
    this.isQueueOpen = false,
    required this.onOpenTrackDetail,
    required this.onToggleLyrics,
    required this.onToggleQueue,
    required this.onOpenFullPlayer,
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
      height: 86,
      color: Colors.black,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          // Left: Current Track Art, Title, Artist (click opens Track Detail), Favorite
          Expanded(
            flex: 3,
            child: hasSong
                ? Row(
                    children: [
                      Tooltip(
                        message: 'View track details',
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: onOpenTrackDetail,
                            child: AlbumArtImage(
                              bytes: song.coverArtBytes,
                              imageUrl: song.remoteCoverUrl,
                              size: 56,
                              borderRadius: DynamicsTheme.radiusSmall,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: onOpenTrackDetail,
                          borderRadius: DynamicsTheme.radiusSmall,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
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
                                    fontSize: 13.5,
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
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: song.isFavorite
                            ? 'Remove from Liked Songs'
                            : 'Save to Liked Songs',
                        icon: Icon(
                          song.isFavorite
                              ? Icons.check_circle_rounded
                              : Icons.add_circle_outline_rounded,
                          color: song.isFavorite
                              ? DynamicsTheme.spotifyGreen
                              : DynamicsTheme.textMuted,
                          size: 19,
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
                        color: player.isShuffle
                            ? DynamicsTheme.spotifyGreen
                            : DynamicsTheme.textMuted,
                        size: 18,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                      onPressed: hasSong ? () => player.toggleShuffle() : null,
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Previous',
                      icon: const Icon(Icons.skip_previous_rounded, size: 24),
                      color: hasSong ? DynamicsTheme.textBase : DynamicsTheme.textSubtle,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                      onPressed: hasSong ? () => player.previous() : null,
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: player.isPlaying ? 'Pause' : 'Play',
                      child: Material(
                        color: hasSong ? Colors.white : DynamicsTheme.midDark,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: hasSong ? () => player.togglePlayPause() : null,
                          child: SizedBox(
                            width: 34,
                            height: 34,
                            child: Center(
                              child: (player.isBuffering && !player.isPlaying)
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(Colors.black),
                                      ),
                                    )
                                  : Icon(
                                      player.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      color: hasSong
                                          ? Colors.black
                                          : DynamicsTheme.textSubtle,
                                      size: 21,
                                    ),
                            ),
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
                      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                      onPressed: hasSong ? () => player.next() : null,
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Repeat',
                      icon: Icon(
                        player.loopMode == LoopMode.one
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded,
                        color: player.loopMode != LoopMode.off
                            ? DynamicsTheme.spotifyGreen
                            : DynamicsTheme.textMuted,
                        size: 18,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                      onPressed: hasSong ? () => player.toggleRepeat() : null,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                SizedBox(
                  height: 22,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 40,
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
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4.5),
                            overlayShape: const RoundSliderOverlayShape(overlayRadius: 9),
                            activeTrackColor: Colors.white,
                            inactiveTrackColor: DynamicsTheme.darkCard,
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
                        width: 40,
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

          // Right: Now Playing View, Split Lyrics Toggle, Queue Toggle, Volume, Fullscreen
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _ToggleIconButton(
                  tooltip: 'Now playing track view',
                  icon: Icons.smart_display_outlined,
                  active: isTrackDetailActive,
                  enabled: hasSong,
                  onPressed: onOpenTrackDetail,
                ),
                _ToggleIconButton(
                  tooltip: 'Lyrics',
                  icon: Icons.mic_none_rounded,
                  active: isLyricsOpen,
                  enabled: hasSong,
                  onPressed: onToggleLyrics,
                ),
                _ToggleIconButton(
                  tooltip: 'Queue',
                  icon: Icons.queue_music_rounded,
                  active: isQueueOpen,
                  enabled: true,
                  onPressed: onToggleQueue,
                ),
                IconButton(
                  tooltip: player.volume > 0 ? 'Mute' : 'Unmute',
                  icon: Icon(_volumeIcon(player.volume), size: 19),
                  color: DynamicsTheme.textMuted,
                  splashRadius: 16,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                  onPressed: () => player.toggleMute(),
                ),
                SizedBox(
                  width: 96,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4.5),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 9),
                      activeTrackColor: DynamicsTheme.textBase,
                      inactiveTrackColor: DynamicsTheme.darkCard,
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
                  tooltip: 'Full screen player',
                  icon: const Icon(Icons.open_in_full_rounded, size: 16),
                  color: hasSong ? DynamicsTheme.textMuted : DynamicsTheme.textSubtle,
                  splashRadius: 16,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 32, height: 32),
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

class _ToggleIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final bool active;
  final bool enabled;
  final VoidCallback onPressed;

  const _ToggleIconButton({
    required this.tooltip,
    required this.icon,
    required this.active,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(icon, size: 19),
            color: !enabled
                ? DynamicsTheme.textSubtle
                : (active ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted),
            splashRadius: 16,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 30),
            onPressed: enabled ? onPressed : null,
          ),
          Container(
            width: 4,
            height: 4,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? DynamicsTheme.spotifyGreen : Colors.transparent,
            ),
          ),
        ],
      ),
    );
  }
}
