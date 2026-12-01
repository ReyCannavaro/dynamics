import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../providers/player_provider.dart';

/// Spotify-styled bottom sheet for configuring 5-band Equalizer presets and Playback Speed.
class EqualizerSheet extends StatelessWidget {
  const EqualizerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: DynamicsTheme.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const EqualizerSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final presets = [...PlayerProvider.eqPresets.keys, if (player.eqPreset == 'Custom') 'Custom'];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Bottom sheet drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: DynamicsTheme.borderGray,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // ==========================================
              // PLAYBACK SPEED SECTION
              // ==========================================
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Playback Speed',
                    style: TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: DynamicsTheme.spotifyGreen.withValues(alpha: 0.15),
                      borderRadius: DynamicsTheme.radiusPill,
                    ),
                    child: Text(
                      '${player.playbackSpeed.toStringAsFixed(player.playbackSpeed % 1 == 0 ? 1 : 2)}x',
                      style: const TextStyle(
                        color: DynamicsTheme.spotifyGreen,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: PlayerProvider.speedOptions.map((speed) {
                    final isSelected = (player.playbackSpeed - speed).abs() < 0.01;
                    final label = '${speed == 1.0 ? '1.0' : speed.toString().replaceAll(RegExp(r'\.?0+$'), '')}x';
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => player.setPlaybackSpeed(speed),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: isSelected ? DynamicsTheme.spotifyGreen : DynamicsTheme.midDark,
                            borderRadius: DynamicsTheme.radiusFullPill,
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: isSelected ? DynamicsTheme.nearBlack : DynamicsTheme.textBase,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),

              const SizedBox(height: 20),
              const Divider(color: DynamicsTheme.divider, height: 1),
              const SizedBox(height: 18),

              // ==========================================
              // CROSSFADE TRANSITION SECTION
              // ==========================================
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Crossfade',
                    style: TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: player.crossfadeSeconds > 0
                          ? DynamicsTheme.spotifyGreen.withValues(alpha: 0.15)
                          : DynamicsTheme.midDark,
                      borderRadius: DynamicsTheme.radiusPill,
                    ),
                    child: Text(
                      player.crossfadeSeconds == 0 ? 'Off' : '${player.crossfadeSeconds}s',
                      style: TextStyle(
                        color: player.crossfadeSeconds > 0
                            ? DynamicsTheme.spotifyGreen
                            : DynamicsTheme.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: PlayerProvider.crossfadeOptions.map((sec) {
                    final isSelected = player.crossfadeSeconds == sec;
                    final label = sec == 0 ? 'Off' : '${sec}s';
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => player.setCrossfadeSeconds(sec),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: isSelected ? DynamicsTheme.spotifyGreen : DynamicsTheme.midDark,
                            borderRadius: DynamicsTheme.radiusFullPill,
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: isSelected ? DynamicsTheme.nearBlack : DynamicsTheme.textBase,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),

              const SizedBox(height: 22),
              const Divider(color: DynamicsTheme.divider, height: 1),
              const SizedBox(height: 18),

              // ==========================================
              // EQUALIZER HEADER & TOGGLE
              // ==========================================
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Equalizer',
                    style: TextStyle(
                      color: DynamicsTheme.textBase,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => player.resetEqualizer(),
                        child: const Text(
                          'Reset',
                          style: TextStyle(
                            color: DynamicsTheme.textMuted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Switch(
                        value: player.eqEnabled,
                        activeThumbColor: DynamicsTheme.spotifyGreen,
                        activeTrackColor: DynamicsTheme.spotifyGreen.withValues(alpha: 0.35),
                        inactiveThumbColor: DynamicsTheme.textMuted,
                        inactiveTrackColor: DynamicsTheme.midDark,
                        onChanged: (val) => player.setEqEnabled(val),
                      ),
                    ],
                  ),
                ],
              ),

              if (!player.isEqualizerSupported)
                Container(
                  margin: const EdgeInsets.only(top: 4, bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: DynamicsTheme.midDark,
                    borderRadius: DynamicsTheme.radiusCard,
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 16, color: DynamicsTheme.textMuted),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Hardware audio effects activate automatically on Android devices.',
                          style: TextStyle(color: DynamicsTheme.textMuted, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 8),

              // ==========================================
              // PRESET CHIPS
              // ==========================================
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: presets.map((preset) {
                    final isSelected = player.eqPreset == preset;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: preset == 'Custom' ? null : () => player.applyEqPreset(preset),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: isSelected ? DynamicsTheme.spotifyGreen : DynamicsTheme.midDark,
                            borderRadius: DynamicsTheme.radiusFullPill,
                          ),
                          child: Text(
                            preset,
                            style: TextStyle(
                              color: isSelected ? DynamicsTheme.nearBlack : DynamicsTheme.textBase,
                              fontSize: 12,
                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),

              const SizedBox(height: 18),

              // ==========================================
              // 5-BAND VERTICAL EQ CONSOLE
              // ==========================================
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                decoration: BoxDecoration(
                  color: DynamicsTheme.nearBlack,
                  borderRadius: DynamicsTheme.radiusCard,
                  border: Border.all(color: DynamicsTheme.divider),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(player.eqBandGains.length, (i) {
                    final gain = player.eqBandGains[i];
                    final label = i < player.eqBandLabels.length ? player.eqBandLabels[i] : 'Band ${i + 1}';
                    final gainText = '${gain >= 0 ? '+' : ''}${gain.toStringAsFixed(1)}';

                    return Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            gainText,
                            style: TextStyle(
                              color: player.eqEnabled ? DynamicsTheme.spotifyGreen : DynamicsTheme.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 150,
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 4,
                                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                                  activeTrackColor: player.eqEnabled
                                      ? DynamicsTheme.spotifyGreen
                                      : DynamicsTheme.textMuted,
                                  inactiveTrackColor: DynamicsTheme.borderGray,
                                  thumbColor: DynamicsTheme.textBase,
                                ),
                                child: Slider(
                                  min: player.eqMinDb,
                                  max: player.eqMaxDb,
                                  value: gain.clamp(player.eqMinDb, player.eqMaxDb),
                                  onChanged: (val) => player.setEqBandGain(i, val),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            label,
                            style: const TextStyle(
                              color: DynamicsTheme.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
