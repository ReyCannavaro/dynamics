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
  int get currentIndex => _audioService.player.currentIndex ?? 0;

  String _contextTitle = 'Library';
  String get contextTitle => _contextTitle;

  final List<Song> _userCustomQueue = [];
  List<Song> get userQueue => List.unmodifiable(_userCustomQueue);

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

  Duration _position = Duration.zero;
  Duration get position => _position;

  Duration _duration = Duration.zero;
  Duration get duration => _duration;

  bool _isShuffle = false;
  bool get isShuffle => _isShuffle;

  LoopMode _loopMode = LoopMode.off;
  LoopMode get loopMode => _loopMode;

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
    }

    _listenToStreams();
  }

  void _listenToStreams() {
    _playerStateSub = _audioService.playerStateStream.listen((state) {
      final isNowPlaying = state.playing && state.processingState != ProcessingState.completed;
      if (_isPlaying != isNowPlaying) {
        _isPlaying = isNowPlaying;
        notifyListeners();
      }

      // Handle song completion tracking
      if (state.processingState == ProcessingState.completed) {
        _onSongCompleted();
      }
    });

    _positionSub = _audioService.positionStream.listen((pos) {
      _position = pos;
      _handleListeningMilestone(pos);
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
    }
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
    _milestoneCounted = false;
    _lastAccumulatedSecond = 0;
    _isManualTrackChange = true;
    notifyListeners();

    await _audioService.setVolume(1.0);
    await _audioService.setPlaylist(
      targetQueue,
      initialIndex: initialIndex >= 0 ? initialIndex : 0,
      autoPlay: true,
    );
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
    await _audioService.seekToIndex(index);
    notifyListeners();
  }

  /// Toggle play/pause state
  Future<void> togglePlayPause() async {
    if (_isPlaying) {
      await _audioService.pause();
    } else {
      await _audioService.setVolume(1.0);
      await _audioService.play();
    }
  }

  Future<void> play() async {
    await _audioService.setVolume(1.0);
    await _audioService.play();
  }

  Future<void> pause() => _audioService.pause();

  Future<void> next() async {
    _isManualTrackChange = true;
    await _audioService.skipToNext();
  }

  Future<void> previous() async {
    _isManualTrackChange = true;
    await _audioService.skipToPrevious();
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
      _audioService.setVolume(1.0);
      notifyListeners();
      return;
    }

    _sleepRemaining = duration;
    _audioService.setVolume(1.0);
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
        // Restore full volume immediately after pausing so next manual play works cleanly
        await _audioService.setVolume(1.0);
        notifyListeners();
      } else {
        _sleepRemaining = Duration(seconds: nextSeconds);
        // Smooth fade-out during the final 5 seconds
        if (nextSeconds <= 5) {
          await _audioService.setVolume(nextSeconds / 5.0);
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
    _audioService.setVolume(1.0);
    notifyListeners();
  }

  /// Cancels any active sleep timer and restores full playback volume.
  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepRemaining = null;
    _stopAfterCurrentTrack = false;
    _sleepEndTrackId = null;
    _audioService.setVolume(1.0);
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
