import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../models/song.dart';
import '../../providers/library_provider.dart';
import 'album_art_image.dart';
import 'dynamics_logo.dart';
import 'pill_button.dart';

/// Editorial Spotify-Wrapped-inspired summary card rendered for sharing as an image.
class WrappedShareCard extends StatelessWidget {
  final String displayName;
  final String? avatarPath;
  final String listeningTime;
  final int totalSongs;
  final List<Song> topTracks;
  final List<Song> allSongs;

  const WrappedShareCard({
    super.key,
    required this.displayName,
    this.avatarPath,
    required this.listeningTime,
    required this.totalSongs,
    required this.topTracks,
    required this.allSongs,
  });

  /// Computes the user's top artist weighted by play counts (or library presence fallback).
  String get topArtistName {
    if (allSongs.isEmpty) return 'No Artist Yet';

    final Map<String, int> playScores = {};
    final Map<String, int> trackCounts = {};

    for (final song in allSongs) {
      final primary = LibraryProvider.extractArtistNames(song.artist).first;
      playScores[primary] = (playScores[primary] ?? 0) + song.playCount;
      trackCounts[primary] = (trackCounts[primary] ?? 0) + 1;
    }

    final sortedByPlays = playScores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (sortedByPlays.isNotEmpty && sortedByPlays.first.value > 0) {
      return sortedByPlays.first.key;
    }

    final sortedByCount = trackCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sortedByCount.isNotEmpty ? sortedByCount.first.key : 'No Artist Yet';
  }

  @override
  Widget build(BuildContext context) {
    final top3 = topTracks.take(3).toList();
    final hasAvatar = avatarPath != null && File(avatarPath!).existsSync();

    return Container(
      width: 320,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: DynamicsTheme.radiusPanel,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF1D3B28),
            DynamicsTheme.nearBlack,
            Color(0xFF1A1A1A),
          ],
          stops: [0.0, 0.45, 1.0],
        ),
        border: Border.all(
          color: DynamicsTheme.spotifyGreen.withValues(alpha: 0.35),
          width: 1,
        ),
        boxShadow: DynamicsTheme.heavyShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Badge & Avatar
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: DynamicsTheme.midDark,
                backgroundImage: hasAvatar ? FileImage(File(avatarPath!)) : null,
                child: !hasAvatar
                    ? const Icon(Icons.person_rounded, color: DynamicsTheme.spotifyGreen, size: 20)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: DynamicsTheme.textBase,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Text(
                      'DYNAMICS WRAPPED',
                      style: TextStyle(
                        color: DynamicsTheme.spotifyGreen,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Stats Grid
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: DynamicsTheme.darkSurface.withValues(alpha: 0.85),
              borderRadius: DynamicsTheme.radiusCard,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'LISTENING TIME',
                        style: TextStyle(
                          color: DynamicsTheme.textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        listeningTime,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: DynamicsTheme.textBase,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 32, color: DynamicsTheme.divider),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'LIBRARY',
                      style: TextStyle(
                        color: DynamicsTheme.textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$totalSongs tracks',
                      style: const TextStyle(
                        color: DynamicsTheme.spotifyGreen,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Top Artist Highlight
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: DynamicsTheme.darkSurface.withValues(alpha: 0.85),
              borderRadius: DynamicsTheme.radiusCard,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TOP ARTIST',
                  style: TextStyle(
                    color: DynamicsTheme.textMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  topArtistName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: DynamicsTheme.textBase,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Top 3 Songs
          const Text(
            'TOP SONGS',
            style: TextStyle(
              color: DynamicsTheme.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          if (top3.isEmpty)
            const Text(
              'Start playing tracks to build your top ranking!',
              style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
            )
          else
            ...List.generate(top3.length, (i) {
              final song = top3[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 20,
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: DynamicsTheme.spotifyGreen,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    AlbumArtImage(
                      bytes: song.coverArtBytes,
                      size: 34,
                      borderRadius: DynamicsTheme.radiusSmall,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: DynamicsTheme.textBase,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: DynamicsTheme.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${song.playCount}x',
                      style: const TextStyle(
                        color: DynamicsTheme.spotifyGreen,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              );
            }),

          const SizedBox(height: 12),
          const Divider(color: DynamicsTheme.divider, height: 1),
          const SizedBox(height: 12),

          // Footer Branding
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: DynamicsLogo(fontSize: 16),
                ),
              ),
              SizedBox(width: 8),
              Text(
                '100% OFFLINE',
                style: TextStyle(
                  color: DynamicsTheme.textSubtle,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Interactive preview dialog that renders [WrappedShareCard] to a high-res PNG and shares it.
class WrappedShareDialog extends StatefulWidget {
  final WrappedShareCard card;

  const WrappedShareDialog({super.key, required this.card});

  static Future<void> show(BuildContext context, WrappedShareCard card) {
    return showDialog(
      context: context,
      builder: (_) => WrappedShareDialog(card: card),
    );
  }

  @override
  State<WrappedShareDialog> createState() => _WrappedShareDialogState();
}

class _WrappedShareDialogState extends State<WrappedShareDialog> {
  final GlobalKey _repaintKey = GlobalKey();
  bool _isSharing = false;

  Future<void> _shareAsPng() async {
    setState(() => _isSharing = true);
    try {
      final boundary = _repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;

      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();

      if (byteData == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/dynamics_wrapped.png');
      await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'My Dynamics Wrapped 🎧',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not share image: $e'),
            backgroundColor: DynamicsTheme.negativeRed,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              key: _repaintKey,
              child: widget.card,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PillButton(
                  label: 'Close',
                  variant: PillButtonVariant.dark,
                  onTap: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 12),
                PillButton(
                  label: _isSharing ? 'Exporting...' : 'Share Image',
                  icon: Icons.share_rounded,
                  variant: PillButtonVariant.primary,
                  onTap: _isSharing ? null : _shareAsPng,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
