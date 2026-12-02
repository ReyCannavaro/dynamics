import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../core/constants.dart';
import '../models/song.dart';
import '../services/audio_player_service.dart';
import '../services/storage_service.dart';

/// State management provider for audio playback, queue, and listening milestones
class PlayerProvider extends ChangeNotifier {
  final AudioPlayerService _audioService;
  final StorageService _storageService;

  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<int?>? _indexSub;

  Song? _currentSong;
  Song? get currentSong => _currentSong;

  List<Song> _queue = [];
  List<Song> get queue => _audioService.currentQueue.isNotEmpty ? _audioService.currentQueue : _queue;
  int get currentIndex => _audioService.currentIndex ?? 0;

  String _contextTitle = 'Library';
  String get contextTitle => _contextTitle;

  final List<Song> _userCustomQueue = [];
  List<Song> get userQueue => List.unmodifiable(_userCustomQueue);

  final List<Song> _recentlyPlayed = [];
  List<Song> get recentlyPlayed => List.unmodifiable(_recentlyPlayed);

  void _recordRecentlyPlayed(Song? song) {
    if (song == null) return;
    _recentlyPlayed.removeWhere((s) => s.id == song.id);
    _recentlyPlayed.insert(0, song);
    if (_recentlyPlayed.length > 30) {
      _recentlyPlayed.removeRange(30, _recentlyPlayed.length);
    }
  }

  /// Upcoming tracks from the active playlist / context
  List<Song> get upcomingContextQueue {
    final q = queue;
    final startIndex = currentIndex + 1 + _userCustomQueue.length;
    if (startIndex >= q.length || startIndex < 0) {
      return [];
    }
    return q.sublist(startIndex);
  }

  /// All upcoming tracks (prioritized user queue first, then context playlist)
  List<Song> get upcomingQueue {
    final q = queue;
    final idx = currentIndex;
    if (idx + 1 < q.length) {
      return q.sublist(idx + 1);
    }
    return [];
  }

  bool _isPlaying = false;
  bool get isPlaying => _isPlaying;

  bool _isBuffering = false;
  bool get isBuffering => _isBuffering;

  String? _playbackError;
  String? get playbackError => _playbackError;

  void clearPlaybackError() {
    if (_playbackError != null) {
      _playbackError = null;
      notifyListeners();
    }
  }

  Duration _position = Duration.zero;
  Duration get position => _position;

  Duration _duration = Duration.zero;
  Duration get duration => _duration;

  bool _isShuffle = false;
  bool get isShuffle => _isShuffle;

  LoopMode _loopMode = LoopMode.off;
  LoopMode get loopMode => _loopMode;

  double _volume = 1.0;
  double get volume => _volume;
  double _volumeBeforeMute = 1.0;

  Future<void> setVolume(double value) async {
    final clamped = value.clamp(0.0, 1.0).toDouble();
    _volume = clamped;
    if (clamped > 0.0) {
      _volumeBeforeMute = clamped;
    }
    await _audioService.setVolume(_volume);
    notifyListeners();
  }

  Future<void> toggleMute() async {
    if (_volume > 0.0) {
      _volumeBeforeMute = _volume;
      await setVolume(0.0);
    } else {
      await setVolume(_volumeBeforeMute > 0.0 ? _volumeBeforeMute : 1.0);
    }
  }

  // Milestone tracking for offline statistics
  bool _milestoneCounted = false;
  int _lastAccumulatedSecond = 0;

  // Sleep timer state
  Timer? _sleepTimer;
  Duration? _sleepRemaining;
  Duration? get sleepRemaining => _sleepRemaining;
  bool _stopAfterCurrentTrack = false;
  bool get stopAfterCurrentTrack => _stopAfterCurrentTrack;
  String? _sleepEndTrackId;
  bool _isManualTrackChange = false;

  bool get isSleepTimerActive => _sleepRemaining != null || _stopAfterCurrentTrack;

  String get formattedSleepRemaining {
    if (_stopAfterCurrentTrack) return 'End of track';
    if (_sleepRemaining == null) return '';
    return _formatDuration(_sleepRemaining!);
  }

