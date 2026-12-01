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
    tempDir = await Directory.systemTemp.createTemp('dynamics_sprint4_test_');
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

  group('Sprint 4: Crossfade Engine Tests', () {
    test('StorageService persists and restores crossfade seconds', () async {
      expect(storage.getCrossfadeSeconds(), 0);
      await storage.setCrossfadeSeconds(6);
      expect(storage.getCrossfadeSeconds(), 6);
    });

    test('PlayerProvider persists crossfade setting and guards trigger conditions', () async {
      final player = PlayerProvider(storageService: storage);

      expect(player.crossfadeSeconds, 0);
      expect(
        player.shouldTriggerCrossfade(const Duration(seconds: 195), const Duration(seconds: 200)),
        false,
      );

      await player.setCrossfadeSeconds(4);
      expect(player.crossfadeSeconds, 4);
      // Still false when not playing or queue empty
      expect(
        player.shouldTriggerCrossfade(const Duration(seconds: 197), const Duration(seconds: 200)),
        false,
      );

      player.dispose();

      final restored = PlayerProvider(storageService: storage);
      expect(restored.crossfadeSeconds, 4);
      restored.dispose();
    });

    testWidgets('EqualizerSheet displays Crossfade chips and updates selection', (tester) async {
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

      expect(find.text('Crossfade'), findsOneWidget);
      expect(find.text('4s'), findsOneWidget);
      expect(find.text('10s'), findsOneWidget);

      await tester.runAsync(() async {
        await player.setCrossfadeSeconds(6);
      });
      await tester.pump();

      expect(player.crossfadeSeconds, 6);

      await tester.pumpWidget(const SizedBox.shrink());
      player.dispose();
    });
  });
}
