import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../widgets/album_art_image.dart';
import '../widgets/desktop_home_content.dart';
import '../widgets/desktop_shell_scope.dart';
import '../widgets/dynamics_logo.dart';
import '../widgets/offline_download_card.dart';
import '../widgets/pill_button.dart';
import '../widgets/song_tile.dart';
import 'artist_detail_screen.dart';
import 'player_screen.dart';
import 'playlist_detail_screen.dart';

enum HomeFilter {
  all,
  downloaded,
  playlists,
  artists,
  albums,
  favorites,
  mostPlayed,
}

/// Primary Home & Library Screen for Dynamics with Playlist support
class HomeScreen extends StatefulWidget {
  final bool embeddedDesktop;

  const HomeScreen({super.key, this.embeddedDesktop = false});

  /// Reusable dialog for creating a new playlist from either Home or Desktop Library sidebar.
  static void showCreatePlaylistDialog(BuildContext context) {
    final textController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: DynamicsTheme.darkSurface,
        shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
        title: const Text(
          'New Playlist',
          style: TextStyle(
            color: DynamicsTheme.textBase,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        content: TextField(
          controller: textController,
          autofocus: true,
          style: const TextStyle(color: DynamicsTheme.textBase),
          cursorColor: DynamicsTheme.spotifyGreen,
          decoration: const InputDecoration(
            hintText: 'Give your playlist a name',
            hintStyle: TextStyle(color: DynamicsTheme.textSubtle),
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: DynamicsTheme.divider),
            ),
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: DynamicsTheme.spotifyGreen, width: 2),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel', style: TextStyle(color: DynamicsTheme.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: DynamicsTheme.spotifyGreen,
              foregroundColor: DynamicsTheme.nearBlack,
              shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
            ),
            onPressed: () async {
              final name = textController.text.trim();
              if (name.isNotEmpty) {
                final playlistProvider = Provider.of<PlaylistProvider?>(context, listen: false);
                if (playlistProvider != null) {
                  final newPlaylist = await playlistProvider.createPlaylist(name);
                  if (dialogCtx.mounted) {
                    Navigator.of(dialogCtx).pop();
                    final desktop = DesktopShellScope.maybeOf(context);
                    if (desktop != null) {
                      desktop.openPlaylist(newPlaylist.id);
                    } else {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => PlaylistDetailScreen(playlistId: newPlaylist.id),
                        ),
                      );
                    }
                  }
                } else {
                  Navigator.of(dialogCtx).pop();
                }
              }
            },
            child: const Text('Create', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeFilter _currentFilter = HomeFilter.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final library = Provider.of<LibraryProvider?>(context, listen: false);
      library?.syncCloudLibrary(silent: true);
    });
  }

  Future<void> _handleCloudSync(BuildContext context, LibraryProvider library) async {
    if (library.isCloudSyncing) return;
    final added = await library.syncCloudLibrary(silent: false);
    if (!context.mounted) return;

    final err = library.cloudSyncError;
    final msg = err ??
        (added > 0
            ? 'Synced $added new songs from Dynamics Cloud!'
            : 'Cloud library up to date (${library.cloudTracksCount} cloud tracks)');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: DynamicsTheme.darkSurface,
          behavior: SnackBarBehavior.floating,
          content: Text(
            msg,
            style: const TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
          ),
        ),
      );
  }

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

  void _showCreatePlaylistDialog(BuildContext context) {
    HomeScreen.showCreatePlaylistDialog(context);
  }

  Future<void> _handleBatchDownload(
    BuildContext context,
    LibraryProvider library,
  ) async {
    if (library.isBatchDownloading) return;
    final pending = library.streamOnlyCount;
    if (pending == 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            backgroundColor: DynamicsTheme.darkSurface,
            behavior: SnackBarBehavior.floating,
            content: Text(
              'All cloud tracks are already saved offline!',
              style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
            ),
          ),
        );
      return;
    }

    final downloaded = await library.downloadAllCloudSongs();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: DynamicsTheme.darkSurface,
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Saved $downloaded offline tracks to app directory.',
            style: const TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final player = context.watch<PlayerProvider>();
    final playlistProvider = context.watch<PlaylistProvider?>();

    if (widget.embeddedDesktop) {
      return DesktopHomeContent(
        currentFilter: _currentFilter,
        onFilterChanged: (f) => setState(() => _currentFilter = f),
        onSyncCloud: () => _handleCloudSync(context, library),
        onBatchDownload: () => _handleBatchDownload(context, library),
        onCreatePlaylist: () => HomeScreen.showCreatePlaylistDialog(context),
      );
    }

    return Scaffold(
      backgroundColor: DynamicsTheme.nearBlack,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // Top App Bar / Header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const DynamicsLogo(fontSize: 28),
                        if (library.isLoading || library.isCloudSyncing)
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.0,
                              valueColor: AlwaysStoppedAnimation<Color>(DynamicsTheme.spotifyGreen),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Quick Action Buttons (Cloud-first + Offline Download)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          if (_currentFilter == HomeFilter.playlists) ...[
                            PillButton(
                              label: 'New Playlist',
                              icon: Icons.add_rounded,
                              variant: PillButtonVariant.primary,
                              onTap: () => _showCreatePlaylistDialog(context),
                            ),
                            const SizedBox(width: 10),
                            PillButton(
                              label: library.isCloudSyncing ? 'Syncing...' : 'Sync Cloud',
                              icon: Icons.cloud_sync_rounded,
                              variant: PillButtonVariant.dark,
                              onTap: library.isCloudSyncing
                                  ? null
                                  : () => _handleCloudSync(context, library),
                            ),
                          ] else ...[
                            PillButton(
                              label: library.isCloudSyncing ? 'Syncing...' : 'Sync Cloud',
                              icon: Icons.cloud_sync_rounded,
                              variant: PillButtonVariant.primary,
                              onTap: library.isCloudSyncing
                                  ? null
                                  : () => _handleCloudSync(context, library),
                            ),
                            const SizedBox(width: 10),
                            PillButton(
                              label: library.isBatchDownloading
                                  ? 'Downloading...'
                                  : (library.streamOnlyCount > 0
                                      ? 'Download All (${library.streamOnlyCount})'
                                      : 'All Offline'),
                              icon: library.streamOnlyCount > 0
                                  ? Icons.download_for_offline_outlined
                                  : Icons.offline_pin_rounded,
                              variant: PillButtonVariant.dark,
                              onTap: library.isBatchDownloading
                                  ? null
                                  : () => _handleBatchDownload(context, library),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Real-time batch offline download progress card
                    OfflineDownloadCard(
                      progress: library.batchDownloadProgress,
                      onCancel: library.cancelBatchDownload,
                    ),
                    const SizedBox(height: 14),

                    // Filter Chips Row
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildFilterChip(
                            label: 'All Tracks',
                            isSelected: _currentFilter == HomeFilter.all,
                            onTap: () {
                              setState(() => _currentFilter = HomeFilter.all);
                              library.setSortOption(SortOption.dateAdded);
                            },
                          ),
                          const SizedBox(width: 8),
                          _buildFilterChip(
                            label: 'Downloaded',
                            isSelected: _currentFilter == HomeFilter.downloaded,
                            onTap: () {
                              setState(() => _currentFilter = HomeFilter.downloaded);
                            },
                          ),
                          const SizedBox(width: 8),
                          _buildFilterChip(
                            label: 'Playlists',
                            isSelected: _currentFilter == HomeFilter.playlists,
                            onTap: () {
                              setState(() => _currentFilter = HomeFilter.playlists);
                            },
                          ),
                          const SizedBox(width: 8),
                          _buildFilterChip(
                            label: 'Artists',
                            isSelected: _currentFilter == HomeFilter.artists,
                            onTap: () {
                              setState(() => _currentFilter = HomeFilter.artists);
                            },
                          ),
                          const SizedBox(width: 8),
                          _buildFilterChip(
                            label: 'Albums',
                            isSelected: _currentFilter == HomeFilter.albums,
                            onTap: () {
                              setState(() => _currentFilter = HomeFilter.albums);
                            },
                          ),
                          const SizedBox(width: 8),
                          _buildFilterChip(
                            label: 'Favorites',
                            isSelected: _currentFilter == HomeFilter.favorites,
                            onTap: () {
                              setState(() => _currentFilter = HomeFilter.favorites);
                              library.setSortOption(SortOption.favorites);
                            },
                          ),
                          const SizedBox(width: 8),
                          _buildFilterChip(
                            label: 'Most Played',
                            isSelected: _currentFilter == HomeFilter.mostPlayed,
                            onTap: () {
                              setState(() => _currentFilter = HomeFilter.mostPlayed);
                              library.setSortOption(SortOption.mostPlayed);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Count & Sort Header
                    if (_currentFilter == HomeFilter.playlists)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${playlistProvider?.playlists.length ?? 0} ${(playlistProvider?.playlists.length ?? 0) == 1 ? 'playlist' : 'playlists'}',
                            style: const TextStyle(
                              color: DynamicsTheme.textMuted,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      )
                    else if (_currentFilter == HomeFilter.artists)
                      Row(
                        children: [
                          Text(
                            '${library.artists.length} ${library.artists.length == 1 ? 'artist' : 'artists'}',
                            style: const TextStyle(
                              color: DynamicsTheme.textMuted,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      )
                    else if (_currentFilter == HomeFilter.albums)
                      Row(
                        children: [
                          Text(
                            '${library.albums.length} ${library.albums.length == 1 ? 'album' : 'albums'}',
                            style: const TextStyle(
                              color: DynamicsTheme.textMuted,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      )
                    else if (library.songs.isNotEmpty)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${library.songs.length} ${library.songs.length == 1 ? 'song' : 'songs'}',
                            style: const TextStyle(
                              color: DynamicsTheme.textMuted,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          PopupMenuButton<SortOption>(
                            color: DynamicsTheme.darkSurface,
                            shape: RoundedRectangleBorder(
                              borderRadius: DynamicsTheme.radiusCard,
                            ),
                            child: const Row(
                              children: [
                                Text('Sort', style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 13)),
                                SizedBox(width: 4),
                                Icon(Icons.sort_rounded, color: DynamicsTheme.textMuted, size: 16),
                              ],
                            ),
                            onSelected: (opt) => library.setSortOption(opt),
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: SortOption.title,
                                child: Text('By Title (A-Z)', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                              ),
                              const PopupMenuItem(
                                value: SortOption.artist,
                                child: Text('By Artist (A-Z)', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                              ),
                              const PopupMenuItem(
                                value: SortOption.mostPlayed,
                                child: Text('By Most Played', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                              ),
                              const PopupMenuItem(
                                value: SortOption.dateAdded,
                                child: Text('Recently Added', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                              ),
                            ],
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),

            // Main Content: Playlists, Artists, Albums, Downloaded, or Track List
            if (_currentFilter == HomeFilter.playlists)
              _buildPlaylistsSection(context, playlistProvider, library.songs)
            else if (_currentFilter == HomeFilter.artists)
              _buildArtistsSection(context, library)
            else if (_currentFilter == HomeFilter.albums)
              _buildAlbumsSection(context, library)
            else ...[
              Builder(
                builder: (context) {
                  final visibleSongs = _currentFilter == HomeFilter.downloaded
                      ? library.downloadedSongs
                      : library.songs;

                  if (visibleSongs.isEmpty) {
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildEmptyState(context, library),
                    );
                  }

                  return SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final song = visibleSongs[index];
                        final isCurrent = player.currentSong?.id == song.id;

                        return SongTile(
                          song: song,
                          isCurrent: isCurrent,
                          isPlaying: player.isPlaying,
                          onTap: () {
                            if (isCurrent) {
                              _openFullPlayer(context);
                            } else {
                              player.playSong(song, contextQueue: visibleSongs, contextTitle: 'Library');
                            }
                          },
                          onToggleFavorite: () => library.toggleFavorite(song.id),
                          onDelete: () => library.deleteSong(song.id),
                        );
                      },
                      childCount: visibleSongs.length,
                    ),
                  );
                },
              ),
            ],

            // Bottom padding for mini-player
            const SliverToBoxAdapter(
              child: SizedBox(height: 80),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaylistsSection(
    BuildContext context,
    PlaylistProvider? playlistProvider,
    List<Song> allSongs,
  ) {
    final playlists = playlistProvider?.playlists ?? [];
    final favSongs = allSongs.where((s) => s.isFavorite).toList();

    if (playlists.isEmpty && favSongs.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: const BoxDecoration(
                    color: DynamicsTheme.darkSurface,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.queue_music_rounded,
                    size: 36,
                    color: DynamicsTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'No Playlists Yet',
                  style: TextStyle(
                    color: DynamicsTheme.textBase,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Organize your favorite local songs into custom offline playlists or like songs to see them here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: DynamicsTheme.textMuted,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 24),
                PillButton(
                  label: 'Create Playlist',
                  icon: Icons.add_rounded,
                  variant: PillButtonVariant.primary,
                  onTap: () => _showCreatePlaylistDialog(context),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final songMap = {for (final s in allSongs) s.id: s};
    final hasLikedSongs = favSongs.isNotEmpty;
    final totalItemCount = (hasLikedSongs ? 1 : 0) + playlists.length;

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          // Render Liked Songs system playlist at top
          if (hasLikedSongs && index == 0) {
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  width: 52,
                  height: 52,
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
                      size: 26,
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
                  fontSize: 15,
                ),
              ),
              subtitle: Text(
                'Playlist • ${favSongs.length} ${favSongs.length == 1 ? 'song' : 'songs'}',
                style: const TextStyle(
                  color: DynamicsTheme.textMuted,
                  fontSize: 13,
                ),
              ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: DynamicsTheme.textMuted,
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
            );
          }

          final playlistIndex = hasLikedSongs ? index - 1 : index;
          final playlist = playlists[playlistIndex];

          // Find first song with cover art in this playlist
          Song? firstSongWithArt;
          for (final songId in playlist.songIds) {
            final s = songMap[songId];
            if (s != null && s.coverArtBytes != null && s.coverArtBytes!.isNotEmpty) {
              firstSongWithArt = s;
              break;
            }
          }

          final hasCustomCover = playlist.coverPath != null && File(playlist.coverPath!).existsSync();

          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 52,
                height: 52,
                child: hasCustomCover
                    ? Image.file(
                        File(playlist.coverPath!),
                        width: 52,
                        height: 52,
                        fit: BoxFit.cover,
                      )
                    : firstSongWithArt != null
                        ? AlbumArtImage(bytes: firstSongWithArt.coverArtBytes, size: 52)
                        : Container(
                            color: DynamicsTheme.midDark,
                            child: const Icon(
                              Icons.queue_music_rounded,
                              color: DynamicsTheme.textMuted,
                              size: 26,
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
                fontSize: 15,
              ),
            ),
            subtitle: Text(
              'Playlist • ${playlist.songCount} ${playlist.songCount == 1 ? 'song' : 'songs'}',
              style: const TextStyle(
                color: DynamicsTheme.textMuted,
                fontSize: 13,
              ),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: DynamicsTheme.textMuted,
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PlaylistDetailScreen(playlistId: playlist.id),
                ),
              );
            },
          );
        },
        childCount: totalItemCount,
      ),
    );
  }

  Widget _buildArtistsSection(BuildContext context, LibraryProvider library) {
    final artists = library.artists;
    if (artists.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _buildEmptyState(context, library),
      );
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final artist = artists[index];
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
            leading: Hero(
              tag: 'artist_${artist.name}',
              child: AlbumArtImage(
                bytes: artist.coverArtBytes,
                imageUrl: artist.coverArtUrl,
                size: 52,
                borderRadius: DynamicsTheme.radiusFullPill,
              ),
            ),
            title: Text(
              artist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: DynamicsTheme.textBase,
                fontWeight: FontWeight.w600,
                fontSize: 15,
              ),
            ),
            subtitle: Text(
              'Artist • ${artist.songs.length} ${artist.songs.length == 1 ? 'song' : 'songs'} • ${LibraryProvider.formatTotalRuntime(artist.totalDurationMs)}',
              style: const TextStyle(
                color: DynamicsTheme.textMuted,
                fontSize: 13,
              ),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: DynamicsTheme.textMuted,
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ArtistDetailScreen(title: artist.name),
                ),
              );
            },
          );
        },
        childCount: artists.length,
      ),
    );
  }

  Widget _buildAlbumsSection(BuildContext context, LibraryProvider library) {
    final albums = library.albums;
    if (albums.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _buildEmptyState(context, library),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 16,
          childAspectRatio: 0.78,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final album = albums[index];
            return GestureDetector(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ArtistDetailScreen(
                      title: album.name,
                      isAlbum: true,
                    ),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: DynamicsTheme.darkSurface,
                  borderRadius: DynamicsTheme.radiusCard,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          return Center(
                            child: Hero(
                              tag: 'album_${album.name}',
                              child: AlbumArtImage(
                                bytes: album.coverArtBytes,
                                imageUrl: album.coverArtUrl,
                                size: constraints.maxWidth,
                                borderRadius: DynamicsTheme.radiusCard,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      album.name,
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
                      '${album.artist} • ${album.songs.length}',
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
            );
          },
          childCount: albums.length,
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 7.0),
        decoration: BoxDecoration(
          color: isSelected ? DynamicsTheme.spotifyGreen : DynamicsTheme.midDark,
          borderRadius: DynamicsTheme.radiusFullPill,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.black : DynamicsTheme.textBase,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, LibraryProvider library) {
    final isOfflineFilter = _currentFilter == HomeFilter.downloaded;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                color: DynamicsTheme.darkSurface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                isOfflineFilter ? Icons.download_for_offline_outlined : Icons.cloud_queue_rounded,
                size: 36,
                color: DynamicsTheme.textMuted,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              isOfflineFilter ? 'No Downloaded Songs' : 'Your Library is Empty',
              style: const TextStyle(
                color: DynamicsTheme.textBase,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isOfflineFilter
                  ? 'Download any track from the Cloud library to keep it saved inside the app for offline playback.'
                  : 'Sync with Dynamics Cloud to stream your music library or download tracks for offline playback.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: DynamicsTheme.textMuted,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            PillButton(
              label: isOfflineFilter
                  ? 'Browse Cloud Tracks'
                  : (library.isCloudSyncing ? 'Syncing...' : 'Sync Cloud Now'),
              icon: isOfflineFilter ? Icons.library_music_rounded : Icons.cloud_sync_rounded,
              variant: PillButtonVariant.primary,
              onTap: isOfflineFilter
                  ? () => setState(() => _currentFilter = HomeFilter.all)
                  : (library.isCloudSyncing
                      ? null
                      : () => _handleCloudSync(context, library)),
            ),
          ],
        ),
      ),
    );
  }
}
