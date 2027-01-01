import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User preferences: appearance, interests, hidden / read repos, search
/// history and the daily reminder flag. Persisted in SharedPreferences.
class SettingsService extends ChangeNotifier {
  static const _kThemeMode = 'gitget_theme_mode_v1';
  static const _kInterests = 'gitget_interests_v1';
  static const _kInterestsChosen = 'gitget_interests_chosen_v1';
  static const _kHidden = 'gitget_hidden_repos_v1';
  static const _kRead = 'gitget_read_repos_v1';
  static const _kSearchHistory = 'gitget_search_history_v1';
  static const _kPreferOriginal = 'gitget_prefer_original_v1';
  static const _kDailyReminder = 'gitget_daily_reminder_v1';

  static const int maxSearchHistory = 12;
  static const int maxReadIds = 600;

  static const List<String> interestOptions = [
    'AI',
    'MCP',
    'Skill',
    'Frontend',
    'Mobile',
    'Backend',
    'Tools',
    'Game',
  ];

  ThemeMode _themeMode = ThemeMode.system;
  Set<String> _interests = {};
  bool _interestsChosen = false;
  final Set<String> _hiddenIds = {};
  final List<String> _readIds = [];
  final List<String> _searchHistory = [];
  bool _preferOriginal = false;
  bool _dailyReminder = false;
  bool _loaded = false;

  ThemeMode get themeMode => _themeMode;
  Set<String> get interests => Set.unmodifiable(_interests);
  bool get interestsChosen => _interestsChosen;
  Set<String> get hiddenIds => Set.unmodifiable(_hiddenIds);
  List<String> get searchHistory => List.unmodifiable(_searchHistory);
  bool get preferOriginal => _preferOriginal;
  bool get dailyReminder => _dailyReminder;
  bool get isLoaded => _loaded;

  Future<void> init() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final mode = prefs.getString(_kThemeMode);
      _themeMode = switch (mode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      _interests = (prefs.getStringList(_kInterests) ?? const []).toSet();
      _interestsChosen = prefs.getBool(_kInterestsChosen) ?? false;
      _hiddenIds.addAll(prefs.getStringList(_kHidden) ?? const []);
      _readIds.addAll(prefs.getStringList(_kRead) ?? const []);
      _searchHistory.addAll(prefs.getStringList(_kSearchHistory) ?? const []);
      _preferOriginal = prefs.getBool(_kPreferOriginal) ?? false;
      _dailyReminder = prefs.getBool(_kDailyReminder) ?? false;
    } catch (_) {
      // Ignore corrupted preferences
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    await _persistString(
        _kThemeMode,
        switch (mode) {
          ThemeMode.light => 'light',
          ThemeMode.dark => 'dark',
          ThemeMode.system => 'system',
        });
  }

  Future<void> setInterests(Set<String> values) async {
    _interests = values.where(interestOptions.contains).toSet();
    _interestsChosen = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kInterests, _interests.toList());
    await prefs.setBool(_kInterestsChosen, true);
  }

  Future<void> skipInterestsChoice() async {
    _interestsChosen = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kInterestsChosen, true);
  }

  Future<void> setPreferOriginal(bool value) async {
    _preferOriginal = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kPreferOriginal, value);
  }

  Future<void> setDailyReminder(bool value) async {
    _dailyReminder = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDailyReminder, value);
  }

  bool isHidden(String id) => _hiddenIds.contains(id);

  Future<void> hideRepo(String id) async {
    if (!_hiddenIds.add(id)) return;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kHidden, _hiddenIds.toList());
  }

  Future<void> unhideRepo(String id) async {
    if (!_hiddenIds.remove(id)) return;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kHidden, _hiddenIds.toList());
  }

  Future<void> clearHidden() async {
    _hiddenIds.clear();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kHidden);
  }

  bool isRead(String id) => _readIds.contains(id);

  Future<void> markRead(String id) async {
    if (_readIds.contains(id)) return;
    _readIds.add(id);
    if (_readIds.length > maxReadIds) {
      _readIds.removeRange(0, _readIds.length - maxReadIds);
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kRead, _readIds);
  }

  Future<void> addSearchHistory(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    _searchHistory.removeWhere((e) => e.toLowerCase() == q.toLowerCase());
    _searchHistory.insert(0, q);
    if (_searchHistory.length > maxSearchHistory) {
      _searchHistory.removeRange(maxSearchHistory, _searchHistory.length);
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kSearchHistory, _searchHistory);
  }

  Future<void> removeSearchHistory(String query) async {
    _searchHistory.remove(query);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kSearchHistory, _searchHistory);
  }

  Future<void> clearSearchHistory() async {
    _searchHistory.clear();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kSearchHistory);
  }

  Future<void> _persistString(String key, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } catch (_) {
      // Ignore persistence errors
    }
  }
}

/// Makes [SettingsService] available to any widget without threading it
/// through constructors.
class SettingsScope extends InheritedNotifier<SettingsService> {
  const SettingsScope({
    super.key,
    required SettingsService super.notifier,
    required super.child,
  });

  /// Subscribes to preference changes.
  static SettingsService? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<SettingsScope>()
        ?.notifier;
  }

  static SettingsService of(BuildContext context) => maybeOf(context)!;

  /// Reads the service without registering a dependency (safe in initState).
  static SettingsService? read(BuildContext context) {
    return context.getInheritedWidgetOfExactType<SettingsScope>()?.notifier;
  }
}
