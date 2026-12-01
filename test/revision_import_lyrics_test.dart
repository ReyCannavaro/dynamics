import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dynamics/models/song.dart';
import 'package:dynamics/providers/library_provider.dart';
import 'package:dynamics/services/lyrics_service.dart';
import 'package:dynamics/services/storage_service.dart';
import 'package:dynamics/ui/widgets/import_progress_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dynamics_revision_test_');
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

  group('LyricsService Spotify/Downloader Resilience Tests', () {
    test('cleanSearchTitle and extractPrimaryArtist strip Spotify/YT noise cleanly', () {
      expect(
        LyricsService.cleanSearchTitle('Kalah Lagi (feat. Someone) - Remastered 2023'),
        'Kalah Lagi',
      );
      expect(
        LyricsService.cleanSearchTitle('Evaluasi [Official Music Video]'),
        'Evaluasi',
      );
      expect(
        LyricsService.extractPrimaryArtist('Biru Baru, Feby Putri'),
        'Biru Baru',
      );
      expect(
        LyricsService.extractPrimaryArtist('Hindia - Topic'),
        'Hindia',
      );
      expect(
        LyricsService.extractPrimaryArtist('Unknown Artist'),
        '',
      );
    });

    test('Falls back to /api/get without album_name when Spotify album tag causes 404', () async {
      final requestedUris = <Uri>[];
      final mockClient = MockClient((request) async {
        requestedUris.add(request.url);
        if (request.url.path.endsWith('/api/get') &&
            request.url.queryParameters.containsKey('album_name')) {
          return http.Response('{"message":"Track not found"}', 404);
        }
        if (request.url.path.endsWith('/api/get') &&
            !request.url.queryParameters.containsKey('album_name') &&
            request.url.queryParameters['track_name'] == 'Kalah Lagi' &&
            request.url.queryParameters['artist_name'] == 'Biru Baru') {
          return http.Response(
            jsonEncode({
              'id': 23514140,
              'trackName': 'Kalah Lagi',
              'artistName': 'Biru Baru',
              'albumName': 'BIRU',
              'duration': 284,
              'syncedLyrics': '[00:25.60] Beradu impian dengan orang sekitarku',
              'plainLyrics': 'Beradu impian dengan orang sekitarku',
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      const spotifySong = Song(
        id: 'spotify_kalah_lagi',
        title: 'Kalah Lagi',
        artist: 'Biru Baru',
        album: 'Kalah Lagi (Single)',
        durationMs: 283000,
        filePath: '/music/Kalah Lagi.mp3',
      );

      final result = await LyricsService.instance.getLyrics(
        spotifySong,
        client: mockClient,
        forceRefresh: true,
      );

      expect(result, '[00:25.60] Beradu impian dengan orang sekitarku');
      expect(requestedUris.length, 2);
      expect(requestedUris[0].queryParameters['album_name'], 'Kalah Lagi (Single)');
      expect(requestedUris[1].queryParameters.containsKey('album_name'), isFalse);
      expect(storage.getCachedLyrics(spotifySong.id), result);
    });

    test('Falls back to /api/search when /api/get 404s due to duration/featuring mismatch', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/api/get')) {
          return http.Response('Not found', 404);
        }
        if (request.url.path.endsWith('/api/search')) {
          return http.Response(
            jsonEncode([
              {
                'trackName': 'Kalah Lagi (Live Acoustic)',
                'artistName': 'Other Artist',
                'duration': 360,
                'plainLyrics': 'Wrong song',
              },
              {
                'trackName': 'Kalah Lagi',
                'artistName': 'Biru Baru',
                'duration': 284,
                'plainLyrics': 'Plain only',
              },
              {
                'trackName': 'Kalah Lagi',
                'artistName': 'Biru Baru',
                'duration': 284,
                'syncedLyrics': '[01:14.36] Hari ini aku kalah lagi',
                'plainLyrics': 'Hari ini aku kalah lagi',
              },
            ]),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      const song = Song(
        id: 'spotify_kalah_lagi_feat',
        title: 'Kalah Lagi (feat. Guest) - Single Version',
        artist: 'Biru Baru, Guest',
        album: 'BIRU BARU',
        durationMs: 0, // e.g. missing from audiotags
        filePath: '/music/kalah_lagi.m4a',
      );

      final result = await LyricsService.instance.getLyrics(
        song,
        fallbackDurationMs: 280000, // 4s offset from LRCLIB
        client: mockClient,
        forceRefresh: true,
      );

      expect(result, '[01:14.36] Hari ini aku kalah lagi');
      expect(storage.getCachedLyrics(song.id), result);
    });

    test('Reads adjacent .lrc sidecar file offline before making HTTP calls', () async {
      final audioPath = '${tempDir.path}${Platform.pathSeparator}track.mp3';
      final lrcPath = '${tempDir.path}${Platform.pathSeparator}track.lrc';
      await File(audioPath).writeAsBytes([1, 2, 3]);
      await File(lrcPath).writeAsString('[00:01.00] Sidecar lyric line');

      var httpCalled = false;
      final mockClient = MockClient((_) async {
        httpCalled = true;
        return http.Response('', 500);
      });

      final song = Song(
        id: 'sidecar_song_1',
        title: 'Track',
        artist: 'Artist',
        album: 'Album',
        durationMs: 180000,
        filePath: audioPath,
      );

      final result = await LyricsService.instance.getLyrics(
        song,
        client: mockClient,
      );

      expect(httpCalled, isFalse);
      expect(result, '[00:01.00] Sidecar lyric line');
    });
  });

  group('LibraryProvider Real Import Progress & Folder Validation Tests', () {
    test('importDirectoryPath emits real scanning/importing/completed phases and skips duplicates', () async {
      final musicDir = Directory('${tempDir.path}${Platform.pathSeparator}my_music');
      await musicDir.create();
      await File('${musicDir.path}${Platform.pathSeparator}Artist A - Song One.mp3').writeAsBytes([]);
      await File('${musicDir.path}${Platform.pathSeparator}Artist B - Song Two.flac').writeAsBytes([]);
      await File('${musicDir.path}${Platform.pathSeparator}cover.jpg').writeAsBytes([]);

      final library = LibraryProvider(storageService: storage);
      final observedPhases = <ImportPhase>[];
      library.addListener(() {
        observedPhases.add(library.importProgress.phase);
      });

      final firstImported = await library.importDirectoryPath(musicDir.path);
      expect(firstImported, 2);
      expect(library.totalSongsCount, 2);
      expect(observedPhases, containsAllInOrder([ImportPhase.scanning, ImportPhase.importing, ImportPhase.completed]));
      expect(library.importProgress.importedCount, 2);
      expect(library.importProgress.totalCount, 2);
      expect(library.importProgress.message, contains('2'));

      // Re-import same folder: skips existing tracks cleanly
      final secondImported = await library.importDirectoryPath(musicDir.path);
      expect(secondImported, 0);
      expect(library.totalSongsCount, 2);
      expect(library.importProgress.phase, ImportPhase.completed);
      expect(library.importProgress.skippedCount, 2);
    });

    test('importDirectoryPath validates empty audio folder and missing folder cleanly', () async {
      final emptyDir = Directory('${tempDir.path}${Platform.pathSeparator}empty_folder');
      await emptyDir.create();
      await File('${emptyDir.path}${Platform.pathSeparator}readme.txt').writeAsString('hi');

      final library = LibraryProvider(storageService: storage);

      final emptyResult = await library.importDirectoryPath(emptyDir.path);
      expect(emptyResult, 0);
      expect(library.importProgress.phase, ImportPhase.completed);
      expect(library.importProgress.message, contains('Tidak ada file audio'));

      final missingResult = await library.importDirectoryPath('${tempDir.path}${Platform.pathSeparator}nope');
      expect(missingResult, 0);
      expect(library.importProgress.phase, ImportPhase.failed);
      expect(library.importProgress.message, contains('tidak ditemukan'));
    });

    testWidgets('ImportProgressCard renders scanning and importing progress cleanly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ImportProgressCard(
                  progress: ImportProgress(
                    phase: ImportPhase.scanning,
                    discoveredCount: 14,
                  ),
                ),
                ImportProgressCard(
                  progress: ImportProgress(
                    phase: ImportPhase.importing,
                    processedCount: 3,
                    totalCount: 10,
                    importedCount: 2,
                    skippedCount: 1,
                    currentFileName: 'Kalah Lagi.mp3',
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Scanning Folder...'), findsOneWidget);
      expect(find.text('14 audio files discovered'), findsOneWidget);
      expect(find.text('Importing Songs (3/10)'), findsOneWidget);
      expect(find.text('30%'), findsOneWidget);
      expect(find.text('Kalah Lagi.mp3'), findsOneWidget);
      expect(find.text('Added: 2  •  Skipped: 1'), findsOneWidget);
    });
  });
}
