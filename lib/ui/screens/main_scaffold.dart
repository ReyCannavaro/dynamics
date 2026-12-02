import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../services/audio_player_service.dart';
import '../widgets/desktop_library_sidebar.dart';
import '../widgets/desktop_player_bar.dart';
import '../widgets/desktop_queue_panel.dart';
import '../widgets/desktop_shell_scope.dart';
import '../widgets/desktop_top_bar.dart';
import '../widgets/desktop_track_detail_view.dart';
import '../widgets/mini_player.dart';
import 'artist_detail_screen.dart';
import 'home_screen.dart';
import 'lyrics_screen.dart';
import 'player_screen.dart';
import 'playlist_detail_screen.dart';
import 'profile_screen.dart';
import 'queue_screen.dart';
import 'search_screen.dart';

/// Main navigation scaffold adapting between Mobile bottom nav and Spotify Desktop 4-zone workspace.
class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  /// Viewport width at which the UI transitions to Spotify Desktop layout.
  static const double desktopBreakpoint = 840.0;

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  // Mobile bottom-tab index
  int _currentIndex = 0;
  String? _lastShownPlaybackError;

  // Desktop workspace state
  final List<DesktopRoute> _desktopHistory = [const DesktopRoute.home()];
  int _historyIndex = 0;
  DesktopLibraryMode _libraryMode = DesktopLibraryMode.compact;
  bool _isRightPanelOpen = true;
  bool _isLyricsOpen = false;
  final TextEditingController _desktopSearchController = TextEditingController();
  final FocusNode _desktopSearchFocusNode = FocusNode();

  final List<Widget> _mobileScreens = const [
    HomeScreen(),
    SearchScreen(),
    QueueScreen(),
    ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(AudioPlayerService.instance.requestNotificationPermission());
    });
  }

  @override
  void dispose() {
    _desktopSearchController.dispose();
    _desktopSearchFocusNode.dispose();
    super.dispose();
  }

  DesktopRoute get _currentDesktopRoute => _desktopHistory[_historyIndex];
  bool get _canGoBackDesktop => _historyIndex > 0;
  bool get _canGoForwardDesktop => _historyIndex < _desktopHistory.length - 1;

  void _navigateDesktop(DesktopRoute route) {
    setState(() {
      _isLyricsOpen = false;
      if (_currentDesktopRoute == route) {
        return;
      }
      if (_historyIndex < _desktopHistory.length - 1) {
        _desktopHistory.removeRange(_historyIndex + 1, _desktopHistory.length);
      }
      _desktopHistory.add(route);
      _historyIndex = _desktopHistory.length - 1;
    });
  }

  void _goBackDesktop() {
    if (!_canGoBackDesktop) return;
    setState(() {
      _isLyricsOpen = false;
      _historyIndex--;
    });
  }

  void _goForwardDesktop() {
    if (!_canGoForwardDesktop) return;
    setState(() {
      _isLyricsOpen = false;
      _historyIndex++;
    });
  }

  void _toggleLyricsDesktop(PlayerProvider player) {
    if (player.currentSong == null) return;
    setState(() {
      _isLyricsOpen = !_isLyricsOpen;
    });
  }

  void _openTrackDetailDesktop(Song song) {
    _navigateDesktop(DesktopRoute.track(song));
  }

  bool _isTypingInTextField() {
    final primary = FocusManager.instance.primaryFocus;
    final ctx = primary?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  void _openFullPlayer() {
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

  Widget _buildDesktopCenterContent(PlayerProvider player) {
    if (_isLyricsOpen && player.currentSong != null) {
      return LyricsScreen(
        song: player.currentSong!,
        embeddedDesktop: true,
        onCloseEmbedded: () => setState(() => _isLyricsOpen = false),
      );
    }

    final route = _currentDesktopRoute;
    switch (route.type) {
      case DesktopRouteType.home:
        return const HomeScreen(embeddedDesktop: true);
      case DesktopRouteType.search:
        return const SearchScreen(embeddedDesktop: true);
      case DesktopRouteType.playlist:
        return PlaylistDetailScreen(
          key: ValueKey('pl_${route.id}'),
          playlistId: route.id!,
          embeddedDesktop: true,
        );
      case DesktopRouteType.artist:
        return ArtistDetailScreen(
          key: ValueKey('artist_${route.id}'),
          title: route.id!,
          embeddedDesktop: true,
        );
      case DesktopRouteType.album:
        return ArtistDetailScreen(
          key: ValueKey('album_${route.id}'),
          title: route.id!,
          isAlbum: true,
          embeddedDesktop: true,
        );
      case DesktopRouteType.track:
        return DesktopTrackDetailView(
          key: ValueKey('track_${route.track?.id ?? route.id}'),
          initialSong: route.track!,
        );
      case DesktopRouteType.profile:
        return const ProfileScreen();
    }
  }

  Widget _buildDesktopScaffold(BuildContext context, PlayerProvider player, double width) {
    final route = _currentDesktopRoute;
    final currentSong = player.currentSong;

    // Keep sidebar and right queue panel responsive without squeezing center pane below ~380px
    final effectiveLibraryMode = (width < 1100 && _libraryMode == DesktopLibraryMode.expanded)
        ? DesktopLibraryMode.compact
        : _libraryMode;
    final showRightPanel = _isRightPanelOpen && width >= 1020;

    return DesktopShellScope(
      currentRoute: route,
      isLyricsOpen: _isLyricsOpen,
      isRightPanelOpen: showRightPanel,
      openPlaylist: (id) => _navigateDesktop(DesktopRoute.playlist(id)),
      openArtist: (name) => _navigateDesktop(DesktopRoute.artist(name)),
      openAlbum: (name) => _navigateDesktop(DesktopRoute.album(name)),
      openTrack: _openTrackDetailDesktop,
      openHome: () => _navigateDesktop(const DesktopRoute.home()),
      openSearch: () {
        _navigateDesktop(const DesktopRoute.search());
        _desktopSearchFocusNode.requestFocus();
      },
      openProfile: () => _navigateDesktop(const DesktopRoute.profile()),
      toggleLyrics: () => _toggleLyricsDesktop(player),
      toggleRightPanel: () => setState(() => _isRightPanelOpen = !_isRightPanelOpen),
      createPlaylist: () => HomeScreen.showCreatePlaylistDialog(context),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Column(
          children: [
            DesktopTopBar(
              canGoBack: _canGoBackDesktop,
              canGoForward: _canGoForwardDesktop,
              isHomeActive: !_isLyricsOpen && route.type == DesktopRouteType.home,
              isProfileActive: !_isLyricsOpen && route.type == DesktopRouteType.profile,
              searchFocusNode: _desktopSearchFocusNode,
              searchController: _desktopSearchController,
              onGoBack: _goBackDesktop,
              onGoForward: _goForwardDesktop,
              onOpenHome: () => _navigateDesktop(const DesktopRoute.home()),
              onOpenProfile: () => _navigateDesktop(const DesktopRoute.profile()),
              onSearchChanged: (value) {
                context.read<LibraryProvider>().setSearchQuery(value);
                if (value.isNotEmpty && route.type != DesktopRouteType.search) {
                  _navigateDesktop(const DesktopRoute.search());
                } else {
                  setState(() => _isLyricsOpen = false);
                }
              },
              onClearSearch: () {
                _desktopSearchController.clear();
                context.read<LibraryProvider>().setSearchQuery('');
                setState(() {});
              },
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    DesktopLibrarySidebar(
                      mode: effectiveLibraryMode,
                      activePlaylistId:
                          !_isLyricsOpen && route.type == DesktopRouteType.playlist
                              ? route.id
                              : null,
                      onModeChanged: (mode) => setState(() => _libraryMode = mode),
                      onSelectPlaylist: (id) =>
                          _navigateDesktop(DesktopRoute.playlist(id)),
                      onCreatePlaylist: () =>
                          HomeScreen.showCreatePlaylistDialog(context),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: DynamicsTheme.radiusCard,
                        child: Material(
                          color: DynamicsTheme.nearBlack,
                          child: _buildDesktopCenterContent(player),
                        ),
                      ),
                    ),
                    if (showRightPanel) ...[
                      const SizedBox(width: 8),
                      DesktopQueuePanel(
                        onClose: () => setState(() => _isRightPanelOpen = false),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            DesktopPlayerBar(
              player: player,
              isTrackDetailActive:
                  !_isLyricsOpen && route.type == DesktopRouteType.track,
              isLyricsOpen: _isLyricsOpen && currentSong != null,
              isQueueOpen: showRightPanel,
              onOpenTrackDetail: () {
                if (currentSong != null) {
                  _openTrackDetailDesktop(currentSong);
                }
              },
              onToggleLyrics: () => _toggleLyricsDesktop(player),
              onToggleQueue: () =>
                  setState(() => _isRightPanelOpen = !_isRightPanelOpen),
              onOpenFullPlayer: _openFullPlayer,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileScaffold(BuildContext context, PlayerProvider player) {
    final currentSong = player.currentSong;

    return Scaffold(
      backgroundColor: DynamicsTheme.nearBlack,
      body: Stack(
        children: [
          // Screen View Stack
          IndexedStack(
            index: _currentIndex,
            children: _mobileScreens,
          ),

          // Floating Mini Player docked above BottomNavigationBar
          if (currentSong != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: MiniPlayer(
                song: currentSong,
                isPlaying: player.isPlaying,
                isBuffering: player.isBuffering,
                progress: player.progress,
                onTap: _openFullPlayer,
                onPlayPause: () => player.togglePlayPause(),
                onToggleFavorite: () => player.toggleFavorite(),
              ),
            ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: DynamicsTheme.darkCard, width: 0.5),
          ),
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          backgroundColor: DynamicsTheme.darkSurface,
          selectedItemColor: DynamicsTheme.textBase,
          unselectedItemColor: DynamicsTheme.textMuted,
          selectedFontSize: 11,
          unselectedFontSize: 11,
          type: BottomNavigationBarType.fixed,
          onTap: (index) {
            setState(() {
              _currentIndex = index;
            });
          },
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home_filled),
              label: 'Library',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.search_outlined),
              activeIcon: Icon(Icons.search_rounded),
              label: 'Search',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.queue_music_outlined),
              activeIcon: Icon(Icons.queue_music_rounded),
              label: 'Queue',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline_rounded),
              activeIcon: Icon(Icons.person_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final playbackError = player.playbackError;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final isDesktop = viewportWidth >= MainScaffold.desktopBreakpoint;

    if (playbackError != null && playbackError != _lastShownPlaybackError) {
      _lastShownPlaybackError = playbackError;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              backgroundColor: DynamicsTheme.darkCard,
              behavior: SnackBarBehavior.floating,
              content: Text(
                playbackError,
                style: const TextStyle(color: DynamicsTheme.textBase),
              ),
              action: SnackBarAction(
                label: 'Retry',
                textColor: DynamicsTheme.spotifyGreen,
                onPressed: () {
                  player.clearPlaybackError();
                  player.play();
                },
              ),
            ),
          );
        player.clearPlaybackError();
        _lastShownPlaybackError = null;
      });
    }

    final scaffold = isDesktop
        ? _buildDesktopScaffold(context, player, viewportWidth)
        : _buildMobileScaffold(context, player);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (!_isTypingInTextField() && player.currentSong != null) {
            player.togglePlayPause();
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
          if (isDesktop) {
            _navigateDesktop(const DesktopRoute.search());
            _desktopSearchFocusNode.requestFocus();
          } else {
            setState(() => _currentIndex = 1);
          }
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (isDesktop && _isLyricsOpen) {
            setState(() => _isLyricsOpen = false);
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): () {
          if (player.currentSong != null) {
            player.next();
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () {
          if (player.currentSong != null) {
            player.previous();
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowUp, control: true): () {
          player.setVolume(player.volume + 0.1);
        },
        const SingleActivator(LogicalKeyboardKey.arrowDown, control: true): () {
          player.setVolume(player.volume - 0.1);
        },
      },
      child: Focus(
        autofocus: false,
        child: scaffold,
      ),
    );
  }
}
