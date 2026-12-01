import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/song.dart';

/// Service responsible for managing audio playback and background media controls
class AudioPlayerService {
  static AudioPlayerService? _instance;
  static AudioPlayerService get instance {
    _instance ??= AudioPlayerService._internal();
    return _instance!;
  }

  AudioPlayerService._internal() {
    if (isEqualizerSupported) {
      _equalizer = AndroidEqualizer();
      _player = AudioPlayer(
        audioPipeline: AudioPipeline(
          androidAudioEffects: [_equalizer!],
        ),
      );
    } else {
      _player = AudioPlayer();
    }
  }

  AndroidEqualizer? _equalizer;
  late final AudioPlayer _player;
  AudioPlayer get player => _player;

  AudioPlayer? _outgoingPlayer;
  Timer? _crossfadeTimer;
  bool _isCrossfading = false;
  bool get isCrossfading => _isCrossfading;

  int _crossfadeSeconds = 0;
  int get crossfadeSeconds => _crossfadeSeconds;

  bool get isEqualizerSupported => !kIsWeb && Platform.isAndroid;

  List<Song> _currentQueue = [];
  List<Song> get currentQueue => List.unmodifiable(_currentQueue);

  bool _isBackgroundInitialized = false;
  Directory? _artCacheDir;

  /// Initializes the audio service and background notifications
  Future<void> init() async {
    if (!_isBackgroundInitialized) {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        try {
          await JustAudioBackground.init(
            androidNotificationChannelId: 'com.dynamics.audio.channel',
            androidNotificationChannelName: 'Dynamics Playback',
            androidNotificationOngoing: true,
            androidStopForegroundOnPause: true,
            androidNotificationIcon: 'mipmap/ic_launcher',
          );
        } catch (e) {
          debugPrint('JustAudioBackground init warning: $e');
        }

        // Request notification permission on Android 13+
        await requestNotificationPermission();
      }
      _isBackgroundInitialized = true;
    }

