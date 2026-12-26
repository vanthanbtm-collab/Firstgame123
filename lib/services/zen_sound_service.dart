import 'dart:async';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';

/// Minimal audio player interface so tests can inject a silent/fake player
/// without requiring native `audioplayers` platform channels.
abstract interface class IZenSoundService {
  bool get isEnabled;
  void setEnabled(bool enabled);
  Future<void> preload();
  void playEscape(int comboCount);
  void playBlocked();
  void playUndo();
  void playHint();
  void playStarBreak();
  void playLevelComplete();
  void playLevelFail();
}

/// Offline-first Zen pentatonic sound effects service backed by `flame_audio`.
///
/// Uses low-latency SoundPool playback on Android/iOS and wraps every native
/// audio call in `try-catch` so unit tests or headless environments never fail.
class ZenSoundService implements IZenSoundService {
  static const int pentatonicNoteCount = 8;

  static const List<String> _allAudioFiles = <String>[
    'escape_0.wav',
    'escape_1.wav',
    'escape_2.wav',
    'escape_3.wav',
    'escape_4.wav',
    'escape_5.wav',
    'escape_6.wav',
    'escape_7.wav',
    'blocked.wav',
    'undo.wav',
    'hint.wav',
    'star_break.wav',
    'level_complete.wav',
    'level_fail.wav',
  ];

  bool _enabled;
  bool _preloaded = false;

  ZenSoundService({bool initialEnabled = true}) : _enabled = initialEnabled;

  @override
  bool get isEnabled => _enabled;

  @override
  void setEnabled(bool enabled) {
    _enabled = enabled;
  }

  @override
  Future<void> preload() async {
    if (_preloaded) return;
    try {
      await FlameAudio.audioCache.loadAll(_allAudioFiles);
      _preloaded = true;
    } catch (error) {
      debugPrint('ZenSoundService: preload skipped: $error');
    }
  }

  @override
  void playEscape(int comboCount) {
    final int safeIndex = ((comboCount <= 1 ? 0 : comboCount - 1)).clamp(
      0,
      pentatonicNoteCount - 1,
    );
    _play('escape_$safeIndex.wav', volume: 0.72);
  }

  @override
  void playBlocked() => _play('blocked.wav', volume: 0.65);

  @override
  void playUndo() => _play('undo.wav', volume: 0.58);

  @override
  void playHint() => _play('hint.wav', volume: 0.68);

  @override
  void playStarBreak() => _play('star_break.wav', volume: 0.72);

  @override
  void playLevelComplete() => _play('level_complete.wav', volume: 0.80);

  @override
  void playLevelFail() => _play('level_fail.wav', volume: 0.65);

  void _play(String file, {required double volume}) {
    if (!_enabled) return;
    unawaited(_playSafely(file, volume));
  }

  Future<void> _playSafely(String file, double volume) async {
    try {
      await FlameAudio.play(file, volume: volume);
    } catch (error) {
      debugPrint('ZenSoundService: failed to play $file: $error');
    }
  }
}

/// Silent no-op implementation useful for headless unit/widget tests.
class NoOpZenSoundService implements IZenSoundService {
  bool _enabled = true;

  @override
  bool get isEnabled => _enabled;

  @override
  void setEnabled(bool enabled) => _enabled = enabled;

  @override
  Future<void> preload() async {}

  @override
  void playEscape(int comboCount) {}

  @override
  void playBlocked() {}

  @override
  void playUndo() {}

  @override
  void playHint() {}

  @override
  void playStarBreak() {}

  @override
  void playLevelComplete() {}

  @override
  void playLevelFail() {}
}