  // Equalizer & Playback Speed state
  static const Map<String, List<double>> eqPresets = {
    'Flat': [0.0, 0.0, 0.0, 0.0, 0.0],
    'Bass Boost': [6.0, 4.0, 0.0, 0.0, 1.0],
    'Pop': [-1.5, 2.5, 4.5, 2.0, -1.0],
    'Rock': [4.5, 2.0, -1.5, 3.0, 5.0],
    'Acoustic': [3.0, 1.5, 2.0, 3.0, 2.5],
    'Vocal': [-2.0, 1.0, 4.5, 3.5, 0.5],
  };
  static const List<String> defaultEqBandLabels = ['60Hz', '230Hz', '910Hz', '3.6kHz', '14kHz'];
  static const List<double> speedOptions = [0.75, 1.0, 1.25, 1.5, 2.0];

  double _playbackSpeed = 1.0;
  double get playbackSpeed => _playbackSpeed;

  bool _eqEnabled = false;
  bool get eqEnabled => _eqEnabled;

  String _eqPreset = 'Flat';
  String get eqPreset => _eqPreset;

  List<double> _eqBandGains = List<double>.from(eqPresets['Flat']!);
  List<double> get eqBandGains => List.unmodifiable(_eqBandGains);

  double _eqMinDb = -12.0;
  double get eqMinDb => _eqMinDb;

  double _eqMaxDb = 12.0;
  double get eqMaxDb => _eqMaxDb;

  List<String> _eqBandLabels = List<String>.from(defaultEqBandLabels);
  List<String> get eqBandLabels => List.unmodifiable(_eqBandLabels);

  bool get isEqualizerSupported => _audioService.isEqualizerSupported;

  // Crossfade state
  static const List<int> crossfadeOptions = [0, 2, 4, 6, 8, 10];
  int _crossfadeSeconds = 0;
  int get crossfadeSeconds => _crossfadeSeconds;

  PlayerProvider({
    AudioPlayerService? audioService,
    StorageService? storageService,
  })  : _audioService = audioService ?? AudioPlayerService.instance,
        _storageService = storageService ?? StorageService.instance {
    _init();
  }

  void _init() {
    // Restore persisted settings if storage is ready
    if (_storageService.isInitialized) {
      _isShuffle = _storageService.getShuffleMode();
      final loopIdx = _storageService.getLoopMode();
      _loopMode = LoopMode.values[loopIdx.clamp(0, LoopMode.values.length - 1)];
      _audioService.setShuffleMode(_isShuffle);
      _audioService.setLoopMode(_loopMode);

      _playbackSpeed = _storageService.getPlaybackSpeed();
      _eqEnabled = _storageService.getEqEnabled();
      _eqPreset = _storageService.getEqPreset();
      _crossfadeSeconds = _storageService.getCrossfadeSeconds();
      _audioService.setCrossfadeSeconds(_crossfadeSeconds);
      final savedBands = _storageService.getEqBands();
      if (savedBands.length == 5) {
        _eqBandGains = savedBands;
      }
      _restoreAudioEffects();
    }

    _listenToStreams();
  }

  Future<void> _restoreAudioEffects() async {
    await _audioService.setSpeed(_playbackSpeed);
    if (!isEqualizerSupported) return;

    final params = await _audioService.getEqualizerParameters();
    if (params != null) {
      _eqMinDb = params.minDecibels;
      _eqMaxDb = params.maxDecibels;
      if (params.bands.isNotEmpty) {
        _eqBandLabels = params.bands.map((b) {
          final hz = b.centerFrequency.round();
          return hz >= 1000 ? '${(hz / 1000).toStringAsFixed(1)}kHz' : '${hz}Hz';
        }).toList();
      }
      if (_eqBandGains.length != params.bands.length) {
        _eqBandGains = List<double>.filled(params.bands.length, 0.0);
      }
      await _audioService.setEqualizerEnabled(_eqEnabled);
      await _audioService.applyBandGains(_eqBandGains);
      notifyListeners();
    }
  }

