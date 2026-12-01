import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dynamics/models/playlist.dart';
import 'package:dynamics/models/song.dart';
import 'package:dynamics/models/user_profile.dart';
import 'package:dynamics/services/backup_service.dart';
import 'package:dynamics/services/storage_service.dart';
import 'package:dynamics/ui/widgets/wrapped_share_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dynamics_sprint3_test_');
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

  group('Sprint 3: BackupService JSON Export & Restore Tests', () {
    test('Exports and restores playlists, favorites, and playCounts across different file paths', () async {
      const oldSong1 = Song(
        id: 'old_id_1',
        title: 'Serana',
        artist: 'For Revenge',
        album: 'Serana - Single',
        durationMs: 254000,
        filePath: '/old_phone/Serana.mp3',
        playCount: 12,
        isFavorite: true,
      );
      const oldSong2 = Song(
        id: 'old_id_2',
        title: 'Kalah Lagi',
        artist: 'Biru Baru',
        album: 'Kalah Lagi - Single',
        durationMs: 283000,
        filePath: '/old_phone/Kalah Lagi.mp3',
        playCount: 5,
        isFavorite: false,
      );

      final now = DateTime.now();
      final oldPlaylist = Playlist(
        id: 'pl_dpr',
        name: 'DPR Festival 2026',
        description: 'Setlist Surabaya',
        songIds: ['old_id_1', 'old_id_2'],
        createdAt: now,
        updatedAt: now,
      );

      await storage.saveSongs([oldSong1, oldSong2]);
      await storage.savePlaylist(oldPlaylist);
      await storage.saveUserProfile(
        const UserProfile(
          displayName: 'Rey Cannavaro',
          bio: 'DPR Ready',
          totalListeningSeconds: 7200,
        ),
      );

      final backupJson = BackupService.instance.buildBackupJson(storage);

      // Simulate wiping storage and importing the same audio files at new paths (different IDs)
      await storage.clearAll();
      const newSong1 = Song(
        id: 'new_phone_hash_1',
        title: 'Serana',
        artist: 'For Revenge',
        album: 'Serana - Single',
        durationMs: 254000,
        filePath: '/storage/emulated/0/Music/Dynamics/For Revenge - Serana.mp3',
        playCount: 0,
        isFavorite: false,
      );
      const newSong2 = Song(
        id: 'new_phone_hash_2',
        title: 'Kalah Lagi',
        artist: 'Biru Baru',
        album: 'Kalah Lagi - Single',
        durationMs: 283000,
        filePath: '/storage/emulated/0/Music/Dynamics/Biru Baru - Kalah Lagi.mp3',
        playCount: 1,
        isFavorite: false,
      );
      await storage.saveSongs([newSong1, newSong2]);

      final result = await BackupService.instance.restoreBackupFromJson(backupJson, storage);

      expect(result.playlistsRestored, 1);
      expect(result.songsMatched, 2);
      expect(result.favoritesRestored, 1);

      final restoredSong1 = storage.getSong('new_phone_hash_1')!;
      final restoredSong2 = storage.getSong('new_phone_hash_2')!;
      expect(restoredSong1.playCount, 12);
      expect(restoredSong1.isFavorite, true);
      expect(restoredSong2.playCount, 5);

      final restoredPlaylists = storage.getAllPlaylists();
      expect(restoredPlaylists.length, 1);
      expect(restoredPlaylists.first.name, 'DPR Festival 2026');
      expect(restoredPlaylists.first.songIds, ['new_phone_hash_1', 'new_phone_hash_2']);
      expect(storage.getUserProfile().totalListeningSeconds, 7200);
    });

    test('Throws FormatException on invalid backup JSON', () async {
      expect(
        () => BackupService.instance.restoreBackupFromJson('{"invalid": true}', storage),
        throwsFormatException,
      );
    });
  });

  group('Sprint 3: WrappedShareCard Widget Tests', () {
    testWidgets('WrappedShareCard computes top artist and renders top 3 songs cleanly', (tester) async {
      const s1 = Song(
        id: 'w1',
        title: '33x',
        artist: 'Perunggu',
        album: 'Memorandum',
        durationMs: 434000,
        filePath: '/a/33x.mp3',
        playCount: 18,
      );
      const s2 = Song(
        id: 'w2',
        title: 'Serana',
        artist: 'For Revenge',
        album: 'Perayaan Patah Hati',
        durationMs: 254000,
        filePath: '/a/serana.mp3',
        playCount: 10,
      );
      const s3 = Song(
        id: 'w3',
        title: 'Kalah Lagi',
        artist: 'Biru Baru',
        album: 'Kalah Lagi - Single',
        durationMs: 283000,
        filePath: '/a/kalah.mp3',
        playCount: 6,
      );

      final card = WrappedShareCard(
        displayName: 'Rey Cannavaro',
        listeningTime: '14 hrs 20 mins',
        totalSongs: 328,
        topTracks: const [s1, s2, s3],
        allSongs: const [s1, s2, s3],
      );

      expect(card.topArtistName, 'Perunggu');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: card),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('DYNAMICS WRAPPED'), findsOneWidget);
      expect(find.text('14 hrs 20 mins'), findsOneWidget);
      expect(find.text('328 tracks'), findsOneWidget);
      expect(find.text('Perunggu'), findsNWidgets(2)); // Top artist + #1 song artist
      expect(find.text('33x'), findsOneWidget);
      expect(find.text('18x'), findsOneWidget);
    });
  });
}
