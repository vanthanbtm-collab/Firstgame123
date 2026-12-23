import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';
import 'package:star_arrow_escape/contracts/game_contracts.dart';

/// Offline-first progress store backed by `shared_preferences`.
///
/// Persists:
/// - Highest unlocked campaign level (monotonic, never regresses below 1).
/// - Set of unlocked constellation mask IDs.
/// - Daily Constellation completion ISO dates (`YYYY-MM-DD`) and consecutive
///   daily streak calculation.
class LocalProgressRepository implements IProgressRepository {
  static const String keyHighestUnlockedLevel =
      'starpath_highest_unlocked_level';
  static const String keyUnlockedMaskIds = 'starpath_unlocked_mask_ids';
  static const String keyDailyCompletedDates = 'starpath_daily_completed_dates';

  static final RegExp _isoDatePrefixPattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})',
  );

  final Future<SharedPreferences> Function() _prefsProvider;
  final DateTime Function() _now;
  SharedPreferences? _cachedPrefs;

  LocalProgressRepository({
    Future<SharedPreferences> Function()? prefsProvider,
    DateTime Function()? now,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
       _now = now ?? DateTime.now;

  Future<SharedPreferences> _getPrefs() async {
    return _cachedPrefs ??= await _prefsProvider();
  }

  @override
  Future<int> getHighestUnlockedLevel() async {
    final prefs = await _getPrefs();
    final stored = prefs.getInt(keyHighestUnlockedLevel) ?? 1;
    return math.max(1, stored);
  }

  @override
  Future<void> saveHighestUnlockedLevel(int level) async {
    if (level < 1) {
      return;
    }
    final prefs = await _getPrefs();
    final current = math.max(1, prefs.getInt(keyHighestUnlockedLevel) ?? 1);
    final next = math.max(current, level);
    await prefs.setInt(keyHighestUnlockedLevel, next);
  }

  @override
  Future<Set<String>> getUnlockedMaskIds() async {
    final prefs = await _getPrefs();
    final stored = prefs.getStringList(keyUnlockedMaskIds) ?? const <String>[];
    return stored.where((id) => id.trim().isNotEmpty).toSet();
  }

  @override
  Future<void> unlockMaskId(String maskId) async {
    final normalized = maskId.trim();
    if (normalized.isEmpty) {
      return;
    }
    final prefs = await _getPrefs();
    final updated = await getUnlockedMaskIds()
      ..add(normalized);
    final sorted = updated.toList()..sort();
    await prefs.setStringList(keyUnlockedMaskIds, sorted);
  }

  /// Returns all recorded daily completion dates normalized to `YYYY-MM-DD`.
  Future<Set<String>> getCompletedDailyDates() async {
    final prefs = await _getPrefs();
    final stored =
        prefs.getStringList(keyDailyCompletedDates) ?? const <String>[];
    final result = <String>{};
    for (final raw in stored) {
      final parsed = _tryParseDateOnly(raw);
      if (parsed != null) {
        result.add(_formatUtcDate(parsed));
      }
    }
    return result;
  }

  @override
  Future<void> markDailyCompleted(String isoDate) async {
    final parsed = _tryParseDateOnly(isoDate);
    if (parsed == null) {
      throw FormatException('Invalid ISO date for daily completion', isoDate);
    }

    final normalized = _formatUtcDate(parsed);
    final prefs = await _getPrefs();
    final dates = await getCompletedDailyDates()
      ..add(normalized);
    final sorted = dates.toList()..sort();
    await prefs.setStringList(keyDailyCompletedDates, sorted);
  }

  @override
  Future<int> getDailyStreak() async {
    final completedDates = await getCompletedDailyDates();
    if (completedDates.isEmpty) {
      return 0;
    }

    final now = _now();
    final todayUtc = DateTime.utc(now.year, now.month, now.day);
    final yesterdayUtc = todayUtc.subtract(const Duration(days: 1));

    DateTime cursor;
    if (completedDates.contains(_formatUtcDate(todayUtc))) {
      cursor = todayUtc;
    } else if (completedDates.contains(_formatUtcDate(yesterdayUtc))) {
      cursor = yesterdayUtc;
    } else {
      return 0;
    }

    var streak = 0;
    while (completedDates.contains(_formatUtcDate(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// Parses an ISO-8601 date (`YYYY-MM-DD` or full timestamp) into a UTC
  /// date-only [DateTime], rejecting impossible calendar dates like `2026-02-30`.
  static DateTime? _tryParseDateOnly(String raw) {
    final trimmed = raw.trim();
    final match = _isoDatePrefixPattern.firstMatch(trimmed);
    if (match == null) {
      return null;
    }

    // If extra characters follow YYYY-MM-DD, ensure the full string is valid ISO-8601.
    if (trimmed.length > 10 && DateTime.tryParse(trimmed) == null) {
      return null;
    }

    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) {
      return null;
    }

    final candidate = DateTime.utc(year, month, day);
    if (candidate.year != year ||
        candidate.month != month ||
        candidate.day != day) {
      return null;
    }
    return candidate;
  }

  static String _formatUtcDate(DateTime utcDate) {
    final y = utcDate.year.toString().padLeft(4, '0');
    final m = utcDate.month.toString().padLeft(2, '0');
    final d = utcDate.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
