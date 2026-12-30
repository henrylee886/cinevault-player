import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/repo_models.dart';

/// Persists custom source profiles, active selections, favorites, and resume history.
class StorageService {
  static const _kProfiles = 'cv_saved_profiles_v1';
  static const _kActiveProfileId = 'cv_active_profile_id_v1';
  static const _kHistory = 'cv_watch_history_v1';
  static const _kFavorites = 'cv_favorites_v1';
  static const _kSearchHistory = 'cv_search_history_v1';
  static const _kPlaybackSpeed = 'cv_playback_speed_v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _store async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<List<SavedSourceProfile>> loadProfiles() async {
    final prefs = await _store;
    final raw = prefs.getString(_kProfiles);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(SavedSourceProfile.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveProfiles(List<SavedSourceProfile> profiles) async {
    final prefs = await _store;
    await prefs.setString(
      _kProfiles,
      jsonEncode(profiles.map((p) => p.toJson()).toList()),
    );
  }

  Future<String?> loadActiveProfileId() async {
    final prefs = await _store;
    return prefs.getString(_kActiveProfileId);
  }

  Future<void> saveActiveProfileId(String id) async {
    final prefs = await _store;
    await prefs.setString(_kActiveProfileId, id);
  }

  Future<List<WatchHistoryEntry>> loadHistory() async {
    final prefs = await _store;
    final raw = prefs.getString(_kHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(WatchHistoryEntry.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<WatchHistoryEntry> history) async {
    final prefs = await _store;
    final trimmed = history.take(100).toList();
    await prefs.setString(
      _kHistory,
      jsonEncode(trimmed.map((h) => h.toJson()).toList()),
    );
  }

  Future<List<VodItem>> loadFavorites() async {
    final prefs = await _store;
    final raw = prefs.getString(_kFavorites);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(VodItem.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveFavorites(List<VodItem> favorites) async {
    final prefs = await _store;
    await prefs.setString(
      _kFavorites,
      jsonEncode(favorites.map((f) => f.toJson()).toList()),
    );
  }

  Future<List<String>> loadSearchHistory() async {
    final prefs = await _store;
    return prefs.getStringList(_kSearchHistory) ?? [];
  }

  Future<void> saveSearchHistory(List<String> items) async {
    final prefs = await _store;
    await prefs.setStringList(_kSearchHistory, items.take(20).toList());
  }

  Future<double> loadPlaybackSpeed() async {
    final prefs = await _store;
    return prefs.getDouble(_kPlaybackSpeed) ?? 1.0;
  }

  Future<void> savePlaybackSpeed(double speed) async {
    final prefs = await _store;
    await prefs.setDouble(_kPlaybackSpeed, speed);
  }
}
