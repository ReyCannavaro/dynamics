import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../providers/player_provider.dart';
import '../widgets/album_art_image.dart';

/// Full screen displaying the currently playing track and the editable, reorderable upcoming queue
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DynamicsTheme.nearBlack,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30, color: DynamicsTheme.textBase),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Play Queue',
          style: TextStyle(
            color: DynamicsTheme.textBase,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
      ),
      body: Consumer<PlayerProvider>(
        builder: (context, player, _) {
          final currentSong = player.currentSong;
          final upcoming = player.upcomingQueue;

          return CustomScrollView(
            slivers: [
              // Now Playing Section
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'NOW PLAYING',
                        style: TextStyle(
                          color: DynamicsTheme.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (currentSong != null)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: DynamicsTheme.darkSurface,
                            borderRadius: DynamicsTheme.radiusCard,
                            border: Border.all(color: DynamicsTheme.borderGray, width: 0.5),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: AlbumArtImage(
                                    bytes: currentSong.coverArtBytes,
                                    size: 48,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      currentSong.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: DynamicsTheme.spotifyGreen,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      currentSong.artist,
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
                              const SizedBox(width: 8),
                              Icon(
                                player.isPlaying ? Icons.volume_up_rounded : Icons.pause_rounded,
                                color: DynamicsTheme.spotifyGreen,
                                size: 22,
                              ),
                            ],
                          ),
                        )
                      else
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'No song currently playing',
                            style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 13),
                          ),
                        ),
                      const SizedBox(height: 24),

                      // Next Up Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'NEXT IN QUEUE',
                                style: TextStyle(
                                  color: DynamicsTheme.textMuted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              if (upcoming.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '(${upcoming.length})',
                                  style: const TextStyle(
                                    color: DynamicsTheme.spotifyGreen,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (upcoming.isNotEmpty)
                            TextButton(
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(50, 30),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => player.clearUpcomingQueue(),
                              child: const Text(
                                'Clear',
                                style: TextStyle(
                                  color: DynamicsTheme.negativeRed,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Upcoming Queue List
              if (upcoming.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 36),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.playlist_play_rounded,
                            color: DynamicsTheme.textSubtle,
                            size: 48,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Your queue is empty',
                            style: TextStyle(
                              color: DynamicsTheme.textBase,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Tap the three dots ⋮ on any song and choose "Play Next" or "Add to Queue".',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: DynamicsTheme.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverReorderableList(
                  itemCount: upcoming.length,
                  onReorderItem: (oldIndex, newIndex) {
                    player.reorderUpcoming(oldIndex, newIndex);
                  },
                  itemBuilder: (context, index) {
                    final song = upcoming[index];
                    final targetQueueIndex = player.currentIndex + 1 + index;

                    return Material(
                      key: ValueKey('queue_${song.id}_$index'),
                      color: Colors.transparent,
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        decoration: BoxDecoration(
                          color: DynamicsTheme.darkSurface,
                          borderRadius: DynamicsTheme.radiusCard,
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: AlbumArtImage(
                                bytes: song.coverArtBytes,
                                size: 40,
                              ),
                            ),
                          ),
                          title: Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: DynamicsTheme.textBase,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            '${song.artist} • ${song.formattedDuration}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: DynamicsTheme.textMuted,
                              fontSize: 12,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18, color: DynamicsTheme.textMuted),
                                splashRadius: 18,
                                onPressed: () => player.removeUpcoming(index),
                              ),
                              ReorderableDragStartListener(
                                index: index,
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                                  child: Icon(
                                    Icons.drag_handle_rounded,
                                    color: DynamicsTheme.textMuted,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          onTap: () => player.skipToQueueItem(targetQueueIndex),
                        ),
                      ),
                    );
                  },
                ),

              // Extra padding at bottom
              const SliverToBoxAdapter(
                child: SizedBox(height: 80),
              ),
            ],
          );
        },
      ),
    );
  }
}