  void _listenToStreams() {
    _playerStateSub = _audioService.playerStateStream.listen(
      (state) {
        final isNowBuffering =
            state.processingState == ProcessingState.loading ||
            state.processingState == ProcessingState.buffering;
        final isNowPlaying =
            state.playing && state.processingState != ProcessingState.completed;

        bool changed = false;
        if (_isBuffering != isNowBuffering) {
          _isBuffering = isNowBuffering;
          changed = true;
        }
        if (_isPlaying != isNowPlaying) {
          _isPlaying = isNowPlaying;
          changed = true;
        }
        if (state.processingState == ProcessingState.ready &&
            _playbackError != null) {
          _playbackError = null;
          changed = true;
        }
        if (changed) {
          notifyListeners();
        }

        // Handle song completion tracking
        if (state.processingState == ProcessingState.completed) {
          _onSongCompleted();
        }
      },
      onError: (Object error, StackTrace stack) {
        _handlePlaybackException(error);
      },
    );

    _positionSub = _audioService.positionStream.listen((pos) {
      _position = pos;
      _handleListeningMilestone(pos);
      if (shouldTriggerCrossfade(pos, _duration)) {
        final nextIdx = computeNextIndexForCrossfade();
        if (nextIdx != null) {
          _audioService.crossfadeToIndex(nextIdx);
        }
      }
      notifyListeners();
    });

    _durationSub = _audioService.durationStream.listen((dur) {
      if (dur != null) {
        _duration = dur;
        notifyListeners();
      }
    });

    _indexSub = _audioService.currentIndexStream.listen((index) {
      _onTrackChanged(index);
    });
  }

  void _onTrackChanged(int? index) {
    final previousSongId = _currentSong?.id;
    if (index != null && index >= 0 && index < _audioService.currentQueue.length) {
      _currentSong = _audioService.currentQueue[index];
    } else {
      _currentSong = null;
    }

    // If the newly active track matches the user custom queue, consume it!
    if (_userCustomQueue.isNotEmpty && _currentSong != null) {
      final userIdx = _userCustomQueue.indexWhere((s) => s.id == _currentSong!.id);
      if (userIdx >= 0) {
        _userCustomQueue.removeRange(0, userIdx + 1);
      }
    }
    _recordRecentlyPlayed(_currentSong);

    // Stop playback if "End of track" sleep timer was active and track changed naturally
    if (_stopAfterCurrentTrack && !_isManualTrackChange && _sleepEndTrackId != null) {
      if (_currentSong == null || _currentSong!.id != previousSongId || _currentSong!.id != _sleepEndTrackId) {
        _stopAfterCurrentTrack = false;
        _sleepEndTrackId = null;
        _audioService.pause();
      }
    }
    _isManualTrackChange = false;

    _milestoneCounted = false;
    _lastAccumulatedSecond = 0;
    _position = Duration.zero;
    notifyListeners();
  }

  void _handleListeningMilestone(Duration currentPos) {
    if (_currentSong == null) return;

    final currentSec = currentPos.inSeconds;

    // Accumulate total listening seconds to profile every 5 seconds of active playback
    if (currentSec > _lastAccumulatedSecond && (currentSec - _lastAccumulatedSecond >= 5)) {
      final diff = currentSec - _lastAccumulatedSecond;
      _lastAccumulatedSecond = currentSec;
      if (_storageService.isInitialized) {
        _storageService.addListeningSeconds(diff);
      }
    }

    // 30-Second listening milestone: increments song's playCount once per session
    if (!_milestoneCounted && currentSec >= DynamicsConstants.minListeningSecondsForPlayCount) {
      _milestoneCounted = true;
      if (_storageService.isInitialized) {
        _storageService.incrementPlayCount(_currentSong!.id);
      }
    }
  }

