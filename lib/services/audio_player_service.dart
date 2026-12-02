import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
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

  /// Ensures desktop audio playback backend (`media_kit` / libmpv) is registered
  /// for Windows and Linux without altering Android/iOS native backends.
  static void ensureDesktopAudioBackendInitialized() {
    if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) return;
    if (Platform.isWindows || Platform.isLinux) {
      try {
        JustAudioMediaKit.title = 'Dynamics';
        JustAudioMediaKit.ensureInitialized(
          windows: true,
          linux: true,
          android: false,
          iOS: false,
          macOS: false,
        );
      } catch (e) {
        debugPrint('Desktop media_kit init skipped: $e');
      }
    }
  }

  AudioPlayerService._internal() {
    ensureDesktopAudioBackendInitialized();
    if (isEqualizerSupported) {
      _equalizer = AndroidEqualizer();
      _player = AudioPlayer(
        useProxyForRequestHeaders: false,
        audioPipeline: AudioPipeline(
          androidAudioEffects: [_equalizer!],
        ),
      );
    } else {
      _player = AudioPlayer(useProxyForRequestHeaders: false);
    }
    _playerIndexSub = _player.currentIndexStream.listen(_handlePlayerIndexChanged);
  }

  /// Maximum tracks pushed into ExoPlayer / MediaSession IPC at once to stay
  /// well under Android's 1 MB Binder transaction limit on large cloud catalogs.
  static const int maxExoPlayerWindowSize = 25;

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

  int _windowStart = 0;
  int _windowEnd = 0;
  bool _isShiftingWindow = false;
  bool _isExtendingWindow = false;
  bool _desiredShuffleEnabled = false;
  LoopMode _desiredLoopMode = LoopMode.off;

  StreamSubscription<int?>? _playerIndexSub;
  final StreamController<int?> _globalIndexController =
      StreamController<int?>.broadcast();
  int? _lastEmittedGlobalIndex;

  bool _isBackgroundInitialized = false;
  Directory? _artCacheDir;

  /// Computes a bounded sliding window `[start, end)` around [anchorIndex]
  /// so ExoPlayer and Android MediaSession only hold at most [maxWindowSize] items.
  @visibleForTesting
  static ({int start, int end}) computeWindowBounds(
    int totalLength,
    int anchorIndex, {
    int maxWindowSize = maxExoPlayerWindowSize,
  }) {
    if (totalLength <= 0 || maxWindowSize <= 0) {
      return (start: 0, end: 0);
    }
    if (totalLength <= maxWindowSize) {
      return (start: 0, end: totalLength);
    }
    final clampedAnchor = anchorIndex.clamp(0, totalLength - 1);
    final halfBefore = maxWindowSize ~/ 3;
    int start = clampedAnchor - halfBefore;
    int end = start + maxWindowSize;
    if (start < 0) {
      start = 0;
      end = maxWindowSize;
    } else if (end > totalLength) {
      end = totalLength;
      start = math.max(0, end - maxWindowSize);
    }
    return (start: start, end: end);
  }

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

    await cancelCrossfade();
    _currentQueue = List.from(songs);
    _lastEmittedGlobalIndex = null;
    final validIndex = initialIndex.clamp(0, _currentQueue.length - 1);
    await _loadWindowAround(validIndex, autoPlay: autoPlay);
  }

  /// Loads only a bounded slice (`[_windowStart, _windowEnd)`) into ExoPlayer
  /// while preserving the full logical [_currentQueue].
  Future<void> _loadWindowAround(
    int anchorGlobalIndex, {
    bool autoPlay = true,
  }) async {
    if (_currentQueue.isEmpty) return;

    final bounds = computeWindowBounds(_currentQueue.length, anchorGlobalIndex);
    _windowStart = bounds.start;
    _windowEnd = bounds.end;

    final windowSongs = _currentQueue.sublist(_windowStart, _windowEnd);
    final audioSources = await Future.wait(windowSongs.map(_createAudioSource));
    final localInitialIndex =
        (anchorGlobalIndex - _windowStart).clamp(0, windowSongs.length - 1);

    _isShiftingWindow = true;
    try {
      await _player.setAudioSources(
        audioSources,
        initialIndex: localInitialIndex,
        initialPosition: Duration.zero,
      );
      await _syncPlayerModesForWindow();
    } finally {
      _isShiftingWindow = false;
    }

    _emitGlobalIndex(anchorGlobalIndex, force: true);

    if (autoPlay) {
      await _player.play();
    }
  }

  Future<void> _syncPlayerModesForWindow() async {
    final isWindowed = _currentQueue.length > maxExoPlayerWindowSize;
    try {
      // When windowed, shuffle/loop-all wrap across the full _currentQueue are handled in Dart.
      await _player.setShuffleModeEnabled(isWindowed ? false : _desiredShuffleEnabled);
      await _player.setLoopMode(
        isWindowed && _desiredLoopMode == LoopMode.all ? LoopMode.off : _desiredLoopMode,
      );
    } catch (_) {}
  }

  void _handlePlayerIndexChanged(int? localIndex) {
    if (_isShiftingWindow || localIndex == null) return;
    final global = _windowStart + localIndex;
    if (global < 0 || global >= _currentQueue.length) return;

    _emitGlobalIndex(global);
    unawaited(_extendWindowIfNeeded(localIndex));
  }

  void _emitGlobalIndex(int? globalIndex, {bool force = false}) {
    if (!force && globalIndex == _lastEmittedGlobalIndex) return;
    _lastEmittedGlobalIndex = globalIndex;
    if (!_globalIndexController.isClosed) {
      _globalIndexController.add(globalIndex);
    }
  }

  /// Lazily appends upcoming songs from [_currentQueue] as playback nears [_windowEnd]
  /// so continuous playback across 1,000+ track libraries never stops at index 24.
  Future<void> _extendWindowIfNeeded(int localIndex) async {
    if (_isShiftingWindow || _isExtendingWindow) return;
    final windowLength = _windowEnd - _windowStart;
    if (localIndex < windowLength - 3 || _windowEnd >= _currentQueue.length) {
      return;
    }

    _isExtendingWindow = true;
    try {
      const batchSize = 10;
      final nextEnd = math.min(_currentQueue.length, _windowEnd + batchSize);
      final toAppend = _currentQueue.sublist(_windowEnd, nextEnd);
      for (final song in toAppend) {
        final source = await _createAudioSource(song);
        await _player.addAudioSource(source);
        _windowEnd++;
      }

      // Trim tracks well behind playback position to keep native window compact
      const maxRetainedWindow = 40;
      while ((_windowEnd - _windowStart) > maxRetainedWindow &&
          (_player.currentIndex ?? 0) > 10) {
        _isShiftingWindow = true;
        try {
          await _player.removeAudioSourceAt(0);
          _windowStart++;
        } finally {
          _isShiftingWindow = false;
        }
      }
    } catch (e) {
      debugPrint('Queue window extend warning: $e');
    } finally {
      _isExtendingWindow = false;
    }
  }

  /// Append a single song to the active queue
  Future<void> addSongToQueue(Song song) async {
    _currentQueue.add(song);
    if (_windowEnd == _currentQueue.length - 1 &&
        (_windowEnd - _windowStart) < 40) {
      final source = await _createAudioSource(song);
      await _player.addAudioSource(source);
      _windowEnd++;
    }
  }

  /// Insert a single song at a specific index in the queue
  Future<void> insertSongAt(int index, Song song) async {
    final validIndex = index.clamp(0, _currentQueue.length);
    _currentQueue.insert(validIndex, song);

    if (validIndex >= _windowStart && validIndex <= _windowEnd) {
      final localIndex = validIndex - _windowStart;
      final source = await _createAudioSource(song);
      await _player.insertAudioSource(localIndex, source);
      _windowEnd++;
    } else if (validIndex < _windowStart) {
      _windowStart++;
      _windowEnd++;
    }
  }

  /// Insert a single song to play immediately after the current song
  Future<void> insertSongNext(Song song) async {
    final curr = currentIndex ?? 0;
    final targetIndex =
        _currentQueue.isEmpty ? 0 : (curr + 1).clamp(0, _currentQueue.length);
    await insertSongAt(targetIndex, song);
  }

  /// Reorders a song within the active queue from [oldIndex] to [newIndex]
  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= _currentQueue.length) return;
    if (newIndex < 0 || newIndex >= _currentQueue.length) return;
    if (oldIndex == newIndex) return;

    final song = _currentQueue.removeAt(oldIndex);
    _currentQueue.insert(newIndex, song);

    final oldInWindow = oldIndex >= _windowStart && oldIndex < _windowEnd;
    final newInWindow = newIndex >= _windowStart && newIndex < _windowEnd;

    if (oldInWindow && newInWindow) {
      await _player.moveAudioSource(
        oldIndex - _windowStart,
        newIndex - _windowStart,
      );
    } else if (oldInWindow) {
      await _player.removeAudioSourceAt(oldIndex - _windowStart);
      _windowEnd--;
    } else if (newInWindow) {
      final source = await _createAudioSource(song);
      await _player.insertAudioSource(newIndex - _windowStart, source);
      _windowEnd++;
    }
  }

  /// Clears all songs after the current song in the queue
  Future<void> clearUpcomingQueue() async {
    final currentGlobal = currentIndex ?? 0;
    if (currentGlobal + 1 >= _currentQueue.length) return;

    _currentQueue.removeRange(currentGlobal + 1, _currentQueue.length);
    final keepGlobalEnd = currentGlobal + 1;
    while (_windowEnd > keepGlobalEnd) {
      final removeLocalIdx = (_windowEnd - _windowStart) - 1;
      if (removeLocalIdx >= 0) {
        await _player.removeAudioSourceAt(removeLocalIdx);
      }
      _windowEnd--;
    }
  }

  /// Seek directly to a specific track index in the queue
  Future<void> seekToIndex(int index) async {
    if (index < 0 || index >= _currentQueue.length) return;

    if (index >= _windowStart && index < _windowEnd) {
      final localIndex = index - _windowStart;
      await _player.seek(Duration.zero, index: localIndex);
      if (!_player.playing) {
        await _player.play();
      }
      unawaited(_extendWindowIfNeeded(localIndex));
    } else {
      await _loadWindowAround(index, autoPlay: true);
    }
  }

  /// Remove a song at [index] from the active queue
  Future<void> removeSongFromQueue(int index) async {
    if (index < 0 || index >= _currentQueue.length) return;
    _currentQueue.removeAt(index);

    if (index >= _windowStart && index < _windowEnd) {
      await _player.removeAudioSourceAt(index - _windowStart);
      _windowEnd--;
    } else if (index < _windowStart) {
      _windowStart--;
      _windowEnd--;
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
    // Stream HTTPS directly through Media3/ExoPlayer without starting just_audio's
    // localhost cleartext HTTP proxy (which Android blocks unless cleartext is allowed).
    return AudioSource.uri(
      uri,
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
    if (_currentQueue.isEmpty) return;

    if (_desiredShuffleEnabled && _currentQueue.length > maxExoPlayerWindowSize) {
      final curr = currentIndex ?? 0;
      final rng = math.Random();
      int candidate = rng.nextInt(_currentQueue.length);
      if (candidate == curr && _currentQueue.length > 1) {
        candidate = (curr + 1 + rng.nextInt(_currentQueue.length - 1)) %
            _currentQueue.length;
      }
      await seekToIndex(candidate);
      return;
    }

    final isWindowed = _currentQueue.length > maxExoPlayerWindowSize;
    final curr = currentIndex ?? 0;
    final nextGlobal = curr + 1;

    if (isWindowed) {
      if (nextGlobal < _currentQueue.length) {
        if (nextGlobal >= _windowEnd) {
          await _loadWindowAround(nextGlobal, autoPlay: true);
        } else {
          await seekToIndex(nextGlobal);
        }
      } else if (_desiredLoopMode == LoopMode.all) {
        await seekToIndex(0);
      }
      return;
    }

    await _player.seekToNext();
  }

  Future<void> skipToPrevious() async {
    await cancelCrossfade();
    if (_currentQueue.isEmpty) return;

    final isWindowed = _currentQueue.length > maxExoPlayerWindowSize;
    if (isWindowed) {
      if (_player.position.inSeconds > 3) {
        await _player.seek(Duration.zero);
        return;
      }
      final curr = currentIndex ?? 0;
      final prevGlobal = curr - 1;
      if (prevGlobal >= 0) {
        await seekToIndex(prevGlobal);
      } else if (_desiredLoopMode == LoopMode.all) {
        await seekToIndex(_currentQueue.length - 1);
      } else {
        await _player.seek(Duration.zero);
      }
      return;
    }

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
    if (nextIndex < _windowStart || nextIndex >= _windowEnd) {
      await seekToIndex(nextIndex);
      return;
    }

    final localNextIndex = nextIndex - _windowStart;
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
      await _player.seek(Duration.zero, index: localNextIndex);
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
        await _player.seek(Duration.zero, index: localNextIndex);
      } catch (_) {}
    }
  }

  Future<void> setShuffleMode(bool enabled) async {
    _desiredShuffleEnabled = enabled;
    await _syncPlayerModesForWindow();
  }

  Future<void> setLoopMode(LoopMode mode) async {
    _desiredLoopMode = mode;
    await _syncPlayerModesForWindow();
  }

  Future<void> setVolume(double volume) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;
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
  Stream<int?> get currentIndexStream => _globalIndexController.stream;
  Stream<SequenceState?> get sequenceStateStream => _player.sequenceStateStream;

  bool get isPlaying => _player.playing;
  ProcessingState get processingState => _player.processingState;
  Duration get position => _player.position;
  Duration? get duration => _player.duration;
  int? get currentIndex {
    final local = _player.currentIndex;
    if (local == null) return null;
    final global = _windowStart + local;
    if (global < 0 || global >= _currentQueue.length) return null;
    return global;
  }

  LoopMode get loopMode => _desiredLoopMode;
  bool get isShuffleEnabled => _desiredShuffleEnabled;

  Song? get currentSong {
    final idx = currentIndex;
    if (idx != null && idx >= 0 && idx < _currentQueue.length) {
      return _currentQueue[idx];
    }
    return null;
  }

  /// Disposes the underlying player resources
  Future<void> dispose() async {
    await cancelCrossfade();
    await _playerIndexSub?.cancel();
    await _globalIndexController.close();
    await _outgoingPlayer?.dispose();
    await _player.dispose();
  }
}