    try {
      final tempDir = await getTemporaryDirectory();
      _artCacheDir = Directory('${tempDir.path}/dynamics_art_cache');
      if (!_artCacheDir!.existsSync()) {
        _artCacheDir!.createSync(recursive: true);
      }
    } catch (e) {
      debugPrint('Could not initialize artwork cache directory: $e');
    }
  }

  /// Request notification permission on Android 13+
  Future<void> requestNotificationPermission() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final status = await Permission.notification.status;
        if (!status.isGranted) {
          await Permission.notification.request();
        }
      } catch (e) {
        debugPrint('Notification permission request error: $e');
      }
    }
  }

  // ==========================================
  // PLAYLIST & QUEUE MANAGEMENT
  // ==========================================

  /// Load a playlist of songs and optionally start playback at [initialIndex]
  Future<void> setPlaylist(
    List<Song> songs, {
    int initialIndex = 0,
    bool autoPlay = true,
  }) async {
    if (songs.isEmpty) return;

    _currentQueue = List.from(songs);
    final audioSources = <AudioSource>[];

    for (final song in songs) {
      final source = await _createAudioSource(song);
      audioSources.add(source);
    }

    final validIndex = initialIndex.clamp(0, songs.length - 1);

    await _player.setAudioSources(
      audioSources,
      initialIndex: validIndex,
      initialPosition: Duration.zero,
    );

    if (autoPlay) {
      await _player.play();
    }
  }

  /// Append a single song to the active queue
  Future<void> addSongToQueue(Song song) async {
    _currentQueue.add(song);
    final source = await _createAudioSource(song);
    await _player.addAudioSource(source);
  }

  /// Insert a single song at a specific index in the queue
  Future<void> insertSongAt(int index, Song song) async {
    final validIndex = index.clamp(0, _currentQueue.length);
    _currentQueue.insert(validIndex, song);
    final source = await _createAudioSource(song);
    await _player.insertAudioSource(validIndex, source);
  }

  /// Insert a single song to play immediately after the current song
  Future<void> insertSongNext(Song song) async {
    final currentIndex = _player.currentIndex ?? 0;
    final targetIndex = (_currentQueue.isEmpty) ? 0 : (currentIndex + 1).clamp(0, _currentQueue.length);
    await insertSongAt(targetIndex, song);
  }

  /// Reorders a song within the active queue from [oldIndex] to [newIndex]
  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= _currentQueue.length) return;
    if (newIndex < 0 || newIndex >= _currentQueue.length) return;
    if (oldIndex == newIndex) return;

    final song = _currentQueue.removeAt(oldIndex);
    _currentQueue.insert(newIndex, song);
    await _player.moveAudioSource(oldIndex, newIndex);
  }

  /// Clears all songs after the current song in the queue
  Future<void> clearUpcomingQueue() async {
    final currentIndex = _player.currentIndex ?? 0;
    if (currentIndex + 1 >= _currentQueue.length) return;

    final countToRemove = _currentQueue.length - (currentIndex + 1);
    for (int i = 0; i < countToRemove; i++) {
      _currentQueue.removeLast();
      await _player.removeAudioSourceAt(_currentQueue.length);
    }
  }

  /// Seek directly to a specific track index in the queue
  Future<void> seekToIndex(int index) async {
    if (index >= 0 && index < _currentQueue.length) {
      await _player.seek(Duration.zero, index: index);
      if (!_player.playing) {
        await _player.play();
      }
    }
  }

  /// Remove a song at [index] from the active queue
  Future<void> removeSongFromQueue(int index) async {
    if (index >= 0 && index < _currentQueue.length) {
      _currentQueue.removeAt(index);
      await _player.removeAudioSourceAt(index);
    }
  }

  /// Resolves the best playable URI for [song]: local file when downloaded/offline,
  /// otherwise remote HTTPS stream URL from Cloudflare R2.
  Uri _resolveAudioUri(Song song) {
    if (song.isDownloadedLocally && File(song.filePath).existsSync()) {
      return Uri.file(song.filePath);
    }
    if (song.remoteUrl != null && song.remoteUrl!.isNotEmpty) {
      return Uri.parse(song.remoteUrl!);
    }
    return Uri.file(song.filePath);
  }

  /// Converts a [Song] to a JustAudio [AudioSource] tagged with [MediaItem]
  Future<AudioSource> _createAudioSource(Song song) async {
    Uri? artUri;

    // Cache cover art bytes to local temporary file for notification artwork
    if (song.coverArtBytes != null && song.coverArtBytes!.isNotEmpty && _artCacheDir != null) {
      try {
        final artFile = File('${_artCacheDir!.path}/${song.id}.jpg');
        if (!artFile.existsSync()) {
          await artFile.writeAsBytes(song.coverArtBytes!, flush: true);
        }
        artUri = Uri.file(artFile.path);
      } catch (e) {
        debugPrint('Failed to write art file for notification: $e');
      }
    } else if (song.remoteCoverUrl != null && song.remoteCoverUrl!.isNotEmpty) {
      artUri = Uri.parse(song.remoteCoverUrl!);
    }

    final mediaItem = MediaItem(
      id: song.id,
      title: song.title,
      artist: song.artist,
      album: song.album,
      duration: Duration(milliseconds: song.durationMs),
      artUri: artUri,
    );

    final uri = _resolveAudioUri(song);
    return AudioSource.uri(
      uri,
      headers: uri.scheme.startsWith('http')
          ? const {'User-Agent': 'Dynamics/1.0.0'}
          : null,
      tag: mediaItem,
    );
  }

  // ==========================================
  // PLAYBACK CONTROLS
  // ==========================================

  Future<void> play() => _player.play();

  Future<void> pause() async {
    await cancelCrossfade();
    await _player.pause();
  }

  Future<void> stop() async {
    await cancelCrossfade();
    await _player.stop();
  }

  Future<void> seek(Duration position) => _player.seek(position);

  Future<void> skipToNext() async {
    await cancelCrossfade();
    await _player.seekToNext();
  }

  Future<void> skipToPrevious() async {
    await cancelCrossfade();
    await _player.seekToPrevious();
  }

  void setCrossfadeSeconds(int seconds) {
    _crossfadeSeconds = seconds.clamp(0, 12);
    if (_crossfadeSeconds == 0 && _isCrossfading) {
      cancelCrossfade();
    }
  }

  Future<void> cancelCrossfade() async {
    _crossfadeTimer?.cancel();
    _crossfadeTimer = null;
    if (_isCrossfading) {
      _isCrossfading = false;
      try {
        await _outgoingPlayer?.stop();
      } catch (_) {}
      await setVolume(1.0);
    }
  }

  /// Smoothly crossfades from the currently playing track to [nextIndex]
  /// using an equal-power cos/sin curve while keeping lock-screen metadata on [_player].
  Future<void> crossfadeToIndex(int nextIndex) async {
    if (_isCrossfading || _crossfadeSeconds <= 0) return;
    if (nextIndex < 0 || nextIndex >= _currentQueue.length) return;

    final outgoingSong = currentSong;
    if (outgoingSong == null) return;

    _isCrossfading = true;
    final outgoingPos = _player.position;
    final totalMs = _crossfadeSeconds * 1000;

    try {
      _outgoingPlayer ??= AudioPlayer();
      await _outgoingPlayer!.setAudioSource(
        AudioSource.uri(_resolveAudioUri(outgoingSong)),
        initialPosition: outgoingPos,
      );
      await _outgoingPlayer!.setVolume(1.0);
      unawaited(_outgoingPlayer!.play());

      await setVolume(0.0);
      await _player.seek(Duration.zero, index: nextIndex);
      if (!_player.playing) {
        unawaited(_player.play());
      }

      final stopwatch = Stopwatch()..start();
      _crossfadeTimer?.cancel();
      _crossfadeTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) async {
        if (!_isCrossfading) {
          timer.cancel();
          return;
        }
        final t = (stopwatch.elapsedMilliseconds / totalMs).clamp(0.0, 1.0);
        final outVol = math.cos(t * math.pi / 2);
        final inVol = math.sin(t * math.pi / 2);

        try {
          await _outgoingPlayer?.setVolume(outVol);
        } catch (_) {}
        await setVolume(inVol);

        if (t >= 1.0) {
          timer.cancel();
          _crossfadeTimer = null;
          _isCrossfading = false;
          try {
            await _outgoingPlayer?.stop();
          } catch (_) {}
          await setVolume(1.0);
        }
      });
    } catch (_) {
      await cancelCrossfade();
      try {
        await _player.seek(Duration.zero, index: nextIndex);
      } catch (_) {}
    }
  }

  Future<void> setShuffleMode(bool enabled) => _player.setShuffleModeEnabled(enabled);

  Future<void> setLoopMode(LoopMode mode) => _player.setLoopMode(mode);

  Future<void> setVolume(double volume) async {
    try {
      await _player.setVolume(volume.clamp(0.0, 1.0));
    } catch (_) {
      // Safe no-op when native audio channel is unavailable (e.g. unit tests)
    }
  }

  Future<void> setSpeed(double speed) async {
    try {
      await _player.setSpeed(speed.clamp(0.5, 2.5));
    } catch (_) {
      // Safe no-op when native audio channel is unavailable (e.g. unit tests)
    }
  }

  Future<void> setEqualizerEnabled(bool enabled) async {
    if (_equalizer == null) return;
    try {
      await _equalizer!.setEnabled(enabled);
    } catch (_) {}
  }

  Future<AndroidEqualizerParameters?> getEqualizerParameters() async {
    if (_equalizer == null) return null;
    try {
      return await _equalizer!.parameters;
    } catch (_) {
      return null;
    }
  }

  Future<void> setBandGain(int bandIndex, double gain) async {
    if (_equalizer == null) return;
    try {
      final params = await _equalizer!.parameters;
      if (bandIndex >= 0 && bandIndex < params.bands.length) {
        final clamped = gain.clamp(params.minDecibels, params.maxDecibels).toDouble();
        await params.bands[bandIndex].setGain(clamped);
      }
    } catch (_) {}
  }

  Future<void> applyBandGains(List<double> gains) async {
    if (_equalizer == null) return;
    try {
      final params = await _equalizer!.parameters;
      final count = gains.length < params.bands.length ? gains.length : params.bands.length;
      for (int i = 0; i < count; i++) {
        final clamped = gains[i].clamp(params.minDecibels, params.maxDecibels).toDouble();
        await params.bands[i].setGain(clamped);
      }
    } catch (_) {}
  }

  // ==========================================
  // STREAMS & GETTERS
  // ==========================================

  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<int?> get currentIndexStream => _player.currentIndexStream;
  Stream<SequenceState?> get sequenceStateStream => _player.sequenceStateStream;

  bool get isPlaying => _player.playing;
  Duration get position => _player.position;
  Duration? get duration => _player.duration;
  int? get currentIndex => _player.currentIndex;
  LoopMode get loopMode => _player.loopMode;
  bool get isShuffleEnabled => _player.shuffleModeEnabled;

  Song? get currentSong {
    final idx = _player.currentIndex;
    if (idx != null && idx >= 0 && idx < _currentQueue.length) {
      return _currentQueue[idx];
    }
    return null;
  }

  /// Disposes the underlying player resources
  Future<void> dispose() async {
    await cancelCrossfade();
    await _outgoingPlayer?.dispose();
    await _player.dispose();
  }
}
