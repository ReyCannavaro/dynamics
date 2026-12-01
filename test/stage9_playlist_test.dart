import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:dynamics/models/playlist.dart';
import 'package:dynamics/models/song.dart';
import 'package:dynamics/providers/library_provider.dart';
import 'package:dynamics/providers/player_provider.dart';
import 'package:dynamics/providers/playlist_provider.dart';
import 'package:dynamics/services/storage_service.dart';
import 'package:dynamics/ui/screens/playlist_detail_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dynamics_playlist_test_');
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

  group('Playlist Model Tests', () {
    test('Playlist initializes with correct defaults and serialization', () {
      final now = DateTime.now();
      final playlist = Playlist(
        id: 'pl_1',
        name: 'Chill Vibes',
        description: 'Best chill music',
        coverPath: '/data/user/0/com.dynamics/app_flutter/playlist_1.jpg',
        songIds: ['song_1', 'song_2'],
        createdAt: now,
        updatedAt: now,
      );

      expect(playlist.id, 'pl_1');
      expect(playlist.name, 'Chill Vibes');
      expect(playlist.coverPath, '/data/user/0/com.dynamics/app_flutter/playlist_1.jpg');
      expect(playlist.songCount, 2);
      expect(playlist.containsSong('song_1'), true);
      expect(playlist.containsSong('song_3'), false);

      final map = playlist.toMap();
      final fromMap = Playlist.fromMap(map);
      expect(fromMap.id, playlist.id);
      expect(fromMap.name, playlist.name);
      expect(fromMap.description, playlist.description);
      expect(fromMap.coverPath, playlist.coverPath);
      expect(fromMap.songIds, ['song_1', 'song_2']);
    });

    test('Playlist copyWith works correctly', () {
      final playlist = Playlist(
        id: 'pl_1',
        name: 'V1',
        songIds: ['song_1'],
      );

      final updated = playlist.copyWith(
        name: 'V2',
        coverPath: '/covers/c1.jpg',
        songIds: ['song_1', 'song_2'],
      );

      expect(updated.id, 'pl_1');
      expect(updated.name, 'V2');
      expect(updated.coverPath, '/covers/c1.jpg');
      expect(updated.songIds, ['song_1', 'song_2']);

      final cleared = updated.copyWith(clearCoverPath: true);
      expect(cleared.coverPath, isNull);
      expect(updated.songCount, 2);
    });
  });

  group('StorageService Playlist CRUD Tests', () {
    test('Saves, retrieves, and updates playlists in Hive', () async {
      final p1 = Playlist(id: 'p1', name: 'Workout Mix', songIds: ['s1']);
      final p2 = Playlist(id: 'p2', name: 'Roadtrip', songIds: ['s2', 's3']);

      await storage.savePlaylist(p1);
      await storage.savePlaylist(p2);

      final fetched1 = storage.getPlaylist('p1');
      expect(fetched1, isNotNull);
      expect(fetched1!.name, 'Workout Mix');
      expect(fetched1.songIds, ['s1']);

      final all = storage.getAllPlaylists();
      expect(all.length, 2);

      // Add song to playlist
      await storage.addSongToPlaylist('p1', 's99');
      final updatedP1 = storage.getPlaylist('p1');
      expect(updatedP1!.songIds, ['s1', 's99']);

      // Remove song from playlist
      await storage.removeSongFromPlaylist('p1', 's1');
      final reducedP1 = storage.getPlaylist('p1');
      expect(reducedP1!.songIds, ['s99']);

      // Delete playlist
      await storage.deletePlaylist('p2');
      expect(storage.getPlaylist('p2'), isNull);
      expect(storage.getAllPlaylists().length, 1);
    });
  });

  group('PlaylistProvider Tests', () {
    test('Creates, updates, adds/removes songs, and deletes playlists', () async {
      final provider = PlaylistProvider(storage: storage);
      expect(provider.playlists, isEmpty);

      // Create playlist
      final created = await provider.createPlaylist('Gaming Night');
      expect(provider.playlists.length, 1);
      expect(provider.playlists.first.name, 'Gaming Night');

      // Add songs
      final added1 = await provider.addSongToPlaylist(created.id, 'song_a');
      expect(added1, true);
      expect(provider.isSongInPlaylist(created.id, 'song_a'), true);

      // Duplicate add should return false
      final addedDuplicate = await provider.addSongToPlaylist(created.id, 'song_a');
      expect(addedDuplicate, false);

      await provider.addSongToPlaylist(created.id, 'song_b');
      expect(provider.playlists.first.songCount, 2);

      // Resolve songs for playlist
      const sA = Song(id: 'song_a', title: 'Song A', artist: 'Artist A', album: 'Album', durationMs: 120000, filePath: '/a.mp3');
      const sB = Song(id: 'song_b', title: 'Song B', artist: 'Artist B', album: 'Album', durationMs: 180000, filePath: '/b.mp3');
      const sC = Song(id: 'song_c', title: 'Song C', artist: 'Artist C', album: 'Album', durationMs: 150000, filePath: '/c.mp3');

      final resolved = provider.getSongsForPlaylist(provider.playlists.first, [sA, sB, sC]);
      expect(resolved.length, 2);
      expect(resolved[0].title, 'Song A');
      expect(resolved[1].title, 'Song B');

      // Remove song
      await provider.removeSongFromPlaylist(created.id, 'song_a');
      expect(provider.isSongInPlaylist(created.id, 'song_a'), false);
      expect(provider.playlists.first.songCount, 1);

      // Update name
      await provider.updatePlaylist(created.id, name: 'Lofi Gaming');
      expect(provider.playlists.first.name, 'Lofi Gaming');

      // Delete
      await provider.deletePlaylist(created.id);
      expect(provider.playlists, isEmpty);
    });
  });

  group('Profile Avatar & Playlists Integration Tests', () {
    test('Persists avatarPath and retrieves it from StorageService', () async {
      final initialProfile = storage.getUserProfile();
      expect(initialProfile.avatarPath, isNull);

      final updatedProfile = initialProfile.copyWith(
        avatarPath: '/data/user/0/com.dynamics/app_flutter/avatar.jpg',
      );
      await storage.saveUserProfile(updatedProfile);

      final fetchedProfile = storage.getUserProfile();
      expect(fetchedProfile.avatarPath, '/data/user/0/com.dynamics/app_flutter/avatar.jpg');
      expect(fetchedProfile.displayName, initialProfile.displayName);
    });
  });

  group('Queue Priority & Context Playback Tests', () {
    test('PlayerProvider initializes with proper queue defaults', () {
      final player = PlayerProvider(storageService: storage);

      expect(player.contextTitle, 'Library');
      expect(player.userQueue, isEmpty);
      expect(player.upcomingContextQueue, isEmpty);
      expect(player.upcomingQueue, isEmpty);

      player.dispose();
    });
  });

  group('PlaylistDetailScreen In-Playlist Song Picker Tests', () {
    late Playlist created;

    setUp(() async {
      await storage.saveSongs(const [
        Song(
          id: 'song_1',
          title: 'Ini Abadi',
          artist: 'Perunggu',
          album: 'Memorandum',
          durationMs: 240000,
          filePath: '',
        ),
        Song(
          id: 'song_2',
          title: 'Timur',
          artist: 'The Adams',
          album: 'Agterplaas',
          durationMs: 215000,
          filePath: '',
        ),
      ]);
      created = Playlist(id: 'pl_apantat', name: 'apantat');
      await storage.savePlaylist(created);
    });

    testWidgets('Empty playlist shows ADD SONGS button and lets user search & add songs directly', (tester) async {
      final libraryProvider = LibraryProvider(storageService: storage);
      final playlistProvider = PlaylistProvider(storage: storage);
      final playerProvider = PlayerProvider(storageService: storage);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: libraryProvider),
            ChangeNotifierProvider.value(value: playlistProvider),
            ChangeNotifierProvider.value(value: playerProvider),
          ],
          child: MaterialApp(
            home: PlaylistDetailScreen(playlistId: created.id),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('This playlist is empty'), findsOneWidget);
      expect(find.text('ADD SONGS'), findsOneWidget);

      await tester.tap(find.text('ADD SONGS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Add to "apantat"'), findsOneWidget);
      expect(find.text('Ini Abadi'), findsOneWidget);
      expect(find.text('Timur'), findsOneWidget);

      // Search filters to Timur
      await tester.enterText(find.byType(TextField), 'Adams');
      await tester.pump();
      expect(find.text('Ini Abadi'), findsNothing);
      expect(find.text('Timur'), findsOneWidget);

      // Add Timur directly from sheet
      await tester.runAsync(() async {
        await playlistProvider.addSongToPlaylist(created.id, 'song_2');
      });
      await tester.pump();
      expect(playlistProvider.isSongInPlaylist(created.id, 'song_2'), isTrue);

      await tester.tap(find.text('DONE'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('This playlist is empty'), findsNothing);
      expect(find.text('Timur'), findsOneWidget);
      expect(find.text('Add songs'), findsOneWidget);
    });
  });
}
