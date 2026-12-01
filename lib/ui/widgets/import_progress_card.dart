import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../providers/library_provider.dart';

/// Displays real-time folder scanning, metadata extraction, and saving progress.
class ImportProgressCard extends StatelessWidget {
  final ImportProgress progress;

  const ImportProgressCard({
    super.key,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    if (!progress.isActive) {
      return const SizedBox.shrink();
    }

    final fraction = progress.fraction;
    final percentText = fraction != null ? '${(fraction * 100).round()}%' : null;

    final String title;
    final String subtitle;
    switch (progress.phase) {
      case ImportPhase.scanning:
        title = 'Scanning Folder...';
        subtitle = progress.discoveredCount > 0
            ? '${progress.discoveredCount} audio files discovered'
            : 'Looking for MP3, FLAC, M4A, WAV, AAC, OGG files';
        break;
      case ImportPhase.importing:
        title = 'Importing Songs (${progress.processedCount}/${progress.totalCount})';
        subtitle = progress.currentFileName.isNotEmpty
            ? progress.currentFileName
            : 'Extracting metadata & album art...';
        break;
      case ImportPhase.saving:
        title = 'Finalizing Library...';
        subtitle = 'Saving ${progress.importedCount} tracks for offline playback';
        break;
      case ImportPhase.idle:
      case ImportPhase.completed:
      case ImportPhase.failed:
        title = '';
        subtitle = '';
        break;
    }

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
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: DynamicsTheme.textBase,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (percentText != null)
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
            ],
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: DynamicsTheme.textMuted,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: DynamicsTheme.radiusFullPill,
            child: LinearProgressIndicator(
              value: progress.phase == ImportPhase.scanning
                  ? null
                  : (progress.phase == ImportPhase.saving ? 1.0 : fraction),
              minHeight: 5,
              backgroundColor: DynamicsTheme.midDark,
              valueColor: const AlwaysStoppedAnimation<Color>(DynamicsTheme.spotifyGreen),
            ),
          ),
          if (progress.phase == ImportPhase.importing &&
              (progress.importedCount > 0 || progress.skippedCount > 0)) ...[
            const SizedBox(height: 8),
            Text(
              'Added: ${progress.importedCount}  •  Skipped: ${progress.skippedCount}',
              style: const TextStyle(
                color: DynamicsTheme.textSubtle,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