  void _onSongCompleted() {
    // If completed before 30s (short audio clip), still reward play count
    if (!_milestoneCounted && _currentSong != null) {
      _milestoneCounted = true;
      if (_storageService.isInitialized) {
        _storageService.incrementPlayCount(_currentSong!.id);
      }
    }
    if (_stopAfterCurrentTrack) {
      _stopAfterCurrentTrack = false;
      _sleepEndTrackId = null;
      _audioService.pause();
      notifyListeners();
      return;
    }

    // Wrap back to index 0 when looping a windowed (>25 track) queue
    if (_loopMode == LoopMode.all &&
        _audioService.currentQueue.length >
            AudioPlayerService.maxExoPlayerWindowSize) {
      unawaited(_audioService.seekToIndex(0));
    }
  }

  /// Translates native playback exceptions into actionable user messages.
  @visibleForTesting
  static String formatPlaybackErrorMessage(Object error) {
    final msg =
        error is PlayerException ? (error.message ?? '') : error.toString();
    final lower = msg.toLowerCase();
    if (lower.contains('socketexception') ||
        lower.contains('httpexception') ||
        lower.contains('source error') ||
        lower.contains('unable to connect') ||
        lower.contains('network') ||
        lower.contains('timed out')) {
      return 'Unable to stream track. Check your internet connection or download it for offline play.';
    }
    return 'Playback failed: ${msg.isNotEmpty ? msg : 'Unknown error'}';
  }

  void _handlePlaybackException(Object error) {
    if (error is PlayerInterruptedException) return;
    _isBuffering = false;
    _isPlaying = false;
    _playbackError = formatPlaybackErrorMessage(error);
    notifyListeners();
  }

  // ==========================================
  // PLAYBACK ACTIONS
  // ==========================================

  /// Play a specific song. If [contextQueue] is provided, replaces current queue with it.
  Future<void> playSong(
    Song song, {
    List<Song>? contextQueue,
    String? contextTitle,
  }) async {
    final targetQueue = contextQueue ?? [song];
    final initialIndex = targetQueue.indexWhere((s) => s.id == song.id);

    _contextTitle = contextTitle ?? 'Library';
    _userCustomQueue.clear();
    _queue = List.from(targetQueue);
    _currentSong = song;
    _recordRecentlyPlayed(song);
    _milestoneCounted = false;
    _lastAccumulatedSecond = 0;
    _isManualTrackChange = true;
    _isBuffering = true;
    _playbackError = null;
    notifyListeners();

    try {
      await _audioService.setVolume(_volume);
      await _audioService.setPlaylist(
        targetQueue,
        initialIndex: initialIndex >= 0 ? initialIndex : 0,
        autoPlay: true,
      );
    } catch (e) {
      _handlePlaybackException(e);
    } finally {
      if (_isBuffering && _playbackError != null) {
        _isBuffering = false;
        notifyListeners();
      }
    }
  }

  /// Play an entire queue of songs starting at [initialIndex]
  Future<void> playQueue(
    List<Song> songs, {
    int initialIndex = 0,
    String? contextTitle,
  }) async {
    if (songs.isEmpty) return;
    final validIndex = initialIndex.clamp(0, songs.length - 1);
    final initialSong = songs[validIndex];
    await playSong(initialSong, contextQueue: songs, contextTitle: contextTitle);
  }

  /// Insert song to play immediately after the current song (top of prioritized user queue)
  Future<void> playNext(Song song) async {
    if (_currentSong == null) {
      await playSong(song, contextTitle: 'Queue');
      return;
    }
    final targetIndex = currentIndex + 1;
    _userCustomQueue.insert(0, song);
    await _audioService.insertSongAt(targetIndex, song);
    notifyListeners();
  }

  /// Add song to the prioritized user queue (plays before upcoming playlist songs)
  Future<void> addToQueue(Song song) async {
    if (_currentSong == null) {
      await playSong(song, contextTitle: 'Queue');
      return;
    }
    // Insert after any existing user custom queue items, but ahead of playlist tracks
    final targetIndex = currentIndex + 1 + _userCustomQueue.length;
    _userCustomQueue.add(song);
    await _audioService.insertSongAt(targetIndex, song);
    notifyListeners();
  }

