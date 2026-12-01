/// App-wide constants for Dynamics
class DynamicsConstants {
  // --- APP INFO ---
  static const String appName = 'Dynamics';
  static const String appTagline = 'Ad-Free Offline Music Experience';

  // --- HIVE BOX NAMES ---
  static const String boxSongs = 'dynamics_songs_box';
  static const String boxLyrics = 'dynamics_lyrics_box';
  static const String boxProfile = 'dynamics_profile_box';
  static const String boxSettings = 'dynamics_settings_box';
  static const String boxPlaylists = 'dynamics_playlists_box';

  // --- STORAGE KEYS ---
  static const String keyProfile = 'user_profile';
  static const String keyRepeatMode = 'repeat_mode';
  static const String keyShuffleMode = 'shuffle_mode';
  static const String keyEqEnabled = 'eq_enabled';
  static const String keyEqPreset = 'eq_preset';
  static const String keyEqBands = 'eq_bands';
  static const String keyPlaybackSpeed = 'playback_speed';
  static const String keyCrossfadeSeconds = 'crossfade_seconds';
  static const String keyCloudUploadKey = 'cloud_upload_key';
  static const String keyCloudApiUrl = 'cloud_api_url';

  // --- API ENDPOINTS ---
  static const String cloudApiBaseUrl = 'https://dynamics-cloud-api.dynamics-rey.workers.dev';
  static const String lrclibApiBase = 'https://lrclib.net/api/get';
  static const String lrclibSearchApiBase = 'https://lrclib.net/api/search';
  static const String itunesSearchApiBase = 'https://itunes.apple.com/search';

  // --- DEFAULTS ---
  static const String defaultUserName = 'Rey Cannavaro';
  static const String defaultUserBio = 'Living in Dynamics 🎧';
  static const int minListeningSecondsForPlayCount = 30;

  // --- SPECIAL PLAYLIST IDS ---
  static const String likedSongsPlaylistId = 'liked_songs';

  // --- SUPPORTED AUDIO EXTENSIONS ---
  static const List<String> supportedAudioExtensions = [
    'mp3',
    'flac',
    'm4a',
    'wav',
    'aac',
    'ogg',
  ];
}
