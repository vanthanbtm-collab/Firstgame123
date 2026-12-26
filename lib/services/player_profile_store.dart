import 'package:shared_preferences/shared_preferences.dart';

/// Immutable snapshot of local player profile & preferences.
class PlayerProfile {
  final String? playerName;
  final bool soundEnabled;
  final bool hapticsEnabled;
  final bool hasSeenTutorialHint;

  const PlayerProfile({
    this.playerName,
    this.soundEnabled = true,
    this.hapticsEnabled = true,
    this.hasSeenTutorialHint = false,
  });

  bool get hasPlayerName => playerName != null && playerName!.trim().isNotEmpty;

  PlayerProfile copyWith({
    String? playerName,
    bool? soundEnabled,
    bool? hapticsEnabled,
    bool? hasSeenTutorialHint,
  }) {
    return PlayerProfile(
      playerName: playerName ?? this.playerName,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      hasSeenTutorialHint: hasSeenTutorialHint ?? this.hasSeenTutorialHint,
    );
  }
}

/// Persistence contract for player callsign and Sound/Haptics/Tutorial prefs.
abstract interface class IPlayerProfileStore {
  Future<PlayerProfile> loadProfile();
  Future<void> savePlayerName(String name);
  Future<void> saveSoundEnabled(bool enabled);
  Future<void> saveHapticsEnabled(bool enabled);
  Future<void> markTutorialHintSeen();
}

/// Offline-first [IPlayerProfileStore] backed by `shared_preferences`.
class LocalPlayerProfileStore implements IPlayerProfileStore {
  static const String keyPlayerName = 'cosmodrift_player_name';
  static const String keySoundEnabled = 'cosmodrift_sound_enabled';
  static const String keyHapticsEnabled = 'cosmodrift_haptics_enabled';
  static const String keyTutorialHintSeen = 'cosmodrift_tutorial_hint_seen';

  final Future<SharedPreferences> Function() _prefsProvider;
  SharedPreferences? _cachedPrefs;

  LocalPlayerProfileStore({Future<SharedPreferences> Function()? prefsProvider})
    : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  Future<SharedPreferences> _getPrefs() async {
    return _cachedPrefs ??= await _prefsProvider();
  }

  @override
  Future<PlayerProfile> loadProfile() async {
    final prefs = await _getPrefs();
    final rawName = prefs.getString(keyPlayerName)?.trim();
    return PlayerProfile(
      playerName: (rawName == null || rawName.isEmpty) ? null : rawName,
      soundEnabled: prefs.getBool(keySoundEnabled) ?? true,
      hapticsEnabled: prefs.getBool(keyHapticsEnabled) ?? true,
      hasSeenTutorialHint: prefs.getBool(keyTutorialHintSeen) ?? false,
    );
  }

  @override
  Future<void> savePlayerName(String name) async {
    final normalized = name.trim();
    if (normalized.isEmpty) return;
    final prefs = await _getPrefs();
    await prefs.setString(keyPlayerName, normalized);
  }

  @override
  Future<void> saveSoundEnabled(bool enabled) async {
    final prefs = await _getPrefs();
    await prefs.setBool(keySoundEnabled, enabled);
  }

  @override
  Future<void> saveHapticsEnabled(bool enabled) async {
    final prefs = await _getPrefs();
    await prefs.setBool(keyHapticsEnabled, enabled);
  }

  @override
  Future<void> markTutorialHintSeen() async {
    final prefs = await _getPrefs();
    await prefs.setBool(keyTutorialHintSeen, true);
  }
}

/// In-memory [IPlayerProfileStore] useful for unit and widget tests.
class InMemoryPlayerProfileStore implements IPlayerProfileStore {
  PlayerProfile _profile;

  InMemoryPlayerProfileStore({
    PlayerProfile initialProfile = const PlayerProfile(),
  }) : _profile = initialProfile;

  PlayerProfile get profile => _profile;

  @override
  Future<PlayerProfile> loadProfile() async => _profile;

  @override
  Future<void> savePlayerName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _profile = _profile.copyWith(playerName: trimmed);
  }

  @override
  Future<void> saveSoundEnabled(bool enabled) async {
    _profile = _profile.copyWith(soundEnabled: enabled);
  }

  @override
  Future<void> saveHapticsEnabled(bool enabled) async {
    _profile = _profile.copyWith(hapticsEnabled: enabled);
  }

  @override
  Future<void> markTutorialHintSeen() async {
    _profile = _profile.copyWith(hasSeenTutorialHint: true);
  }
}