  /// Reorder upcoming songs
  Future<void> reorderUpcoming(int oldUpcomingIndex, int newUpcomingIndex) async {
    final baseIndex = currentIndex + 1;
    final actualOld = baseIndex + oldUpcomingIndex;
    final actualNew = baseIndex + newUpcomingIndex;

    // Sync _userCustomQueue if reordering falls inside user queue
    if (oldUpcomingIndex < _userCustomQueue.length && newUpcomingIndex < _userCustomQueue.length) {
      final song = _userCustomQueue.removeAt(oldUpcomingIndex);
      _userCustomQueue.insert(newUpcomingIndex, song);
    }

    await _audioService.reorderQueue(actualOld, actualNew);
    notifyListeners();
  }

  /// Remove an upcoming song from queue
  Future<void> removeUpcoming(int upcomingIndex) async {
    if (upcomingIndex < _userCustomQueue.length) {
      _userCustomQueue.removeAt(upcomingIndex);
    }
    final actualIndex = currentIndex + 1 + upcomingIndex;
    await _audioService.removeSongFromQueue(actualIndex);
    notifyListeners();
  }

  /// Clear all prioritized user custom queue songs (playlist songs remain untouched)
  Future<void> clearUserQueue() async {
    final count = _userCustomQueue.length;
    for (int i = 0; i < count; i++) {
      final actualIndex = currentIndex + 1;
      await _audioService.removeSongFromQueue(actualIndex);
    }
    _userCustomQueue.clear();
    notifyListeners();
  }

  /// Clear all upcoming songs from queue (both user queue and playlist)
  Future<void> clearUpcomingQueue() async {
    _userCustomQueue.clear();
    await _audioService.clearUpcomingQueue();
    notifyListeners();
  }

  /// Skip directly to a song in the queue by its index
  Future<void> skipToQueueItem(int index) async {
    _isManualTrackChange = true;
    _playbackError = null;
    try {
      await _audioService.seekToIndex(index);
    } catch (e) {
      _handlePlaybackException(e);
    }
    notifyListeners();
  }

