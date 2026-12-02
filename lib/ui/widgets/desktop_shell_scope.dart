import 'package:flutter/material.dart';

import '../../models/song.dart';

/// Destinations rendered inside the desktop center workspace without covering the shell.
enum DesktopRouteType {
  home,
  search,
  playlist,
  artist,
  album,
  track,
  profile,
}

/// Immutable route entry for the desktop workspace history stack (< / > navigation).
class DesktopRoute {
  final DesktopRouteType type;
  final String? id;
  final Song? track;

  const DesktopRoute._({
    required this.type,
    this.id,
    this.track,
  });

  const DesktopRoute.home() : this._(type: DesktopRouteType.home);
  const DesktopRoute.search() : this._(type: DesktopRouteType.search);
  const DesktopRoute.playlist(String playlistId)
      : this._(type: DesktopRouteType.playlist, id: playlistId);
  const DesktopRoute.artist(String artistName)
      : this._(type: DesktopRouteType.artist, id: artistName);
  const DesktopRoute.album(String albumName)
      : this._(type: DesktopRouteType.album, id: albumName);
  DesktopRoute.track(Song song)
      : this._(type: DesktopRouteType.track, id: song.id, track: song);
  const DesktopRoute.profile() : this._(type: DesktopRouteType.profile);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DesktopRoute && other.type == type && other.id == id;
  }

  @override
  int get hashCode => Object.hash(type, id);
}

/// Inherited coordinator allowing screens and song tiles inside the desktop shell
/// to push playlist, artist, album, and track details inside the center pane.
class DesktopShellScope extends InheritedWidget {
  final DesktopRoute currentRoute;
  final bool isLyricsOpen;
  final bool isRightPanelOpen;
  final void Function(String playlistId) openPlaylist;
  final void Function(String artistName) openArtist;
  final void Function(String albumName) openAlbum;
  final void Function(Song song) openTrack;
  final VoidCallback openHome;
  final VoidCallback openSearch;
  final VoidCallback openProfile;
  final VoidCallback toggleLyrics;
  final VoidCallback toggleRightPanel;
  final VoidCallback createPlaylist;

  const DesktopShellScope({
    super.key,
    required this.currentRoute,
    required this.isLyricsOpen,
    required this.isRightPanelOpen,
    required this.openPlaylist,
    required this.openArtist,
    required this.openAlbum,
    required this.openTrack,
    required this.openHome,
    required this.openSearch,
    required this.openProfile,
    required this.toggleLyrics,
    required this.toggleRightPanel,
    required this.createPlaylist,
    required super.child,
  });

  static DesktopShellScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<DesktopShellScope>();
  }

  @override
  bool updateShouldNotify(covariant DesktopShellScope oldWidget) {
    return currentRoute != oldWidget.currentRoute ||
        isLyricsOpen != oldWidget.isLyricsOpen ||
        isRightPanelOpen != oldWidget.isRightPanelOpen;
  }
}
