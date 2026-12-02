import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../services/audio_player_service.dart';
import '../widgets/desktop_player_bar.dart';
import '../widgets/dynamics_logo.dart';
import '../widgets/mini_player.dart';
import 'home_screen.dart';
import 'search_screen.dart';
import 'queue_screen.dart';
import 'profile_screen.dart';
import 'player_screen.dart';
import 'playlist_detail_screen.dart';

/// Main navigation scaffold adapting between Mobile bottom nav and Spotify Desktop sidebar + bar
class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  /// Viewport width at which the UI transitions to Spotify Desktop layout.
  static const double desktopBreakpoint = 840.0;

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _currentIndex = 0;
  String? _lastShownPlaybackError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(AudioPlayerService.instance.requestNotificationPermission());
    });
  }

  final List<Widget> _screens = const [
    HomeScreen(),
    SearchScreen(),
    QueueScreen(),
    ProfileScreen(),
  ];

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

  Widget _buildDesktopSidebar(BuildContext context) {
    final playlists = context.watch<PlaylistProvider>().playlists;
    const navItems = [
      (icon: Icons.home_outlined, activeIcon: Icons.home_filled, label: 'Library'),
      (icon: Icons.search_outlined, activeIcon: Icons.search_rounded, label: 'Search'),
      (icon: Icons.queue_music_outlined, activeIcon: Icons.queue_music_rounded, label: 'Queue'),
      (icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'Profile'),
    ];

    return SizedBox(
      width: 244,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            right: BorderSide(color: DynamicsTheme.darkCard, width: 1),
          ),
        ),
        child: Material(
          color: const Color(0xFF0A0A0A),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 16, 16),
                child: DynamicsLogo(fontSize: 20),
              ),
              for (int i = 0; i < navItems.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  child: Material(
                    color: _currentIndex == i ? DynamicsTheme.darkSurface : Colors.transparent,
                    borderRadius: DynamicsTheme.radiusSmall,
                    child: ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusSmall),
                      leading: Icon(
                        _currentIndex == i ? navItems[i].activeIcon : navItems[i].icon,
                        color: _currentIndex == i ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                        size: 21,
                      ),
                      title: Text(
                        navItems[i].label,
                        style: TextStyle(
                          color: _currentIndex == i ? DynamicsTheme.textBase : DynamicsTheme.textMuted,
                          fontWeight: _currentIndex == i ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                      onTap: () => setState(() => _currentIndex = i),
                    ),
                  ),
                ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 16, 8),
                child: Text(
                  'YOUR PLAYLISTS',
                  style: TextStyle(
                    color: DynamicsTheme.textSubtle,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  children: [
                    ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusSmall),
                      leading: const Icon(Icons.favorite_rounded, color: DynamicsTheme.spotifyGreen, size: 18),
                      title: const Text(
                        'Liked Songs',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13, fontWeight: FontWeight.w600),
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
                    for (final pl in playlists)
                      ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusSmall),
                        leading: const Icon(Icons.queue_music_rounded, color: DynamicsTheme.textMuted, size: 18),
                        title: Text(
                          pl.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 13),
                        ),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PlaylistDetailScreen(playlistId: pl.id),
                            ),
                          );
                        },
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

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final currentSong = player.currentSong;
    final playbackError = player.playbackError;
    final isDesktop = MediaQuery.sizeOf(context).width >= MainScaffold.desktopBreakpoint;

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

    final Widget scaffold = isDesktop
        ? Scaffold(
            backgroundColor: DynamicsTheme.nearBlack,
            body: Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      _buildDesktopSidebar(context),
                      Expanded(
                        child: IndexedStack(
                          index: _currentIndex,
                          children: _screens,
                        ),
                      ),
                    ],
                  ),
                ),
                DesktopPlayerBar(
                  player: player,
                  onOpenFullPlayer: _openFullPlayer,
                  onOpenQueue: () => setState(() => _currentIndex = 2),
                ),
              ],
            ),
          )
        : Scaffold(
            backgroundColor: DynamicsTheme.nearBlack,
            body: Stack(
              children: [
                // Screen View Stack
                IndexedStack(
                  index: _currentIndex,
                  children: _screens,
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

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (!_isTypingInTextField() && player.currentSong != null) {
            player.togglePlayPause();
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
          setState(() => _currentIndex = 1);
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
