import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../providers/player_provider.dart';
import '../widgets/album_art_image.dart';

/// Screen displaying the currently playing track, prioritized user queue, and upcoming playlist tracks
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DynamicsTheme.nearBlack,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: Navigator.of(context).canPop()
            ? IconButton(
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 30,
                  color: DynamicsTheme.textBase,
                ),
                onPressed: () => Navigator.of(context).pop(),
              )
            : null,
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
          final userQueue = player.userQueue;
          final upcomingContext = player.upcomingContextQueue;

          if (currentSong == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: const BoxDecoration(
                        color: DynamicsTheme.darkSurface,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.queue_music_rounded,
                        color: DynamicsTheme.textSubtle,
                        size: 56,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Your Queue is Empty',
                      style: TextStyle(
                        color: DynamicsTheme.textBase,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Play a playlist or track from Library or Search to view and organize upcoming playback here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: DynamicsTheme.textMuted,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return CustomScrollView(
            slivers: [
              // ==========================================
              // 1. NOW PLAYING SECTION
              // ==========================================
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                          Text(
                            'Playing from: ${player.contextTitle}',
                            style: const TextStyle(
                              color: DynamicsTheme.textSubtle,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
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
                                  imageUrl: currentSong.remoteCoverUrl,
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
                      ),
                    ],
                  ),
                ),
              ),

              // ==========================================
              // 2. NEXT IN QUEUE (PRIORITIZED USER QUEUE)
              // ==========================================
              if (userQueue.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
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
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: DynamicsTheme.spotifyGreen.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: DynamicsTheme.spotifyGreen.withValues(alpha: 0.4),
                                  width: 0.5,
                                ),
                              ),
                              child: const Text(
                                'PRIORITY',
                                style: TextStyle(
                                  color: DynamicsTheme.spotifyGreen,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '(${userQueue.length})',
                              style: const TextStyle(
                                color: DynamicsTheme.spotifyGreen,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            TextButton(
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(50, 30),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => player.clearUserQueue(),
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
                        const SizedBox(height: 2),
                        Text(
                          'Plays first before resuming ${player.contextTitle}.',
                          style: const TextStyle(
                            color: DynamicsTheme.textSubtle,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                SliverReorderableList(
                  itemCount: userQueue.length,
                  onReorderItem: (oldIndex, newIndex) {
                    player.reorderUpcoming(oldIndex, newIndex);
                  },
                  itemBuilder: (context, index) {
                    final song = userQueue[index];
                    final targetQueueIndex = player.currentIndex + 1 + index;

                    return Material(
                      key: ValueKey('user_queue_${song.id}_$index'),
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
                                imageUrl: song.remoteCoverUrl,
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
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: DynamicsTheme.textMuted,
                                ),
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
              ],

              // ==========================================
              // 3. NEXT FROM CONTEXT PLAYLIST SECTION
              // ==========================================
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.playlist_play_rounded,
                        color: DynamicsTheme.textMuted,
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'NEXT FROM: ${player.contextTitle.toUpperCase()}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: DynamicsTheme.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      if (upcomingContext.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text(
                          '(${upcomingContext.length})',
                          style: const TextStyle(
                            color: DynamicsTheme.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              if (upcomingContext.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                      decoration: BoxDecoration(
                        color: DynamicsTheme.darkSurface.withValues(alpha: 0.5),
                        borderRadius: DynamicsTheme.radiusCard,
                        border: Border.all(color: DynamicsTheme.divider, width: 0.5),
                      ),
                      child: Text(
                        'End of ${player.contextTitle}. Playback will pause or repeat depending on loop mode.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: DynamicsTheme.textSubtle,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final song = upcomingContext[index];
                      final targetQueueIndex = player.currentIndex + 1 + userQueue.length + index;

                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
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
                                imageUrl: song.remoteCoverUrl,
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
                          trailing: PopupMenuButton<String>(
                            icon: const Icon(
                              Icons.more_vert_rounded,
                              color: DynamicsTheme.textMuted,
                              size: 20,
                            ),
                            color: DynamicsTheme.darkCard,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            onSelected: (value) {
                              if (value == 'play_next') {
                                player.playNext(song);
                              } else if (value == 'add_to_queue') {
                                player.addToQueue(song);
                              }
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 'play_next',
                                child: Row(
                                  children: [
                                    Icon(Icons.playlist_play_rounded, color: DynamicsTheme.textBase, size: 20),
                                    SizedBox(width: 12),
                                    Text('Play next', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                                  ],
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'add_to_queue',
                                child: Row(
                                  children: [
                                    Icon(Icons.queue_music_rounded, color: DynamicsTheme.textBase, size: 20),
                                    SizedBox(width: 12),
                                    Text('Add to queue', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          onTap: () => player.skipToQueueItem(targetQueueIndex),
                        ),
                      );
                    },
                    childCount: upcomingContext.length,
                  ),
                ),

              // Bottom padding for MiniPlayer
              const SliverToBoxAdapter(
                child: SizedBox(height: 100),
              ),
            ],
          );
        },
      ),
    );
  }
}
