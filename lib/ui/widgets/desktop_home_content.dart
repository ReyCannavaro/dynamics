import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../models/playlist.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/playlist_provider.dart';
import '../screens/home_screen.dart';
import 'album_art_image.dart';
import 'desktop_shell_scope.dart';
import 'desktop_track_table.dart';
import 'offline_download_card.dart';
import 'playlist_art_box.dart';

/// Spotify Desktop Home workspace view featuring quick-pick playlist tiles,
/// circular artist shelf, playlist shelves, and interactive track table.
class DesktopHomeContent extends StatelessWidget {
  final HomeFilter currentFilter;
  final ValueChanged<HomeFilter> onFilterChanged;
  final VoidCallback onSyncCloud;
  final VoidCallback onBatchDownload;
  final VoidCallback onCreatePlaylist;

  const DesktopHomeContent({
    super.key,
    required this.currentFilter,
    required this.onFilterChanged,
    required this.onSyncCloud,
    required this.onBatchDownload,
    required this.onCreatePlaylist,
  });

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final playlistProvider = context.watch<PlaylistProvider?>();
    final desktop = DesktopShellScope.maybeOf(context);

    final allSongs = library.allSongs;
    final songMap = {for (final s in allSongs) s.id: s};
    final playlists = playlistProvider?.playlists ?? [];
    final favSongs = allSongs.where((s) => s.isFavorite).toList();
    final artists = library.artists;
    final albums = library.albums;

    final likedPlaylist = Playlist(
      id: DynamicsConstants.likedSongsPlaylistId,
      name: 'Liked Songs',
      description: 'Your favorite tracks',
      songIds: favSongs.map((s) => s.id).toList(),
    );

    final visibleSongs = currentFilter == HomeFilter.downloaded
        ? library.downloadedSongs
        : library.songs;

    return CustomScrollView(
      slivers: [
        // Top Filter Pills + Sync/Offline Actions Bar
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _FilterChip(
                      label: 'All',
                      selected: currentFilter == HomeFilter.all,
                      onTap: () {
                        onFilterChanged(HomeFilter.all);
                        library.setSortOption(SortOption.dateAdded);
                      },
                    ),
                    _FilterChip(
                      label: 'Downloaded',
                      selected: currentFilter == HomeFilter.downloaded,
                      onTap: () => onFilterChanged(HomeFilter.downloaded),
                    ),
                    _FilterChip(
                      label: 'Playlists',
                      selected: currentFilter == HomeFilter.playlists,
                      onTap: () => onFilterChanged(HomeFilter.playlists),
                    ),
                    _FilterChip(
                      label: 'Artists',
                      selected: currentFilter == HomeFilter.artists,
                      onTap: () => onFilterChanged(HomeFilter.artists),
                    ),
                    _FilterChip(
                      label: 'Albums',
                      selected: currentFilter == HomeFilter.albums,
                      onTap: () => onFilterChanged(HomeFilter.albums),
                    ),
                    _FilterChip(
                      label: 'Most Played',
                      selected: currentFilter == HomeFilter.mostPlayed,
                      onTap: () {
                        onFilterChanged(HomeFilter.mostPlayed);
                        library.setSortOption(SortOption.mostPlayed);
                      },
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: library.isCloudSyncing ? null : onSyncCloud,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: DynamicsTheme.textBase,
                        side: const BorderSide(color: DynamicsTheme.borderGray),
                        shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      ),
                      icon: const Icon(Icons.cloud_sync_rounded, size: 16, color: DynamicsTheme.spotifyGreen),
                      label: Text(
                        library.isCloudSyncing ? 'Syncing...' : 'Sync Cloud',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (library.streamOnlyCount > 0 || library.isBatchDownloading)
                      OutlinedButton.icon(
                        onPressed: library.isBatchDownloading ? null : onBatchDownload,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: DynamicsTheme.textBase,
                          side: const BorderSide(color: DynamicsTheme.borderGray),
                          shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusPill),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                        icon: const Icon(Icons.download_for_offline_outlined, size: 16),
                        label: Text(
                          library.isBatchDownloading
                              ? 'Downloading...'
                              : 'Download All (${library.streamOnlyCount})',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                OfflineDownloadCard(
                  progress: library.batchDownloadProgress,
                  onCancel: library.cancelBatchDownload,
                ),
              ],
            ),
          ),
        ),

