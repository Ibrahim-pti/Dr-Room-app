import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistent favorites store supporting Nurses (`nurse`), Labs (`lab`),
/// and legacy Doctor entries (`doctor`) without ID collisions.
class FavoriteProvider extends ChangeNotifier {
  static const String _storageKey = 'favorite_providers_v1';

  final List<Map<String, dynamic>> _favorites = [];
  bool _loaded = false;

  FavoriteProvider({bool loadFromStorage = true}) {
    if (loadFromStorage) {
      _loadFromPrefs();
    }
  }

  /// Safe lookup so screens rendered inside isolated widget tests without an
  /// ancestor [FavoriteProvider] do not crash.
  static FavoriteProvider? maybeOf(
    BuildContext context, {
    bool listen = true,
  }) {
    try {
      return Provider.of<FavoriteProvider>(context, listen: listen);
    } on ProviderNotFoundException {
      return null;
    }
  }

  List<Map<String, dynamic>> get allFavorites => List.unmodifiable(_favorites);

  List<Map<String, dynamic>> get favoriteNurses => _favorites
      .where((item) => resolvedType(item) == 'nurse')
      .toList(growable: false);

  List<Map<String, dynamic>> get favoriteLabs => _favorites
      .where((item) => resolvedType(item) == 'lab')
      .toList(growable: false);

  List<Map<String, dynamic>> get favoriteNursesAndLabs => _favorites
      .where((item) {
        final t = resolvedType(item);
        return t == 'nurse' || t == 'lab';
      })
      .toList(growable: false);

  /// Kept for backward compatibility with callers expecting `favoriteDoctors`.
  List<Map<String, dynamic>> get favoriteDoctors => favoriteNursesAndLabs;

  static String resolvedType(
    Map<String, dynamic> item, {
    String? explicitType,
  }) {
    final raw = (explicitType ??
            item['favorite_type'] ??
            item['_favorite_type'] ??
            '')
        .toString()
        .trim()
        .toLowerCase();
    if (raw == 'nurse' || raw == 'lab' || raw == 'doctor') {
      return raw;
    }
    if (item.containsKey('tests') ||
        item.containsKey('packages') ||
        item.containsKey('home_sample_collection')) {
      return 'lab';
    }
    if (item.containsKey('service_type') || item.containsKey('nurse_id')) {
      return 'nurse';
    }
    return 'doctor';
  }

  static String _entryKey(dynamic id, String type) =>
      '${type.trim().toLowerCase()}:${id?.toString().trim() ?? ''}';

  bool isFavorite(dynamic id, {String type = 'doctor'}) {
    final targetKey = _entryKey(id, type);
    return _favorites.any(
      (item) => _entryKey(item['id'], resolvedType(item)) == targetKey,
    );
  }

  void toggleFavorite(Map<String, dynamic> item, {String? type}) {
    final resolved = resolvedType(item, explicitType: type);
    final normalized = Map<String, dynamic>.from(item);
    normalized['favorite_type'] = resolved;

    final targetKey = _entryKey(normalized['id'], resolved);
    final index = _favorites.indexWhere(
      (existing) =>
          _entryKey(existing['id'], resolvedType(existing)) == targetKey,
    );
    if (index >= 0) {
      _favorites.removeAt(index);
    } else {
      _favorites.insert(0, normalized);
    }
    notifyListeners();
    _saveToPrefs();
  }

  Future<void> _loadFromPrefs() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _favorites
          ..clear()
          ..addAll(
            decoded.whereType<Map>().map(
              (m) => Map<String, dynamic>.from(m),
            ),
          );
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(_favorites));
    } catch (_) {}
  }

  /// Called on logout — favourites belong to the patient who chose them.
  void clear() {
    _favorites.clear();
    notifyListeners();
    _saveToPrefs();
  }
}
