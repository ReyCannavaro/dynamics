import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:dynamics/core/color_extractor.dart';
import 'package:dynamics/core/theme.dart';
import 'package:dynamics/models/song.dart';
import 'package:dynamics/providers/library_provider.dart';
import 'package:dynamics/providers/player_provider.dart';
import 'package:dynamics/providers/playlist_provider.dart';
import 'package:dynamics/services/storage_service.dart';
import 'package:dynamics/ui/screens/artist_detail_screen.dart';
import 'package:dynamics/ui/screens/home_screen.dart';
import 'package:dynamics/ui/widgets/sleep_timer_sheet.dart';
import 'package:dynamics/ui/widgets/song_tile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    AlbumColorExtractor.clearCache();
    tempDir = await Directory.systemTemp.createTemp('dynamics_sprint1_test_');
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

  group('Feature 1: AlbumColorExtractor Tests', () {
    test('Normalizes bright vibrant RGBA pixels into contrast-safe dark backdrop', () {
      // Bright yellow-orange RGBA pixels (4 pixels)
      final rgba = Uint8List.fromList([
        255, 220, 40, 255,
        255, 210, 30, 255,
        250, 200, 20, 255,
        255, 230, 50, 255,
      ]);

      final result = AlbumColorExtractor.computeDominantColorFromRgba(rgba);
      final hsl = HSLColor.fromColor(result);

      expect(hsl.lightness, lessThanOrEqualTo(0.285));
      expect(hsl.lightness, greaterThanOrEqualTo(0.155));
      expect(hsl.saturation, lessThanOrEqualTo(0.655));
    });

    test('Returns darkSurface fallback when cover art bytes are null or empty', () async {
      final colorNull = await AlbumColorExtractor.extractDominantColor('empty_1', null);
      final colorEmpty = await AlbumColorExtractor.extractDominantColor('empty_2', Uint8List(0));

      expect(colorNull, DynamicsTheme.darkSurface);
      expect(colorEmpty, DynamicsTheme.darkSurface);
      expect(AlbumColorExtractor.getCachedColor('empty_1'), DynamicsTheme.darkSurface);
    });
  });

  group('Feature 2: Sleep Timer Tests', () {
    test('PlayerProvider manages timed sleep timer, end-of-track mode, and cancellation', () {
      final player = PlayerProvider(storageService: storage);

      expect(player.isSleepTimerActive, false);
      expect(player.sleepRemaining, isNull);

      player.setSleepTimer(const Duration(minutes: 15));
      expect(player.isSleepTimerActive, true);
      expect(player.stopAfterCurrentTrack, false);
      expect(player.formattedSleepRemaining, '15:00');

      player.setSleepAtEndOfTrack();
      expect(player.isSleepTimerActive, true);
      expect(player.stopAfterCurrentTrack, true);
      expect(player.sleepRemaining, isNull);
      expect(player.formattedSleepRemaining, 'End of track');

      player.cancelSleepTimer();
      expect(player.isSleepTimerActive, false);
      expect(player.stopAfterCurrentTrack, false);
      expect(player.sleepRemaining, isNull);

      player.dispose();
    });

    testWidgets('SleepTimerSheet renders options and activates selected preset', (tester) async {
      final player = PlayerProvider(storageService: storage);

      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => SleepTimerSheet.show(ctx),
                  child: const Text('Open Timer'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Timer'));
      await tester.pumpAndSettle();

      expect(find.text('Sleep Timer'), findsOneWidget);
      expect(find.text('15 minutes'), findsOneWidget);
      expect(find.text('End of track'), findsOneWidget);

      await tester.tap(find.text('15 minutes'));
      await tester.pumpAndSettle();

      expect(player.isSleepTimerActive, true);
      expect(player.formattedSleepRemaining, '15:00');

      player.dispose();
    });
  });

  group('Feature 3: Artists & Albums Hub Tests', () {
    test('LibraryProvider groups tracks by artists (including collabs) and albums', () async {
      const s1 = Song(
        id: 's1',
        title: 'Kalah Lagi',
        artist: 'Biru Baru',
        album: 'Kalah Lagi - Single',
        durationMs: 283000,
        filePath: '/a/1.mp3',
      );
      const s2 = Song(
        id: 's2',
        title: 'Menari Dengan Bebas',
        artist: 'Biru Baru, Feby Putri',
        album: 'Perayaan',
        durationMs: 240000,
        filePath: '/a/2.mp3',
      );
      const s3 = Song(
        id: 's3',
        title: 'Serana',
        artist: 'For Revenge',
        album: 'Perayaan',
        durationMs: 254000,
        filePath: '/a/3.mp3',
      );

      await storage.saveSongs([s1, s2, s3]);
      final library = LibraryProvider(storageService: storage);

      final artists = library.artists;
      expect(artists.first.name, 'Biru Baru');
      expect(artists.first.songs.length, 2);
      expect(artists.any((a) => a.name == 'Feby Putri' && a.songs.length == 1), true);
      expect(artists.any((a) => a.name == 'For Revenge' && a.songs.length == 1), true);

      final albums = library.albums;
      final sharedAlbum = albums.firstWhere((a) => a.name == 'Perayaan');
      expect(sharedAlbum.songs.length, 2);
      expect(sharedAlbum.artist, 'Various Artists');

      expect(LibraryProvider.formatTotalRuntime(3660000), '1 hr 1 min');
      expect(LibraryProvider.formatTotalRuntime(125000), '2 min 5 sec');
    });

    testWidgets('HomeScreen switches to Artists & Albums views and opens ArtistDetailScreen', (tester) async {
      const s1 = Song(
        id: 'h1',
        title: '33x',
        artist: 'Perunggu',
        album: 'Memorandum',
        durationMs: 434000,
        filePath: '/a/33x.mp3',
      );
      await tester.runAsync(() => storage.saveSongs([s1]));

      final library = LibraryProvider(storageService: storage);
      final player = PlayerProvider(storageService: storage);
      final playlists = PlaylistProvider(storage: storage);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<LibraryProvider>.value(value: library),
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
            ChangeNotifierProvider<PlaylistProvider>.value(value: playlists),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Switch to Artists filter chip
      await tester.tap(find.text('Artists'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('1 artist'), findsOneWidget);
      expect(find.text('Perunggu'), findsOneWidget);

      // Tap Artist row to open ArtistDetailScreen
      await tester.tap(find.text('Perunggu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(ArtistDetailScreen), findsOneWidget);
      expect(find.text('33x'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      player.dispose();
    });
  });

  group('Feature 4: Spotify Swipe Gestures Tests', () {
    testWidgets('Swiping SongTile right triggers onAddToQueue without removing tile', (tester) async {
      bool addedToQueue = false;
      const song = Song(
        id: 'swipe_1',
        title: 'Timur',
        artist: 'The Adams',
        album: 'Agterplaas',
        durationMs: 260000,
        filePath: '/music/timur.mp3',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SongTile(
              song: song,
              onTap: () {},
              onAddToQueue: () => addedToQueue = true,
            ),
          ),
        ),
      );

      // Drag right across the dismiss threshold
      await tester.drag(find.byType(SongTile), const Offset(300.0, 0.0));
      await tester.pumpAndSettle();

      expect(addedToQueue, true);
      expect(find.text('Timur'), findsOneWidget);
      expect(find.text('Added to queue: "Timur"'), findsOneWidget);
    });
  });
}