        // Quick-Pick Grid on "All" view (Liked Songs + Top Playlists)
        if (currentFilter == HomeFilter.all) ...[
          SliverToBoxAdapter(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 780 ? 4 : 2;
                final quickItems = <({String id, String title, Playlist playlist, List<Song> songs, bool isLiked})>[
                  (
                    id: DynamicsConstants.likedSongsPlaylistId,
                    title: 'Liked Songs',
                    playlist: likedPlaylist,
                    songs: favSongs,
                    isLiked: true,
                  ),
                  for (final pl in playlists.take(7))
                    (
                      id: pl.id,
                      title: pl.name,
                      playlist: pl,
                      songs: _songsFor(pl, songMap),
                      isLiked: false,
                    ),
                ];

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: 56,
                    ),
                    itemCount: quickItems.length,
                    itemBuilder: (context, index) {
                      final item = quickItems[index];
                      return _QuickPickCard(
                        title: item.title,
                        artwork: PlaylistArtBox(
                          playlist: item.playlist,
                          songs: item.songs,
                          isLikedSongs: item.isLiked,
                          size: 56,
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(6),
                          ),
                        ),
                        onTap: () => desktop?.openPlaylist(item.id),
                      );
                    },
                  ),
                );
              },
            ),
          ),

          // Artists Circular Shelf
          if (artists.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 26, 28, 12),
                child: Row(
                  children: [
                    const Text(
                      'Your artists',
                      style: TextStyle(
                        color: DynamicsTheme.textBase,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => onFilterChanged(HomeFilter.artists),
                      child: const Text(
                        'Show all',
                        style: TextStyle(
                          color: DynamicsTheme.textMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 184,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  itemCount: artists.take(12).length,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (context, index) {
                    final artist = artists[index];
                    return SizedBox(
                      width: 140,
                      child: Material(
                        color: DynamicsTheme.darkSurface,
                        borderRadius: DynamicsTheme.radiusCard,
                        child: InkWell(
                          borderRadius: DynamicsTheme.radiusCard,
                          hoverColor: DynamicsTheme.midDark,
                          onTap: () => desktop?.openArtist(artist.name),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: [
                                AlbumArtImage(
                                  bytes: artist.coverArtBytes,
                                  imageUrl: artist.coverArtUrl,
                                  size: 102,
                                  borderRadius: DynamicsTheme.radiusFullPill,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  artist.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: DynamicsTheme.textBase,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Text(
                                  'Artist',
                                  style: TextStyle(
                                    color: DynamicsTheme.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ],

        // Filter Specific Views
        if (currentFilter == HomeFilter.playlists)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 200,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 0.78,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  if (index == 0) {
                    return _PlaylistShelfCard(
                      title: 'Liked Songs',
                      subtitle: '${favSongs.length} ${favSongs.length == 1 ? 'song' : 'songs'}',
                      playlist: likedPlaylist,
                      songs: favSongs,
                      isLiked: true,
                      onTap: () => desktop?.openPlaylist(DynamicsConstants.likedSongsPlaylistId),
                    );
                  }
                  final pl = playlists[index - 1];
                  return _PlaylistShelfCard(
                    title: pl.name,
                    subtitle: '${pl.songCount} ${pl.songCount == 1 ? 'song' : 'songs'}',
                    playlist: pl,
                    songs: _songsFor(pl, songMap),
                    isLiked: false,
                    onTap: () => desktop?.openPlaylist(pl.id),
                  );
                },
                childCount: 1 + playlists.length,
              ),
            ),
          )
        else if (currentFilter == HomeFilter.artists)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
            sliver: artists.isEmpty
                ? const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Text(
                        'No artists yet. Sync cloud library or import audio files.',
                        style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 14),
                      ),
                    ),
                  )
                : SliverGrid(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 190,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                      childAspectRatio: 0.80,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final artist = artists[index];
                        return Material(
                          color: DynamicsTheme.darkSurface,
                          borderRadius: DynamicsTheme.radiusCard,
                          child: InkWell(
                            borderRadius: DynamicsTheme.radiusCard,
                            hoverColor: DynamicsTheme.midDark,
                            onTap: () => desktop?.openArtist(artist.name),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: Center(
                                      child: AlbumArtImage(
                                        bytes: artist.coverArtBytes,
                                        imageUrl: artist.coverArtUrl,
                                        size: 112,
                                        borderRadius: DynamicsTheme.radiusFullPill,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    artist.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: DynamicsTheme.textBase,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${artist.songs.length} songs',
                                    style: const TextStyle(
                                      color: DynamicsTheme.textMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                      childCount: artists.length,
                    ),
                  ),
          )
        else if (currentFilter == HomeFilter.albums)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
            sliver: albums.isEmpty
                ? const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Text(
                        'No albums yet. Sync cloud library or import audio files.',
                        style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 14),
                      ),
                    ),
                  )
                : SliverGrid(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 200,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                      childAspectRatio: 0.78,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final album = albums[index];
                        return Material(
                          color: DynamicsTheme.darkSurface,
                          borderRadius: DynamicsTheme.radiusCard,
                          child: InkWell(
                            borderRadius: DynamicsTheme.radiusCard,
                            hoverColor: DynamicsTheme.midDark,
                            onTap: () => desktop?.openAlbum(album.name),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Center(
                                      child: AlbumArtImage(
                                        bytes: album.coverArtBytes,
                                        imageUrl: album.coverArtUrl,
                                        size: 132,
                                        borderRadius: DynamicsTheme.radiusCard,
                                      ),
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
                                  Text(
                                    album.artist,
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
                        );
                      },
                      childCount: albums.length,
                    ),
                  ),
          )
        else ...[
          // Section Title + Sort for Track Table
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 8),
              child: Row(
                children: [
                  Text(
                    currentFilter == HomeFilter.downloaded
                        ? 'Downloaded Songs (${visibleSongs.length})'
                        : 'Your Tracks (${visibleSongs.length})',
                    style: const TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  PopupMenuButton<SortOption>(
                    color: DynamicsTheme.darkSurface,
                    shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
                    onSelected: (opt) => library.setSortOption(opt),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Row(
                        children: [
                          Text(
                            'Sort',
                            style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 13),
                          ),
                          SizedBox(width: 4),
                          Icon(Icons.sort_rounded, color: DynamicsTheme.textMuted, size: 17),
                        ],
                      ),
                    ),
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: SortOption.dateAdded,
                        child: Text('Recently Added', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                      ),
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
                    ],
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: DesktopTrackTable(
              songs: visibleSongs,
              contextTitle: 'Library',
              emptyTitle: currentFilter == HomeFilter.downloaded
                  ? 'No Downloaded Songs'
                  : 'Your Library is Empty',
              emptySubtitle: currentFilter == HomeFilter.downloaded
                  ? 'Download any track from the Cloud library to listen offline.'
                  : 'Sync with Dynamics Cloud above to fetch your tracks.',
              onDelete: (s) => library.deleteSong(s.id),
            ),
          ),
        ],

        const SliverToBoxAdapter(child: SizedBox(height: 36)),
      ],
    );
  }

  List<Song> _songsFor(Playlist playlist, Map<String, Song> songMap) {
    final List<Song> result = [];
    for (final id in playlist.songIds) {
      final s = songMap[id];
      if (s != null) result.add(s);
    }
    return result;
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? DynamicsTheme.textBase : DynamicsTheme.midDark,
      borderRadius: DynamicsTheme.radiusFullPill,
      child: InkWell(
        borderRadius: DynamicsTheme.radiusFullPill,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? DynamicsTheme.nearBlack : DynamicsTheme.textBase,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickPickCard extends StatelessWidget {
  final String title;
  final Widget artwork;
  final VoidCallback onTap;

  const _QuickPickCard({
    required this.title,
    required this.artwork,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DynamicsTheme.midDark,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        hoverColor: DynamicsTheme.darkCard,
        onTap: onTap,
        child: Row(
          children: [
            artwork,
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: DynamicsTheme.textBase,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaylistShelfCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Playlist playlist;
  final List<Song> songs;
  final bool isLiked;
  final VoidCallback onTap;

  const _PlaylistShelfCard({
    required this.title,
    required this.subtitle,
    required this.playlist,
    required this.songs,
    required this.isLiked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DynamicsTheme.darkSurface,
      borderRadius: DynamicsTheme.radiusCard,
      child: InkWell(
        borderRadius: DynamicsTheme.radiusCard,
        hoverColor: DynamicsTheme.midDark,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(
                  child: PlaylistArtBox(
                    playlist: playlist,
                    songs: songs,
                    isLikedSongs: isLiked,
                    size: 140,
                    borderRadius: DynamicsTheme.radiusCard,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: DynamicsTheme.textBase,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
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
    );
  }
}
