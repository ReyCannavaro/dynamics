import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';
import 'package:dynamics/models/song.dart';
import 'package:dynamics/providers/library_provider.dart';
import 'package:dynamics/providers/player_provider.dart';
import 'package:dynamics/services/audio_player_service.dart';
import 'package:dynamics/services/cloud_sync_service.dart';
import 'package:dynamics/services/storage_service.dart';
import 'package:dynamics/ui/widgets/mini_player.dart';
import 'package:dynamics/ui/widgets/song_tile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dynamics_cloud_test_');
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

  group('Song Cloud/Offline Model Tests', () {
    test('Tracks isCloudTrack, isDownloadedLocally, isStreamOnly and serializes cleanly', () {
      const streamSong = Song(
        id: 'cloud_abc',
        cloudId: 'abc',
        title: 'Timur',
        artist: 'The Adams',
        album: 'Agterplaas',
        durationMs: 215000,
        filePath: '',
        remoteUrl: 'https://dynamics-cloud-api.dynamics-rey.workers.dev/stream/abc',
        remoteCoverUrl: 'https://dynamics-cloud-api.dynamics-rey.workers.dev/cover/abc',
      );

      expect(streamSong.isCloudTrack, isTrue);
      expect(streamSong.isDownloadedLocally, isFalse);
      expect(streamSong.isStreamOnly, isTrue);

      final roundtrip = Song.fromMap(streamSong.toMap());
      expect(roundtrip.cloudId, 'abc');
      expect(roundtrip.remoteUrl, streamSong.remoteUrl);
      expect(roundtrip.remoteCoverUrl, streamSong.remoteCoverUrl);

      final downloaded = streamSong.copyWith(filePath: '/storage/timur.mp3');
      expect(downloaded.isCloudTrack, isTrue);
      expect(downloaded.isDownloadedLocally, isTrue);
      expect(downloaded.isStreamOnly, isFalse);
    });
  });

  group('CloudSyncService & LibraryProvider Integration Tests', () {
    test('fetchCloudTracks parses D1 catalog, caches lyrics, and downloadCloudTrack saves offline audio', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/tracks') {
          return http.Response(
            jsonEncode({
              'ok': true,
              'tracks': [
                {
                  'id': 'track_001',
                  'title': 'Kalah Lagi',
                  'artist': 'Biru Baru',
                  'album': 'BIRU',
                  'durationMs': 284000,
                  'lyrics': '[00:25.60] Beradu impian',
                  'streamUrl': 'https://dynamics-cloud-api.dynamics-rey.workers.dev/stream/track_001',
                  'coverUrl': 'https://dynamics-cloud-api.dynamics-rey.workers.dev/cover/track_001',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/stream/track_001') {
          return http.Response.bytes(
            [1, 2, 3, 4, 5, 6],
            200,
            headers: {'content-type': 'audio/mpeg', 'content-length': '6'},
          );
        }
        if (request.url.path == '/cover/track_001') {
          return http.Response.bytes([9, 8, 7], 200);
        }
        return http.Response('Not found', 404);
      });

      final tracks = await CloudSyncService.instance.fetchCloudTracks(client: mockClient);
      expect(tracks.length, 1);
      expect(tracks.first.id, 'cloud_track_001');
      expect(tracks.first.isStreamOnly, isTrue);
      expect(storage.getCachedLyrics('cloud_track_001'), '[00:25.60] Beradu impian');

      final progressEvents = <double>[];
      final downloaded = await CloudSyncService.instance.downloadCloudTrack(
        tracks.first,
        targetDirOverride: tempDir,
        client: mockClient,
        onProgress: progressEvents.add,
      );

      expect(downloaded.isDownloadedLocally, isTrue);
      expect(File(downloaded.filePath).existsSync(), isTrue);
      expect(File(downloaded.filePath).readAsBytesSync(), [1, 2, 3, 4, 5, 6]);
      expect(downloaded.coverArtBytes, [9, 8, 7]);
      expect(progressEvents.last, 1.0);
    });

    test('syncCloudLibrary merges with existing local tracks and preserves favorites/playCount', () async {
      const localSong = Song(
        id: 'local_1',
        title: 'Kalah Lagi',
        artist: 'Biru Baru',
        album: 'BIRU',
        durationMs: 283000,
        filePath: '/music/kalah_lagi.mp3',
        playCount: 12,
        isFavorite: true,
      );
      await storage.saveSong(localSong);

      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'ok': true,
            'tracks': [
              {
                'id': 'kalah_1',
                'title': 'Kalah Lagi',
                'artist': 'Biru Baru',
                'album': 'BIRU',
                'durationMs': 284000,
                'streamUrl': 'https://dynamics-cloud-api.dynamics-rey.workers.dev/stream/kalah_1',
              },
              {
                'id': 'timur_2',
                'title': 'Timur',
                'artist': 'The Adams',
                'album': 'Agterplaas',
                'durationMs': 220000,
                'streamUrl': 'https://dynamics-cloud-api.dynamics-rey.workers.dev/stream/timur_2',
              },
            ],
          }),
          200,
        );
      });

      final library = LibraryProvider(storageService: storage);
      final added = await library.syncCloudLibrary(silent: false, httpClient: mockClient);

      expect(added, 1); // timur_2 added, kalah_1 merged with existing local_1
      expect(library.totalSongsCount, 2);

      final mergedLocal = library.songs.firstWhere((s) => s.id == 'local_1');
      expect(mergedLocal.playCount, 12);
      expect(mergedLocal.isFavorite, isTrue);
      expect(mergedLocal.isDownloadedLocally, isTrue);
      expect(mergedLocal.isCloudTrack, isTrue);

      final streamTrack = library.songs.firstWhere((s) => s.cloudId == 'timur_2');
      expect(streamTrack.isStreamOnly, isTrue);
    });

    testWidgets('SongTile renders Cloud icon for stream-only and Offline pin for downloaded tracks', (tester) async {
      final library = LibraryProvider(storageService: storage);

      const streamSong = Song(
        id: 'cloud_s1',
        cloudId: 's1',
        title: 'Stream Track',
        artist: 'Cloud Artist',
        album: 'Cloud Album',
        durationMs: 180000,
        filePath: '',
        remoteUrl: 'https://example.com/stream/s1',
      );
      const offlineCloudSong = Song(
        id: 'cloud_s2',
        cloudId: 's2',
        title: 'Offline Cloud Track',
        artist: 'Cloud Artist',
        album: 'Cloud Album',
        durationMs: 180000,
        filePath: '/downloads/s2.mp3',
        remoteUrl: 'https://example.com/stream/s2',
      );

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: library,
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  SongTile(song: streamSong, onTap: () {}),
                  SongTile(song: offlineCloudSong, onTap: () {}),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.cloud_outlined), findsOneWidget);
      expect(find.byIcon(Icons.download_for_offline_outlined), findsOneWidget);
      expect(find.byIcon(Icons.offline_pin_rounded), findsOneWidget);
    });
  });

  group('Sliding Queue Window & Playback Error Tests', () {
    test('computeWindowBounds caps native ExoPlayer window to 25 tracks around anchor', () {
      expect(AudioPlayerService.computeWindowBounds(0, 0), (start: 0, end: 0));
      expect(AudioPlayerService.computeWindowBounds(10, 5), (start: 0, end: 10));

      final head = AudioPlayerService.computeWindowBounds(1062, 0);
      expect(head, (start: 0, end: 25));

      final mid = AudioPlayerService.computeWindowBounds(1062, 500);
      expect(mid.end - mid.start, 25);
      expect(500 >= mid.start && 500 < mid.end, isTrue);

      final tail = AudioPlayerService.computeWindowBounds(1062, 1060);
      expect(tail, (start: 1037, end: 1062));
      expect(tail.end - tail.start, 25);
    });

    test('formatPlaybackErrorMessage translates network errors into user-friendly prompt', () {
      final netMsg = PlayerProvider.formatPlaybackErrorMessage(
        PlayerException(0, 'Source error: SocketException failed', null),
      );
      expect(netMsg, contains('Check your internet connection'));

      final otherMsg = PlayerProvider.formatPlaybackErrorMessage(
        PlayerException(1, 'Codec unsupported', null),
      );
      expect(otherMsg, contains('Codec unsupported'));
    });

    testWidgets('MiniPlayer shows buffering spinner when loading/buffering and not yet playing', (tester) async {
      const track = Song(
        id: 'cloud_s1',
        cloudId: 's1',
        title: 'Stream Track',
        artist: 'Cloud Artist',
        album: 'Cloud Album',
        durationMs: 180000,
        filePath: '',
        remoteUrl: 'https://example.com/stream/s1',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiniPlayer(
              song: track,
              isPlaying: false,
              isBuffering: true,
              progress: 0.0,
              onTap: () {},
              onPlayPause: () {},
            ),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    });
  });
}
