import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../providers/library_provider.dart';

/// Displays real-time batch download progress when saving Cloud tracks for offline playback.
class OfflineDownloadCard extends StatelessWidget {
  final BatchDownloadProgress progress;
  final VoidCallback? onCancel;

  const OfflineDownloadCard({
    super.key,
    required this.progress,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    if (!progress.isActive) {
      return const SizedBox.shrink();
    }

    final fraction = progress.fraction;
    final percentText = '${(fraction * 100).round()}%';

    return Container(
      margin: const EdgeInsets.only(top: 12.0),
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        color: DynamicsTheme.darkSurface,
        borderRadius: DynamicsTheme.radiusCard,
        border: Border.all(
          color: DynamicsTheme.spotifyGreen.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  valueColor: AlwaysStoppedAnimation<Color>(DynamicsTheme.spotifyGreen),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Downloading Offline (${progress.completedCount}/${progress.totalCount})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: DynamicsTheme.textBase,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: DynamicsTheme.midDark,
                  borderRadius: DynamicsTheme.radiusFullPill,
                ),
                child: Text(
                  percentText,
                  style: const TextStyle(
                    color: DynamicsTheme.spotifyGreen,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (onCancel != null) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: onCancel,
                  child: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: DynamicsTheme.textMuted,
                  ),
                ),
              ],
            ],
          ),
          if (progress.currentTitle.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              progress.currentTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: DynamicsTheme.textMuted,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: DynamicsTheme.radiusFullPill,
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 5,
              backgroundColor: DynamicsTheme.midDark,
              valueColor: const AlwaysStoppedAnimation<Color>(DynamicsTheme.spotifyGreen),
            ),
          ),
        ],
      ),
    );
  }
}
