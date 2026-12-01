import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../providers/player_provider.dart';

/// Spotify-styled bottom sheet allowing users to schedule an automatic playback sleep timer.
class SleepTimerSheet extends StatelessWidget {
  const SleepTimerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: DynamicsTheme.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const SleepTimerSheet(),
    );
  }

  static const List<(String, Duration)> _presets = [
    ('5 minutes', Duration(minutes: 5)),
    ('10 minutes', Duration(minutes: 10)),
    ('15 minutes', Duration(minutes: 15)),
    ('30 minutes', Duration(minutes: 30)),
    ('45 minutes', Duration(minutes: 45)),
    ('1 hour', Duration(hours: 1)),
  ];

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: DynamicsTheme.borderGray,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Sleep Timer',
                      style: TextStyle(
                        color: DynamicsTheme.textBase,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (player.isSleepTimerActive)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: DynamicsTheme.spotifyGreen.withValues(alpha: 0.15),
                          borderRadius: DynamicsTheme.radiusPill,
                        ),
                        child: Text(
                          player.formattedSleepRemaining,
                          style: const TextStyle(
                            color: DynamicsTheme.spotifyGreen,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              ..._presets.map((entry) {
                final (label, duration) = entry;
                return ListTile(
                  leading: const Icon(Icons.timer_outlined, color: DynamicsTheme.textMuted, size: 22),
                  title: Text(
                    label,
                    style: const TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onTap: () {
                    player.setSleepTimer(duration);
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Sleep timer set for $label'),
                        backgroundColor: DynamicsTheme.darkSurface,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                );
              }),
              ListTile(
                leading: Icon(
                  Icons.music_off_rounded,
                  color: player.stopAfterCurrentTrack ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                  size: 22,
                ),
                title: Text(
                  'End of track',
                  style: TextStyle(
                    color: player.stopAfterCurrentTrack ? DynamicsTheme.spotifyGreen : DynamicsTheme.textBase,
                    fontSize: 15,
                    fontWeight: player.stopAfterCurrentTrack ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                trailing: player.stopAfterCurrentTrack
                    ? const Icon(Icons.check_rounded, color: DynamicsTheme.spotifyGreen)
                    : null,
                onTap: () {
                  player.setSleepAtEndOfTrack();
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Playback will stop after this track'),
                      backgroundColor: DynamicsTheme.darkSurface,
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
              ),
              if (player.isSleepTimerActive)
                ListTile(
                  leading: const Icon(Icons.timer_off_outlined, color: DynamicsTheme.negativeRed, size: 22),
                  title: const Text(
                    'Turn off timer',
                    style: TextStyle(
                      color: DynamicsTheme.negativeRed,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    player.cancelSleepTimer();
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Sleep timer cancelled'),
                        backgroundColor: DynamicsTheme.darkSurface,
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
