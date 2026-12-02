import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../widgets/album_art_image.dart';
import '../widgets/desktop_shell_scope.dart';
import '../widgets/desktop_track_table.dart';
import '../widgets/song_tile.dart';
import 'player_screen.dart';

/// Instant Search and Filter Screen for local Dynamics library
class SearchScreen extends StatefulWidget {
  final bool embeddedDesktop;

  const SearchScreen({super.key, this.embeddedDesktop = false});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();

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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final player = context.watch<PlayerProvider>();

    if (widget.embeddedDesktop) {
      return _buildDesktopResults(context, library);
    }

    return Scaffold(
      backgroundColor: DynamicsTheme.nearBlack,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Search Input Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Search',
                    style: TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Pill Search Input Container
                  Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: DynamicsTheme.midDark,
                      borderRadius: DynamicsTheme.radiusPill,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14.0),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.search_rounded,
                          color: DynamicsTheme.textMuted,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            style: const TextStyle(
                              color: DynamicsTheme.textBase,
                              fontSize: 14,
                            ),
                            cursorColor: DynamicsTheme.spotifyGreen,
                            decoration: const InputDecoration(
                              hintText: 'What do you want to listen to?',
                              hintStyle: TextStyle(
                                color: DynamicsTheme.textMuted,
                                fontSize: 14,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                            ),
                            onChanged: (val) => library.setSearchQuery(val),
                          ),
                        ),
                        if (_searchController.text.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              _searchController.clear();
                              library.setSearchQuery('');
                            },
                            child: const Icon(
                              Icons.close_rounded,
                              color: DynamicsTheme.textMuted,
                              size: 20,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Search Results or Prompt
            Expanded(
              child: library.searchQuery.isEmpty
                  ? _buildInitialSearchPrompt()
                  : library.songs.isEmpty
                      ? _buildNoResults()
                      : ListView.builder(
                          itemCount: library.songs.length,
                          itemBuilder: (context, index) {
                            final song = library.songs[index];
                            final isCurrent = player.currentSong?.id == song.id;

                            return SongTile(
                              song: song,
                              isCurrent: isCurrent,
                              isPlaying: player.isPlaying,
                              onTap: () {
                                if (isCurrent) {
                                  _openFullPlayer(context);
                                } else {
                                  player.playSong(song, contextQueue: library.songs, contextTitle: 'Search');
                                }
                              },
                              onToggleFavorite: () => library.toggleFavorite(song.id),
                              onDelete: () => library.deleteSong(song.id),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopResults(BuildContext context, LibraryProvider library) {
    final query = library.searchQuery.trim().toLowerCase();
    final desktop = DesktopShellScope.maybeOf(context);

    if (query.isEmpty) {
      return Center(child: _buildInitialSearchPrompt());
    }

    final matchingArtists = library.artists
        .where((a) => a.name.toLowerCase().contains(query))
        .take(8)
        .toList();
    final matchingSongs = library.songs;

    if (matchingArtists.isEmpty && matchingSongs.isEmpty) {
      return Center(child: _buildNoResults());
    }

    return CustomScrollView(
      slivers: [
        if (matchingArtists.isNotEmpty) ...[
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(28, 22, 28, 12),
              child: Text(
                'Artists',
                style: TextStyle(
                  color: DynamicsTheme.textBase,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 176,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 28),
                itemCount: matchingArtists.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final artist = matchingArtists[index];
                  return SizedBox(
                    width: 136,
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
                                size: 96,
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
        if (matchingSongs.isNotEmpty) ...[
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(28, 22, 28, 10),
              child: Text(
                'Songs',
                style: TextStyle(
                  color: DynamicsTheme.textBase,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: DesktopTrackTable(
              songs: matchingSongs,
              contextTitle: 'Search',
              onDelete: (s) => library.deleteSong(s.id),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }

  Widget _buildInitialSearchPrompt() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.manage_search_rounded,
            size: 56,
            color: DynamicsTheme.borderGray,
          ),
          SizedBox(height: 14),
          Text(
            'Search Your Library',
            style: TextStyle(
              color: DynamicsTheme.textBase,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Find songs by title, artist, or album',
            style: TextStyle(
              color: DynamicsTheme.textMuted,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoResults() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 48,
            color: DynamicsTheme.textMuted,
          ),
          SizedBox(height: 14),
          Text(
            'No matching tracks found',
            style: TextStyle(
              color: DynamicsTheme.textBase,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Try searching with a different term',
            style: TextStyle(
              color: DynamicsTheme.textMuted,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
