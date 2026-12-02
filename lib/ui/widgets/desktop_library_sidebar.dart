import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../models/playlist.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/profile_provider.dart';
import 'playlist_art_box.dart';

/// Display sizes matching Spotify Desktop's left library panel:
/// collapsed icon rail (76px), standard list (276px), and expanded 2-column grid (400px).
enum DesktopLibraryMode {
  collapsed,
  compact,
  expanded,
}

/// Spotify Desktop left sidebar focused strictly on Playlists & Your Library.
class DesktopLibrarySidebar extends StatefulWidget {
  final DesktopLibraryMode mode;
  final String? activePlaylistId;
  final ValueChanged<DesktopLibraryMode> onModeChanged;
  final ValueChanged<String> onSelectPlaylist;
  final VoidCallback onCreatePlaylist;

  const DesktopLibrarySidebar({
    super.key,
    required this.mode,
    this.activePlaylistId,
    required this.onModeChanged,
    required this.onSelectPlaylist,
    required this.onCreatePlaylist,
  });

  @override
  State<DesktopLibrarySidebar> createState() => _DesktopLibrarySidebarState();
}

class _DesktopLibrarySidebarState extends State<DesktopLibrarySidebar> {
  final TextEditingController _filterController = TextEditingController();
  bool _showFilterField = false;

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  double get _widthForMode {
    switch (widget.mode) {
      case DesktopLibraryMode.collapsed:
        return 76;
      case DesktopLibraryMode.compact:
        return 284;
      case DesktopLibraryMode.expanded:
        return 404;
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final playlistProvider = context.watch<PlaylistProvider>();
    final profile = context.watch<ProfileProvider>();

    final allSongs = library.allSongs;
    final songMap = {for (final s in allSongs) s.id: s};
    final favSongs = allSongs.where((s) => s.isFavorite).toList();
    final filterText = _filterController.text.trim().toLowerCase();

    final likedPlaylist = Playlist(
      id: DynamicsConstants.likedSongsPlaylistId,
      name: 'Liked Songs',
      description: 'Your favorite tracks',
      songIds: favSongs.map((s) => s.id).toList(),
    );

    final userPlaylists = playlistProvider.playlists
        .where((p) => filterText.isEmpty || p.name.toLowerCase().contains(filterText))
        .toList();
    final showLiked =
        filterText.isEmpty || 'liked songs'.contains(filterText);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: _widthForMode,
      decoration: BoxDecoration(
        color: DynamicsTheme.nearBlack,
        borderRadius: DynamicsTheme.radiusCard,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (widget.mode == DesktopLibraryMode.collapsed ||
              constraints.maxWidth < 210) {
            return _buildCollapsedRail(
              likedPlaylist: likedPlaylist,
              favSongs: favSongs,
              playlists: userPlaylists,
              songMap: songMap,
            );
          }
          return _buildExpandedOrCompact(
            likedPlaylist: likedPlaylist,
            favSongs: favSongs,
            playlists: userPlaylists,
            showLiked: showLiked,
            songMap: songMap,
            ownerName: profile.displayName,
          );
        },
      ),
    );
  }

  Widget _buildCollapsedRail({
    required Playlist likedPlaylist,
    required List<Song> favSongs,
    required List<Playlist> playlists,
    required Map<String, Song> songMap,
  }) {
    return Column(
      children: [
        const SizedBox(height: 12),
        Tooltip(
          message: 'Expand Your Library',
          child: IconButton(
            icon: const Icon(Icons.library_music_outlined, size: 22),
            color: DynamicsTheme.textMuted,
            onPressed: () => widget.onModeChanged(DesktopLibraryMode.compact),
          ),
        ),
        const SizedBox(height: 6),
        Tooltip(
          message: 'Create playlist',
          child: Material(
            color: DynamicsTheme.midDark,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: widget.onCreatePlaylist,
              child: const SizedBox(
                width: 36,
                height: 36,
                child: Icon(Icons.add_rounded, color: DynamicsTheme.textMuted, size: 20),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            children: [
              _CollapsedArtworkButton(
                tooltip: 'Liked Songs (${favSongs.length})',
                isActive: widget.activePlaylistId == DynamicsConstants.likedSongsPlaylistId,
                onTap: () => widget.onSelectPlaylist(DynamicsConstants.likedSongsPlaylistId),
                child: PlaylistArtBox(
                  playlist: likedPlaylist,
                  songs: favSongs,
                  isLikedSongs: true,
                  size: 48,
                ),
              ),
              for (final pl in playlists)
                _CollapsedArtworkButton(
                  tooltip: '${pl.name} (${pl.songCount})',
                  isActive: widget.activePlaylistId == pl.id,
                  onTap: () => widget.onSelectPlaylist(pl.id),
                  child: PlaylistArtBox(
                    playlist: pl,
                    songs: _songsFor(pl, songMap),
                    size: 48,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExpandedOrCompact({
    required Playlist likedPlaylist,
    required List<Song> favSongs,
    required List<Playlist> playlists,
    required bool showLiked,
    required Map<String, Song> songMap,
    required String ownerName,
  }) {
    final isExpanded = widget.mode == DesktopLibraryMode.expanded;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top Header: Show/Collapse Library | "Your Library" | + Create | Expand Grid
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 10, 10),
          child: Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: 'Collapse Your Library',
                  child: InkWell(
                    borderRadius: DynamicsTheme.radiusSmall,
                    onTap: () => widget.onModeChanged(DesktopLibraryMode.collapsed),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                      child: Row(
                        children: [
                          Icon(
                            Icons.library_music_rounded,
                            color: DynamicsTheme.textMuted,
                            size: 21,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Your Library',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: DynamicsTheme.textBase,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: 'Create a new playlist',
                child: Material(
                  color: DynamicsTheme.midDark,
                  borderRadius: DynamicsTheme.radiusFullPill,
                  child: InkWell(
                    borderRadius: DynamicsTheme.radiusFullPill,
                    onTap: widget.onCreatePlaylist,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, color: DynamicsTheme.textBase, size: 17),
                          SizedBox(width: 4),
                          Text(
                            'Create',
                            style: TextStyle(
                              color: DynamicsTheme.textBase,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: isExpanded ? 'Show compact library' : 'Show full library grid',
                child: IconButton(
                  icon: Icon(
                    isExpanded
                        ? Icons.close_fullscreen_rounded
                        : Icons.open_in_full_rounded,
                    size: 17,
                  ),
                  color: DynamicsTheme.textMuted,
                  splashRadius: 16,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                  onPressed: () => widget.onModeChanged(
                    isExpanded
                        ? DesktopLibraryMode.compact
                        : DesktopLibraryMode.expanded,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Filter row: Playlists label pill + inline search toggle
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: DynamicsTheme.darkCard,
                  borderRadius: DynamicsTheme.radiusFullPill,
                ),
                child: const Text(
                  'Playlists',
                  style: TextStyle(
                    color: DynamicsTheme.textBase,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Spacer(),
              Tooltip(
                message: 'Search in Your Library',
                child: IconButton(
                  icon: Icon(
                    _showFilterField ? Icons.close_rounded : Icons.search_rounded,
                    size: 18,
                  ),
                  color: _showFilterField
                      ? DynamicsTheme.spotifyGreen
                      : DynamicsTheme.textMuted,
                  splashRadius: 16,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                  onPressed: () {
                    setState(() {
                      _showFilterField = !_showFilterField;
                      if (!_showFilterField) _filterController.clear();
                    });
                  },
                ),
              ),
            ],
          ),
        ),

        if (_showFilterField)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: DynamicsTheme.midDark,
                borderRadius: DynamicsTheme.radiusSmall,
              ),
              child: TextField(
                controller: _filterController,
                autofocus: true,
                style: const TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
                cursorColor: DynamicsTheme.spotifyGreen,
                decoration: const InputDecoration(
                  hintText: 'Filter playlists...',
                  hintStyle: TextStyle(color: DynamicsTheme.textSubtle, fontSize: 12.5),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 8),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),

        // Playlist Items (List in compact mode, 2-col square card grid in expanded mode)
        Expanded(
          child: (!showLiked && playlists.isEmpty)
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No playlists match "${_filterController.text.trim()}"',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: DynamicsTheme.textMuted,
                        fontSize: 13,
                      ),
                    ),
                  ),
                )
              : isExpanded
                  ? _buildPlaylistGrid(
                      likedPlaylist: likedPlaylist,
                      favSongs: favSongs,
                      playlists: playlists,
                      showLiked: showLiked,
                      songMap: songMap,
                      ownerName: ownerName,
                    )
                  : _buildPlaylistList(
                      likedPlaylist: likedPlaylist,
                      favSongs: favSongs,
                      playlists: playlists,
                      showLiked: showLiked,
                      songMap: songMap,
                      ownerName: ownerName,
                    ),
        ),
      ],
    );
  }

  Widget _buildPlaylistList({
    required Playlist likedPlaylist,
    required List<Song> favSongs,
    required List<Playlist> playlists,
    required bool showLiked,
    required Map<String, Song> songMap,
    required String ownerName,
  }) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      children: [
        if (showLiked)
          _SidebarPlaylistTile(
            playlist: likedPlaylist,
            songs: favSongs,
            isLikedSongs: true,
            subtitle: 'Playlist • ${favSongs.length} ${favSongs.length == 1 ? 'song' : 'songs'}',
            isActive: widget.activePlaylistId == DynamicsConstants.likedSongsPlaylistId,
            onTap: () => widget.onSelectPlaylist(DynamicsConstants.likedSongsPlaylistId),
          ),
        for (final pl in playlists)
          _SidebarPlaylistTile(
            playlist: pl,
            songs: _songsFor(pl, songMap),
            subtitle: 'Playlist • $ownerName',
            isActive: widget.activePlaylistId == pl.id,
            onTap: () => widget.onSelectPlaylist(pl.id),
          ),
      ],
    );
  }

  Widget _buildPlaylistGrid({
    required Playlist likedPlaylist,
    required List<Song> favSongs,
    required List<Playlist> playlists,
    required bool showLiked,
    required Map<String, Song> songMap,
    required String ownerName,
  }) {
    final entries = <({Playlist playlist, List<Song> songs, bool isLiked, String subtitle})>[
      if (showLiked)
        (
          playlist: likedPlaylist,
          songs: favSongs,
          isLiked: true,
          subtitle: 'Playlist • ${favSongs.length} ${favSongs.length == 1 ? 'song' : 'songs'}',
        ),
      for (final pl in playlists)
        (
          playlist: pl,
          songs: _songsFor(pl, songMap),
          isLiked: false,
          subtitle: 'Playlist • $ownerName',
        ),
    ];

    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.78,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final item = entries[index];
        final isActive = widget.activePlaylistId == item.playlist.id;
        return Material(
          color: isActive ? DynamicsTheme.darkCard : DynamicsTheme.darkSurface,
          borderRadius: DynamicsTheme.radiusCard,
          child: InkWell(
            borderRadius: DynamicsTheme.radiusCard,
            hoverColor: DynamicsTheme.midDark,
            onTap: () => widget.onSelectPlaylist(item.playlist.id),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final artSize = constraints.maxWidth < constraints.maxHeight
                            ? constraints.maxWidth
                            : constraints.maxHeight;
                        return Center(
                          child: PlaylistArtBox(
                            playlist: item.playlist,
                            songs: item.songs,
                            isLikedSongs: item.isLiked,
                            size: artSize,
                            borderRadius: DynamicsTheme.radiusCard,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.playlist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isActive ? DynamicsTheme.spotifyGreen : DynamicsTheme.textBase,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle,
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
        );
      },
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

class _CollapsedArtworkButton extends StatelessWidget {
  final String tooltip;
  final bool isActive;
  final VoidCallback onTap;
  final Widget child;

  const _CollapsedArtworkButton({
    required this.tooltip,
    required this.isActive,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: DynamicsTheme.radiusCard,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: isActive ? DynamicsTheme.darkCard : Colors.transparent,
              borderRadius: DynamicsTheme.radiusCard,
              border: isActive
                  ? Border.all(color: DynamicsTheme.spotifyGreen, width: 1.5)
                  : null,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _SidebarPlaylistTile extends StatelessWidget {
  final Playlist playlist;
  final List<Song> songs;
  final bool isLikedSongs;
  final String subtitle;
  final bool isActive;
  final VoidCallback onTap;

  const _SidebarPlaylistTile({
    required this.playlist,
    required this.songs,
    this.isLikedSongs = false,
    required this.subtitle,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isActive ? DynamicsTheme.darkCard : Colors.transparent,
      borderRadius: DynamicsTheme.radiusSmall,
      child: InkWell(
        borderRadius: DynamicsTheme.radiusSmall,
        hoverColor: DynamicsTheme.darkSurface,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              PlaylistArtBox(
                playlist: playlist,
                songs: songs,
                isLikedSongs: isLikedSongs,
                size: 48,
                borderRadius: BorderRadius.circular(5),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isActive
                            ? DynamicsTheme.spotifyGreen
                            : DynamicsTheme.textBase,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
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
            ],
          ),
        ),
      ),
    );
  }
}
