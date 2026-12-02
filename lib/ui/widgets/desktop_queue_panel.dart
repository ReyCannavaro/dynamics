import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/player_provider.dart';
import 'album_art_image.dart';
import 'desktop_shell_scope.dart';

/// Right-hand Spotify Desktop companion panel displaying Queue (Now playing +
/// Next in queue + Next from context) and Recently played tracks, usable
/// simultaneously alongside Home, Playlist Detail, Track Detail, or Lyrics.
class DesktopQueuePanel extends StatefulWidget {
  final VoidCallback onClose;

  const DesktopQueuePanel({
    super.key,
    required this.onClose,
  });

  @override
  State<DesktopQueuePanel> createState() => _DesktopQueuePanelState();
}

class _DesktopQueuePanelState extends State<DesktopQueuePanel> {
  int _selectedTab = 0; // 0 = Queue, 1 = Recently played

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();

    return Container(
      width: 304,
      decoration: BoxDecoration(
        color: DynamicsTheme.nearBlack,
        borderRadius: DynamicsTheme.radiusCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Tabs: Queue | Recently played | Close
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _PanelTab(
                          label: 'Queue',
                          selected: _selectedTab == 0,
                          onTap: () => setState(() => _selectedTab = 0),
                        ),
                        const SizedBox(width: 16),
                        _PanelTab(
                          label: 'Recently played',
                          selected: _selectedTab == 1,
                          onTap: () => setState(() => _selectedTab = 1),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: 'Close queue panel',
                  child: IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    color: DynamicsTheme.textMuted,
                    splashRadius: 16,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                    onPressed: widget.onClose,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 0.6, color: DynamicsTheme.darkCard),

          Expanded(
            child: _selectedTab == 0
                ? _buildQueueTab(context, player)
                : _buildRecentlyPlayedTab(context, player),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueTab(BuildContext context, PlayerProvider player) {
    final current = player.currentSong;
    final userQueue = player.userQueue;
    final upcomingContext = player.upcomingContextQueue;

    if (current == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.queue_music_rounded, color: DynamicsTheme.textSubtle, size: 40),
              SizedBox(height: 12),
              Text(
                'Your queue is empty',
                style: TextStyle(
                  color: DynamicsTheme.textBase,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Pick any track or playlist to start playing.',
                textAlign: TextAlign.center,
                style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 12.5),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Text(
            'Now playing',
            style: TextStyle(
              color: DynamicsTheme.textBase,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _QueueTrackItem(
          song: current,
          isPlayingTrack: true,
          onTap: () => DesktopShellScope.maybeOf(context)?.openTrack(current),
        ),

        if (userQueue.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 16, 4, 4),
            child: Row(
              children: [
                const Text(
                  'Next in queue',
                  style: TextStyle(
                    color: DynamicsTheme.textBase,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => player.clearUserQueue(),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Clear',
                    style: TextStyle(
                      color: DynamicsTheme.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < userQueue.length; i++)
            _QueueTrackItem(
              song: userQueue[i],
              onTap: () => player.skipToQueueItem(player.currentIndex + 1 + i),
              onRemove: () => player.removeUpcoming(i),
            ),
        ],

        if (upcomingContext.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 16, 6, 4),
            child: Text(
              'Next from: ${player.contextTitle}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: DynamicsTheme.textBase,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (int i = 0; i < upcomingContext.take(40).length; i++)
            _QueueTrackItem(
              song: upcomingContext[i],
              onTap: () {
                final targetIdx = player.currentIndex + 1 + userQueue.length + i;
                player.skipToQueueItem(targetIdx);
              },
            ),
        ] else if (userQueue.isEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(6, 18, 6, 4),
            child: Text(
              'No upcoming tracks in this context.',
              style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 12.5),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRecentlyPlayedTab(BuildContext context, PlayerProvider player) {
    final recent = player.recentlyPlayed;
    if (recent.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history_rounded, color: DynamicsTheme.textSubtle, size: 40),
              SizedBox(height: 12),
              Text(
                'Nothing played yet',
                style: TextStyle(
                  color: DynamicsTheme.textBase,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Tracks you play during this session appear here.',
                textAlign: TextAlign.center,
                style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 12.5),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
      itemCount: recent.length,
      itemBuilder: (context, index) {
        final song = recent[index];
        final isCurrent = player.currentSong?.id == song.id;
        return _QueueTrackItem(
          song: song,
          isPlayingTrack: isCurrent,
          onTap: () {
            if (isCurrent) {
              DesktopShellScope.maybeOf(context)?.openTrack(song);
            } else {
              player.playSong(
                song,
                contextQueue: recent,
                contextTitle: 'Recently Played',
              );
            }
          },
        );
      },
    );
  }
}

class _PanelTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PanelTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: DynamicsTheme.radiusSmall,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: selected ? DynamicsTheme.textBase : DynamicsTheme.textMuted,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Container(
              height: 2.5,
              width: 32,
              decoration: BoxDecoration(
                color: selected ? DynamicsTheme.spotifyGreen : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QueueTrackItem extends StatelessWidget {
  final Song song;
  final bool isPlayingTrack;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  const _QueueTrackItem({
    required this.song,
    this.isPlayingTrack = false,
    required this.onTap,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: DynamicsTheme.radiusSmall,
      child: InkWell(
        borderRadius: DynamicsTheme.radiusSmall,
        hoverColor: DynamicsTheme.midDark,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              AlbumArtImage(
                bytes: song.coverArtBytes,
                imageUrl: song.remoteCoverUrl,
                size: 42,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(width: 10),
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
                        color: isPlayingTrack
                            ? DynamicsTheme.spotifyGreen
                            : DynamicsTheme.textBase,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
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
              if (onRemove != null)
                IconButton(
                  tooltip: 'Remove from queue',
                  icon: const Icon(Icons.close_rounded, size: 16),
                  color: DynamicsTheme.textMuted,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                  onPressed: onRemove,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
