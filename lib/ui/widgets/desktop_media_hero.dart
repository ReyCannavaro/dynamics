import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Shared Spotify Desktop horizontal gradient hero banner used by Playlist,
/// Artist/Album, and Track detail views inside the center workspace.
class DesktopMediaHero extends StatelessWidget {
  final Color accentColor;
  final Widget artwork;
  final String typeLabel;
  final String title;
  final Widget subtitle;
  final VoidCallback? onArtworkTap;

  const DesktopMediaHero({
    super.key,
    required this.accentColor,
    required this.artwork,
    required this.typeLabel,
    required this.title,
    required this.subtitle,
    this.onArtworkTap,
  });

  @override
  Widget build(BuildContext context) {
    final gradientTop = Color.lerp(accentColor, const Color(0xFF282828), 0.25) ??
        const Color(0xFF282828);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            gradientTop,
            Color.lerp(gradientTop, DynamicsTheme.nearBlack, 0.72) ??
                DynamicsTheme.nearBlack,
            DynamicsTheme.nearBlack,
          ],
          stops: const [0.0, 0.7, 1.0],
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          MouseRegion(
            cursor: onArtworkTap != null
                ? SystemMouseCursors.click
                : MouseCursor.defer,
            child: GestureDetector(
              onTap: onArtworkTap,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: DynamicsTheme.radiusCard,
                  boxShadow: DynamicsTheme.heavyShadow,
                ),
                child: artwork,
              ),
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  typeLabel,
                  style: const TextStyle(
                    color: DynamicsTheme.textBase,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: DynamicsTheme.textBase,
                    fontSize: 40,
                    height: 1.08,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.2,
                  ),
                ),
                const SizedBox(height: 14),
                subtitle,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
