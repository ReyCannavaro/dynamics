import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:dynamics/providers/player_provider.dart';
import 'package:dynamics/services/storage_service.dart';
import 'package:dynamics/ui/widgets/equalizer_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dynamics_sprint2_test_');
    storage = StorageService.instance;
    await storage.init(customPath: tempDir.path);
  });

  tearDown(() async {
    await storage.clearAll();
    await storage.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Sprint 2: Equalizer & Playback Speed Persistence Tests', () {
    test('StorageService persists and restores EQ & playback speed settings', () async {
      expect(storage.getEqEnabled(), false);
      expect(storage.getEqPreset(), 'Flat');
      expect(storage.getEqBands(), [0.0, 0.0, 0.0, 0.0, 0.0]);
      expect(storage.getPlaybackSpeed(), 1.0);

      await storage.setEqEnabled(true);
      await storage.setEqPreset('Rock');
      await storage.setEqBands([4.5, 2.0, -1.5, 3.0, 5.0]);
      await storage.setPlaybackSpeed(1.25);

      expect(storage.getEqEnabled(), true);
      expect(storage.getEqPreset(), 'Rock');
      expect(storage.getEqBands(), [4.5, 2.0, -1.5, 3.0, 5.0]);
      expect(storage.getPlaybackSpeed(), 1.25);
    });

    test('PlayerProvider updates, persists, and restores presets, custom bands, and speed', () async {
      final player = PlayerProvider(storageService: storage);

      expect(player.playbackSpeed, 1.0);
      expect(player.eqEnabled, false);
      expect(player.eqPreset, 'Flat');

      await player.setPlaybackSpeed(1.5);
      expect(player.playbackSpeed, 1.5);

      await player.applyEqPreset('Bass Boost');
      expect(player.eqEnabled, true);
      expect(player.eqPreset, 'Bass Boost');
      expect(player.eqBandGains, PlayerProvider.eqPresets['Bass Boost']);

      await player.setEqBandGain(2, 3.5);
      expect(player.eqPreset, 'Custom');
      expect(player.eqBandGains[2], 3.5);

      player.dispose();

      // Re-create provider to verify restoration from Hive
      final restoredPlayer = PlayerProvider(storageService: storage);
      expect(restoredPlayer.playbackSpeed, 1.5);
      expect(restoredPlayer.eqEnabled, true);
      expect(restoredPlayer.eqPreset, 'Custom');
      expect(restoredPlayer.eqBandGains[2], 3.5);

      await restoredPlayer.resetEqualizer();
      expect(restoredPlayer.eqPreset, 'Flat');
      expect(restoredPlayer.eqBandGains, [0.0, 0.0, 0.0, 0.0, 0.0]);

      restoredPlayer.dispose();
    });
  });

  group('Sprint 2: EqualizerSheet Widget Tests', () {
    testWidgets('EqualizerSheet renders speed pills, presets, 5 sliders, and updates state', (tester) async {
      final player = PlayerProvider(storageService: storage);

      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: const MaterialApp(
            home: Scaffold(
              body: EqualizerSheet(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Playback Speed'), findsOneWidget);
      expect(find.text('Equalizer'), findsOneWidget);
      expect(find.text('1.25x'), findsOneWidget);
      expect(find.text('Bass Boost'), findsOneWidget);
      expect(find.byType(Slider), findsNWidgets(5));

      await tester.runAsync(() async {
        await player.setPlaybackSpeed(1.25);
        await player.applyEqPreset('Rock');
      });
      await tester.pump();

      expect(player.playbackSpeed, 1.25);
      expect(player.eqPreset, 'Rock');
      expect(player.eqEnabled, true);

      await tester.pumpWidget(const SizedBox.shrink());
      player.dispose();
    });
  });
}
