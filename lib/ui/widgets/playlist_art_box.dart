import 'dart:io';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/playlist.dart';
import '../../models/song.dart';
import 'album_art_image.dart';

/// Unified playlist artwork tile used across library sidebar, quick picks, and headers.
class PlaylistArtBox extends StatelessWidget {
  final Playlist playlist;
  final List<Song> songs;
  final bool isLikedSongs;
  final double size;
  final BorderRadius? borderRadius;

  const PlaylistArtBox({
    super.key,
    required this.playlist,
    required this.songs,
    this.isLikedSongs = false,
    this.size = 48,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(6);
    final hasCustomCover =
        playlist.coverPath != null && File(playlist.coverPath!).existsSync();

    if (hasCustomCover) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.file(
          File(playlist.coverPath!),
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }

    if (isLikedSongs) {
      return ClipRRect(
        borderRadius: radius,
        child: Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF450AF5), Color(0xFF8E8EE5)],
            ),
          ),
          child: Center(
            child: Icon(
              Icons.favorite_rounded,
              color: Colors.white,
              size: size * 0.44,
            ),
          ),
        ),
      );
    }

    final firstWithArt = songs.cast<Song?>().firstWhere(
          (s) =>
              s != null &&
              ((s.coverArtBytes != null && s.coverArtBytes!.isNotEmpty) ||
                  (s.remoteCoverUrl != null && s.remoteCoverUrl!.isNotEmpty)),
          orElse: () => null,
        );

    if (firstWithArt != null) {
      return AlbumArtImage(
        bytes: firstWithArt.coverArtBytes,
        imageUrl: firstWithArt.remoteCoverUrl,
        size: size,
        borderRadius: radius,
      );
    }

    return ClipRRect(
      borderRadius: radius,
      child: Container(
        width: size,
        height: size,
        color: DynamicsTheme.midDark,
        child: Center(
          child: Icon(
            Icons.music_note_rounded,
            color: DynamicsTheme.textMuted,
            size: size * 0.46,
          ),
        ),
      ),
    );
  }
}
