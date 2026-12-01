import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/backup_service.dart';
import '../../services/storage_service.dart';
import '../widgets/album_art_image.dart';
import '../widgets/equalizer_sheet.dart';
import '../widgets/pill_button.dart';
import '../widgets/wrapped_share_card.dart';
import 'player_screen.dart';
import 'playlist_detail_screen.dart';

/// Personalized Offline User Profile and Dynamics Wrapped Statistics Screen
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  void _openFullPlayer(BuildContext context) {
    Navigator.of(context).push(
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

  void _showAvatarOptions(BuildContext context, ProfileProvider profileProvider) {
    showModalBottomSheet(
      context: context,
      backgroundColor: DynamicsTheme.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: DynamicsTheme.borderGray,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Profile Picture',
                style: TextStyle(
                  color: DynamicsTheme.textBase,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: DynamicsTheme.spotifyGreen),
                title: const Text('Choose from Gallery', style: TextStyle(color: DynamicsTheme.textBase, fontWeight: FontWeight.w600)),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await profileProvider.pickAndSetAvatar();
                },
              ),
              if (profileProvider.avatarPath != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: DynamicsTheme.negativeRed),
                  title: const Text('Remove Photo', style: TextStyle(color: DynamicsTheme.negativeRed, fontWeight: FontWeight.w600)),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await profileProvider.removeAvatar();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditProfileDialog(BuildContext context, ProfileProvider profileProvider) {
    final nameController = TextEditingController(text: profileProvider.displayName);
    final bioController = TextEditingController(text: profileProvider.bio);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DynamicsTheme.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: DynamicsTheme.radiusCard,
        ),
        title: const Text(
          'Edit Profile',
          style: TextStyle(
            color: DynamicsTheme.textBase,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Display Name',
              style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: nameController,
              style: const TextStyle(color: DynamicsTheme.textBase, fontSize: 14),
              cursorColor: DynamicsTheme.spotifyGreen,
              decoration: InputDecoration(
                filled: true,
                fillColor: DynamicsTheme.midDark,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: DynamicsTheme.radiusSmall,
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Bio / Tagline',
              style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: bioController,
              style: const TextStyle(color: DynamicsTheme.textBase, fontSize: 14),
              cursorColor: DynamicsTheme.spotifyGreen,
              decoration: InputDecoration(
                filled: true,
                fillColor: DynamicsTheme.midDark,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: DynamicsTheme.radiusSmall,
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('CANCEL', style: TextStyle(color: DynamicsTheme.textMuted)),
          ),
          PillButton(
            label: 'Save',
            variant: PillButtonVariant.primary,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            onTap: () {
              profileProvider.updateProfile(
                displayName: nameController.text,
                bio: bioController.text,
              );
              Navigator.of(ctx).pop();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileProvider = context.watch<ProfileProvider>();
    final playerProvider = context.watch<PlayerProvider>();
    final playlistProvider = context.watch<PlaylistProvider?>();
    final library = context.watch<LibraryProvider?>();

    return Scaffold(
      backgroundColor: DynamicsTheme.nearBlack,
      body: SafeArea(
        child: RefreshIndicator(
          color: DynamicsTheme.spotifyGreen,
          backgroundColor: DynamicsTheme.darkSurface,
          onRefresh: () async => profileProvider.refresh(),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
            children: [
              // User Header Section
              Row(
                children: [
                  GestureDetector(
                    onTap: () => _showAvatarOptions(context, profileProvider),
                    child: Stack(
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            color: DynamicsTheme.midDark,
                            shape: BoxShape.circle,
                            border: Border.all(color: DynamicsTheme.spotifyGreen, width: 2.0),
                          ),
                          child: ClipOval(
                            child: (profileProvider.avatarPath != null && File(profileProvider.avatarPath!).existsSync())
                                ? Image.file(
                                    File(profileProvider.avatarPath!),
                                    width: 80,
                                    height: 80,
                                    fit: BoxFit.cover,
                                  )
                                : const Center(
                                    child: Icon(
                                      Icons.person_rounded,
                                      size: 44,
                                      color: DynamicsTheme.spotifyGreen,
                                    ),
                                  ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: const BoxDecoration(
                              color: DynamicsTheme.spotifyGreen,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.camera_alt_rounded,
                              size: 14,
                              color: DynamicsTheme.nearBlack,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profileProvider.displayName,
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
                        Text(
                          profileProvider.bio,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: DynamicsTheme.textMuted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 10),
                        PillButton(
                          label: 'Edit Profile',
                          variant: PillButtonVariant.dark,
                          fontSize: 11,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          onTap: () => _showEditProfileDialog(context, profileProvider),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),

              // "Dynamics Wrapped" Section Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, color: DynamicsTheme.spotifyGreen, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'DYNAMICS WRAPPED',
                        style: TextStyle(
                          color: DynamicsTheme.spotifyGreen,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ],
                  ),
                  PillButton(
                    label: 'Share Wrapped',
                    icon: Icons.share_rounded,
                    variant: PillButtonVariant.dark,
                    fontSize: 10.5,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    onTap: () {
                      WrappedShareDialog.show(
                        context,
                        WrappedShareCard(
                          displayName: profileProvider.displayName,
                          avatarPath: profileProvider.avatarPath,
                          listeningTime: profileProvider.formattedListeningTime,
                          totalSongs: profileProvider.totalSongs,
                          topTracks: profileProvider.topTracks,
                          allSongs: library?.songs ?? const [],
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Statistics Row (Cards)
              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      title: 'LISTENING TIME',
                      value: profileProvider.formattedListeningTime,
                      icon: Icons.timer_outlined,
                      subtitle: 'Local playback duration',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      title: 'TOTAL TRACKS',
                      value: '${profileProvider.totalSongs}',
                      icon: Icons.library_music_outlined,
                      subtitle: 'In offline library',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      title: 'FAVORITES',
                      value: '${profileProvider.totalFavorites}',
                      icon: Icons.favorite_rounded,
                      subtitle: 'Liked songs',
                      iconColor: DynamicsTheme.spotifyGreen,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      title: 'EXPERIENCE',
                      value: '100% Ad-Free',
                      icon: Icons.verified_rounded,
                      subtitle: 'Offline & private',
                      iconColor: DynamicsTheme.spotifyGreen,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Audio & Equalizer Quick Entry
              Builder(
                builder: (ctx) {
                  final player = ctx.watch<PlayerProvider?>();
                  if (player == null) return const SizedBox.shrink();
                  return InkWell(
                    borderRadius: DynamicsTheme.radiusCard,
                    onTap: () => EqualizerSheet.show(ctx),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: DynamicsTheme.darkSurface,
                        borderRadius: DynamicsTheme.radiusCard,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.graphic_eq_rounded,
                            color: player.eqEnabled ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                            size: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Audio, Equalizer & Crossfade',
                                  style: TextStyle(
                                    color: DynamicsTheme.textBase,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${player.eqEnabled ? player.eqPreset : 'EQ Off'} • ${player.playbackSpeed}x • Crossfade ${player.crossfadeSeconds == 0 ? 'Off' : '${player.crossfadeSeconds}s'}',
                                  style: const TextStyle(
                                    color: DynamicsTheme.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: DynamicsTheme.textMuted),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),

              // Cloud Library (Cloudflare R2 + D1) Quick Card
              Builder(
                builder: (ctx) {
                  final library = ctx.watch<LibraryProvider?>();
                  if (library == null) return const SizedBox.shrink();
                  final storage = StorageService.instance;
                  final hasUploadKey =
                      storage.isInitialized && storage.getCloudUploadKey().isNotEmpty;

                  return InkWell(
                    borderRadius: DynamicsTheme.radiusCard,
                    onTap: () async {
                      final keyCtrl = TextEditingController(
                        text: storage.isInitialized ? storage.getCloudUploadKey() : '',
                      );
                      await showDialog(
                        context: ctx,
                        builder: (dCtx) => AlertDialog(
                          backgroundColor: DynamicsTheme.darkSurface,
                          shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
                          title: const Text(
                            'Cloudflare R2 Settings',
                            style: TextStyle(color: DynamicsTheme.textBase, fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tracks in Cloud: ${library.cloudTracksCount} • Local/Offline: ${library.offlineTracksCount}',
                                style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: keyCtrl,
                                obscureText: true,
                                style: const TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
                                cursorColor: DynamicsTheme.spotifyGreen,
                                decoration: const InputDecoration(
                                  labelText: 'Upload Key (Optional for streaming)',
                                  labelStyle: TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
                                  hintText: 'dyn_...',
                                  hintStyle: TextStyle(color: DynamicsTheme.textSubtle),
                                ),
                              ),
                            ],
                          ),
                          actions: [
                            TextButton(
                              onPressed: () {
                                Navigator.of(dCtx).pop();
                                library.syncCloudLibrary(silent: false);
                              },
                              child: const Text('Sync Now', style: TextStyle(color: DynamicsTheme.spotifyGreen)),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: DynamicsTheme.spotifyGreen,
                                foregroundColor: DynamicsTheme.nearBlack,
                                shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
                              ),
                              onPressed: () async {
                                if (storage.isInitialized) {
                                  await storage.setCloudUploadKey(keyCtrl.text.trim());
                                }
                                if (dCtx.mounted) Navigator.of(dCtx).pop();
                              },
                              child: const Text('Save Key', style: TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: DynamicsTheme.darkSurface,
                        borderRadius: DynamicsTheme.radiusCard,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.cloud_done_rounded,
                            color: library.cloudTracksCount > 0 || hasUploadKey
                                ? DynamicsTheme.spotifyGreen
                                : DynamicsTheme.textMuted,
                            size: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Dynamics Cloud (R2 + D1)',
                                  style: TextStyle(
                                    color: DynamicsTheme.textBase,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${library.cloudTracksCount} cloud • ${library.offlineTracksCount} offline • ${hasUploadKey ? 'Upload Key Set' : 'Stream & Download Ready'}',
                                  style: const TextStyle(
                                    color: DynamicsTheme.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: DynamicsTheme.textMuted),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),

              // Top 5 Most Played Tracks
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Top Played Tracks',
                    style: TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (profileProvider.topTracks.isNotEmpty)
                    const Text(
                      'Tap to play',
                      style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
                    ),
                ],
              ),
              const SizedBox(height: 14),

              if (profileProvider.topTracks.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20.0),
                  decoration: BoxDecoration(
                    color: DynamicsTheme.darkSurface,
                    borderRadius: DynamicsTheme.radiusCard,
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.insights_rounded, color: DynamicsTheme.textMuted, size: 24),
                      SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          'Play your songs for at least 30 seconds to unlock your Top Played Tracks ranking!',
                          style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 13, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...List.generate(profileProvider.topTracks.length, (index) {
                  final song = profileProvider.topTracks[index];
                  final isCurrent = playerProvider.currentSong?.id == song.id;

                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        if (isCurrent) {
                          _openFullPlayer(context);
                        } else {
                          playerProvider.playSong(song, contextQueue: profileProvider.topTracks, contextTitle: 'Top Tracks');
                        }
                      },
                      borderRadius: DynamicsTheme.radiusCard,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text(
                                '#${index + 1}',
                                style: const TextStyle(
                                  color: DynamicsTheme.spotifyGreen,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    song.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: isCurrent ? DynamicsTheme.spotifyGreen : DynamicsTheme.textBase,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    song.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: DynamicsTheme.midDark,
                                borderRadius: DynamicsTheme.radiusBadge,
                              ),
                              child: Text(
                                '${song.playCount} ${song.playCount == 1 ? 'play' : 'plays'}',
                                style: const TextStyle(
                                  color: DynamicsTheme.spotifyGreen,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),

              const SizedBox(height: 32),

              // "MY PLAYLISTS" Section Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.queue_music_rounded, color: DynamicsTheme.spotifyGreen, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'MY PLAYLISTS',
                        style: TextStyle(
                          color: DynamicsTheme.textBase,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                  if (playlistProvider != null && playlistProvider.playlists.isNotEmpty)
                    Text(
                      '${playlistProvider.playlists.length} ${playlistProvider.playlists.length == 1 ? 'playlist' : 'playlists'}',
                      style: const TextStyle(
                        color: DynamicsTheme.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Playlists Content
              if ((playlistProvider == null || playlistProvider.playlists.isEmpty) && profileProvider.totalFavorites == 0)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
                  decoration: BoxDecoration(
                    color: DynamicsTheme.darkSurface,
                    borderRadius: DynamicsTheme.radiusCard,
                  ),
                  child: const Center(
                    child: Column(
                      children: [
                        Icon(Icons.queue_music_rounded, color: DynamicsTheme.textMuted, size: 36),
                        SizedBox(height: 10),
                        Text(
                          'No Playlists Yet',
                          style: TextStyle(
                            color: DynamicsTheme.textBase,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Create custom offline playlists or like songs to see them here.',
                          style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                // Pinned Liked Songs Card
                if (profileProvider.totalFavorites > 0)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8.0),
                    decoration: BoxDecoration(
                      color: DynamicsTheme.darkSurface,
                      borderRadius: DynamicsTheme.radiusCard,
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF450AF5), Color(0xFF8E8EE5)],
                            ),
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.favorite_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                      title: const Text(
                        'Liked Songs',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: DynamicsTheme.textBase,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        'Playlist • ${profileProvider.totalFavorites} ${profileProvider.totalFavorites == 1 ? 'song' : 'songs'}',
                        style: const TextStyle(
                          color: DynamicsTheme.textMuted,
                          fontSize: 12,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: DynamicsTheme.textMuted,
                        size: 20,
                      ),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const PlaylistDetailScreen(
                              playlistId: DynamicsConstants.likedSongsPlaylistId,
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                if (playlistProvider != null)
                  ...playlistProvider.playlists.map((playlist) {
                    // Find first song with cover art in this playlist
                    Song? firstSongWithArt;
                    if (library != null) {
                      final songMap = {for (final s in library.songs) s.id: s};
                      for (final songId in playlist.songIds) {
                        final s = songMap[songId];
                        if (s != null && s.coverArtBytes != null && s.coverArtBytes!.isNotEmpty) {
                          firstSongWithArt = s;
                          break;
                        }
                      }
                    }

                    final hasCustomCover = playlist.coverPath != null && File(playlist.coverPath!).existsSync();

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8.0),
                      decoration: BoxDecoration(
                        color: DynamicsTheme.darkSurface,
                        borderRadius: DynamicsTheme.radiusCard,
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: hasCustomCover
                                ? Image.file(
                                    File(playlist.coverPath!),
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                  )
                                : firstSongWithArt != null
                                    ? AlbumArtImage(bytes: firstSongWithArt.coverArtBytes, size: 48)
                                    : Container(
                                        color: DynamicsTheme.midDark,
                                        child: const Icon(
                                          Icons.queue_music_rounded,
                                          color: DynamicsTheme.textMuted,
                                          size: 24,
                                        ),
                                      ),
                          ),
                        ),
                        title: Text(
                          playlist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: DynamicsTheme.textBase,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          'Playlist • ${playlist.songCount} ${playlist.songCount == 1 ? 'song' : 'songs'}',
                          style: const TextStyle(
                            color: DynamicsTheme.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: DynamicsTheme.textMuted,
                          size: 20,
                        ),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PlaylistDetailScreen(playlistId: playlist.id),
                            ),
                          );
                        },
                      ),
                    );
                  }),
              ],

              const SizedBox(height: 24),

              // Backup & Restore Section
              const Row(
                children: [
                  Icon(Icons.save_alt_rounded, color: DynamicsTheme.spotifyGreen, size: 18),
                  SizedBox(width: 8),
                  Text(
                    'LOCAL BACKUP',
                    style: TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: DynamicsTheme.darkSurface,
                  borderRadius: DynamicsTheme.radiusCard,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Export or restore your playlists, Liked Songs, and play counts as a portable .json file.',
                      style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 12, height: 1.35),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: PillButton(
                            label: 'Export Backup',
                            icon: Icons.upload_file_rounded,
                            variant: PillButtonVariant.dark,
                            fontSize: 11,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            onTap: () async {
                              try {
                                await BackupService.instance.shareBackup(StorageService.instance);
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Export failed: $e'),
                                      backgroundColor: DynamicsTheme.negativeRed,
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: PillButton(
                            label: 'Restore Backup',
                            icon: Icons.download_rounded,
                            variant: PillButtonVariant.primary,
                            fontSize: 11,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            onTap: () async {
                              try {
                                final result = await BackupService.instance
                                    .pickAndRestoreBackup(StorageService.instance);
                                if (result == null) return;

                                await library?.loadSongs();
                                profileProvider.loadProfile();
                                playlistProvider?.loadPlaylists();

                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Restored ${result.playlistsRestored} playlists & ${result.songsMatched} tracks!',
                                      ),
                                      backgroundColor: DynamicsTheme.darkSurface,
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Restore failed: $e'),
                                      backgroundColor: DynamicsTheme.negativeRed,
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Offline Privacy & Security Badge
              Container(
                padding: const EdgeInsets.all(16.0),
                decoration: BoxDecoration(
                  color: DynamicsTheme.darkSurface,
                  borderRadius: DynamicsTheme.radiusCard,
                  border: Border.all(color: DynamicsTheme.borderGray, width: 0.5),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.shield_outlined, color: DynamicsTheme.spotifyGreen, size: 28),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Offline & Private By Design',
                            style: TextStyle(
                              color: DynamicsTheme.textBase,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Zero analytics, zero tracking, and zero ads. All your listening statistics remain safely on your device.',
                            style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 11, height: 1.3),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 80), // Padding for MiniPlayer
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required IconData icon,
    String? subtitle,
    Color? iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        color: DynamicsTheme.darkSurface,
        borderRadius: DynamicsTheme.radiusCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: DynamicsTheme.textMuted,
                  fontSize: 10.0,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
              Icon(icon, size: 16, color: iconColor ?? DynamicsTheme.textMuted),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: DynamicsTheme.textBase,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                color: DynamicsTheme.textMuted,
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
