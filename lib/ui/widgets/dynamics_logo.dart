import 'package:flutter/material.dart';
import '../../core/theme.dart';

/// Minimalist Spotify-grade wordmark logo: "dynamics." with vibrant green accent dot
class DynamicsLogo extends StatelessWidget {
  final double fontSize;
  final bool showTagline;
  final Color textColor;
  final Color dotColor;
  final MainAxisAlignment alignment;

  const DynamicsLogo({
    super.key,
    this.fontSize = 26.0,
    this.showTagline = false,
    this.textColor = DynamicsTheme.textBase,
    this.dotColor = DynamicsTheme.spotifyGreen,
    this.alignment = MainAxisAlignment.start,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alignment == MainAxisAlignment.center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: alignment,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'dynamics',
              style: TextStyle(
                color: textColor,
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.0,
                height: 1.0,
              ),
            ),
            Text(
              '.',
              style: TextStyle(
                color: dotColor,
                fontSize: fontSize * 1.15,
                fontWeight: FontWeight.w900,
                height: 1.0,
              ),
            ),
          ],
        ),
        if (showTagline) ...[
          const SizedBox(height: 6),
          Text(
            'AD-FREE OFFLINE MUSIC',
            style: TextStyle(
              color: DynamicsTheme.textMuted,
              fontSize: (fontSize * 0.38).clamp(10.0, 13.0),
              fontWeight: FontWeight.w700,
              letterSpacing: 2.0,
            ),
          ),
        ],
      ],
    );
  }
}