  /// Toggle play/pause state (and re-initialize idle players automatically)
  Future<void> togglePlayPause() async {
    if (_isPlaying) {
      await _audioService.pause();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    if (_audioService.processingState == ProcessingState.idle &&
        _currentSong != null) {
      await playSong(
        _currentSong!,
        contextQueue: _queue.isNotEmpty ? _queue : [_currentSong!],
        contextTitle: _contextTitle,
      );
      return;
    }

    _playbackError = null;
    try {
      await _audioService.setVolume(_volume);
      await _audioService.play();
    } catch (e) {
      _handlePlaybackException(e);
    }
  }

  Future<void> pause() => _audioService.pause();

  Future<void> next() async {
    _isManualTrackChange = true;
    _playbackError = null;
    try {
      await _audioService.skipToNext();
    } catch (e) {
      _handlePlaybackException(e);
    }
  }

  Future<void> previous() async {
    _isManualTrackChange = true;
    _playbackError = null;
    try {
      await _audioService.skipToPrevious();
    } catch (e) {
      _handlePlaybackException(e);
    }
  }

  Future<void> seek(Duration position) => _audioService.seek(position);

  // ==========================================
  // SLEEP TIMER CONTROLS
  // ==========================================

  /// Starts a timed sleep timer with a smooth 5-second volume fade-out before pausing.
  void setSleepTimer(Duration duration) {
    _sleepTimer?.cancel();
    _stopAfterCurrentTrack = false;
    _sleepEndTrackId = null;

    if (duration <= Duration.zero) {
      _sleepRemaining = null;
      _audioService.setVolume(_volume);
      notifyListeners();
      return;
    }

    _sleepRemaining = duration;
    _audioService.setVolume(_volume);
    notifyListeners();

    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (_sleepRemaining == null) {
        timer.cancel();
        return;
      }

      final nextSeconds = _sleepRemaining!.inSeconds - 1;
      if (nextSeconds <= 0) {
        timer.cancel();
        _sleepRemaining = null;
        await _audioService.pause();
        // Restore user volume immediately after pausing so next manual play works cleanly
        await _audioService.setVolume(_volume);
        notifyListeners();
      } else {
        _sleepRemaining = Duration(seconds: nextSeconds);
        // Smooth fade-out during the final 5 seconds
        if (nextSeconds <= 5) {
          await _audioService.setVolume(_volume * (nextSeconds / 5.0));
        }
        notifyListeners();
      }
    });
  }

  /// Configures the player to pause automatically once the current track ends.
  void setSleepAtEndOfTrack() {
    _sleepTimer?.cancel();
    _sleepRemaining = null;
    _stopAfterCurrentTrack = true;
    _sleepEndTrackId = _currentSong?.id;
    _audioService.setVolume(_volume);
    notifyListeners();
  }

  /// Cancels any active sleep timer and restores full playback volume.
  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepRemaining = null;
    _stopAfterCurrentTrack = false;
    _sleepEndTrackId = null;
    _audioService.setVolume(_volume);
    notifyListeners();
  }

  /// Toggle shuffle mode
  Future<void> toggleShuffle() async {
    _isShuffle = !_isShuffle;
    await _audioService.setShuffleMode(_isShuffle);
    if (_storageService.isInitialized) {
      await _storageService.setShuffleMode(_isShuffle);
    }
    notifyListeners();
  }

  /// Cycle loop mode: Off -> All -> One -> Off
  Future<void> toggleRepeat() async {
    switch (_loopMode) {
      case LoopMode.off:
        _loopMode = LoopMode.all;
        break;
      case LoopMode.all:
        _loopMode = LoopMode.one;
        break;
      case LoopMode.one:
        _loopMode = LoopMode.off;
        break;
    }

    await _audioService.setLoopMode(_loopMode);
    if (_storageService.isInitialized) {
      await _storageService.setLoopMode(_loopMode.index);
    }
    notifyListeners();
  }

  /// Toggle favorite on the currently playing track
  Future<void> toggleFavorite() async {
    if (_currentSong == null) return;

    if (_storageService.isInitialized) {
      final updatedStatus = await _storageService.toggleFavorite(_currentSong!.id);
      _currentSong = _currentSong!.copyWith(isFavorite: updatedStatus);
      notifyListeners();
    }
  }

  // ==========================================
  // EQUALIZER & PLAYBACK SPEED CONTROLS
  // ==========================================

  /// Sets playback speed (e.g. 0.75x to 2.0x) and persists it to settings.
  Future<void> setPlaybackSpeed(double speed) async {
    _playbackSpeed = speed.clamp(0.5, 2.5);
    await _audioService.setSpeed(_playbackSpeed);
    if (_storageService.isInitialized) {
      await _storageService.setPlaybackSpeed(_playbackSpeed);
    }
    notifyListeners();
  }

  /// Enables or disables the hardware Android Equalizer.
  Future<void> setEqEnabled(bool enabled) async {
    _eqEnabled = enabled;
    await _audioService.setEqualizerEnabled(enabled);
    if (_storageService.isInitialized) {
      await _storageService.setEqEnabled(enabled);
    }
    notifyListeners();
  }

  /// Applies a named equalizer preset (Flat, Bass Boost, Pop, Rock, Acoustic, Vocal).
  Future<void> applyEqPreset(String presetName) async {
    final presetGains = eqPresets[presetName];
    if (presetGains == null) return;

    _eqPreset = presetName;
    _eqBandGains = List<double>.generate(
      _eqBandGains.length,
      (i) => i < presetGains.length
          ? presetGains[i].clamp(_eqMinDb, _eqMaxDb).toDouble()
          : 0.0,
    );

    if (!_eqEnabled && presetName != 'Flat') {
      _eqEnabled = true;
      await _audioService.setEqualizerEnabled(true);
      if (_storageService.isInitialized) {
        await _storageService.setEqEnabled(true);
      }
    }

    await _audioService.applyBandGains(_eqBandGains);
    if (_storageService.isInitialized) {
      await _storageService.setEqPreset(_eqPreset);
      await _storageService.setEqBands(_eqBandGains);
    }
    notifyListeners();
  }

  /// Adjusts an individual EQ band gain in decibels and marks preset as Custom.
  Future<void> setEqBandGain(int bandIndex, double gain) async {
    if (bandIndex < 0 || bandIndex >= _eqBandGains.length) return;

    final clamped = gain.clamp(_eqMinDb, _eqMaxDb).toDouble();
    final updated = List<double>.from(_eqBandGains);
    updated[bandIndex] = clamped;

    _eqBandGains = updated;
    _eqPreset = 'Custom';

    if (!_eqEnabled) {
      _eqEnabled = true;
      await _audioService.setEqualizerEnabled(true);
      if (_storageService.isInitialized) {
        await _storageService.setEqEnabled(true);
      }
    }

    await _audioService.setBandGain(bandIndex, clamped);
    if (_storageService.isInitialized) {
      await _storageService.setEqPreset(_eqPreset);
      await _storageService.setEqBands(_eqBandGains);
    }
    notifyListeners();
  }

  /// Resets EQ back to Flat (0 dB across all bands).
  Future<void> resetEqualizer() => applyEqPreset('Flat');

  // ==========================================
  // CROSSFADE CONTROLS
  // ==========================================

  /// Sets crossfade duration in seconds (0 = Off) and persists it.
  Future<void> setCrossfadeSeconds(int seconds) async {
    _crossfadeSeconds = seconds.clamp(0, 12);
    _audioService.setCrossfadeSeconds(_crossfadeSeconds);
    if (_storageService.isInitialized) {
      await _storageService.setCrossfadeSeconds(_crossfadeSeconds);
    }
    notifyListeners();
  }

  /// Determines the next track index eligible for crossfading, or null if none.
  int? computeNextIndexForCrossfade() {
    final q = queue;
    if (q.isEmpty) return null;
    final idx = currentIndex;
    if (idx + 1 < q.length) {
      return idx + 1;
    }
    if (_loopMode == LoopMode.all && q.length > 1) {
      return 0;
    }
    return null;
  }

  /// Returns true when active playback reaches the crossfade trigger window.
  bool shouldTriggerCrossfade(Duration position, Duration duration) {
    if (_crossfadeSeconds <= 0 || !_isPlaying) return false;
    if (_loopMode == LoopMode.one || _stopAfterCurrentTrack) return false;
    if (_audioService.isCrossfading) return false;
    if (duration <= Duration(seconds: _crossfadeSeconds + 2)) return false;
    final remaining = duration - position;
    if (remaining.isNegative || remaining > Duration(seconds: _crossfadeSeconds)) {
      return false;
    }
    return computeNextIndexForCrossfade() != null;
  }

  // ==========================================
  // PROGRESS & FORMATTING GETTERS
  // ==========================================

  /// Playback progress normalized from 0.0 to 1.0
  double get progress {
    if (_duration.inMilliseconds == 0) return 0.0;
    final val = _position.inMilliseconds / _duration.inMilliseconds;
    return val.clamp(0.0, 1.0);
  }

  String get formattedPosition => _formatDuration(_position);

  String get formattedDuration => _formatDuration(_duration);

  String get remainingDuration {
    final remaining = _duration - _position;
    if (remaining.isNegative) return '-0:00';
    return '-${_formatDuration(remaining)}';
  }

  static String _formatDuration(Duration d) {
    final minutes = d.inMinutes;
    final seconds = d.inSeconds % 60;
    final secondsPadded = seconds.toString().padLeft(2, '0');

    if (d.inHours > 0) {
      final hours = d.inHours;
      final minutesPadded = (minutes % 60).toString().padLeft(2, '0');
      return '$hours:$minutesPadded:$secondsPadded';
    }
    return '$minutes:$secondsPadded';
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _playerStateSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _indexSub?.cancel();
    super.dispose();
  }
}
