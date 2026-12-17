import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/storage/prefs_store.dart';
import 'package:planlayici/core/storage/storage_keys.dart';

/// The app's light or dark choice ([ThemeMode.system] until the owner picks
/// one), kept on the device. The app root rebuilds its theme on change.
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController({required ThemeMode initial, required this.save})
    : super(initial);

  /// Reads the saved choice from [prefs] and writes every new one there.
  factory ThemeController.fromPrefs(PrefsStore prefs) => ThemeController(
    initial: parse(prefs.getString(StorageKeys.themeMode)),
    save: (m) => prefs.setString(StorageKeys.themeMode, m.name),
  );

  /// Persists a choice.
  final Future<void> Function(ThemeMode mode) save;

  /// A stored name back to its mode; anything unknown is the system's.
  static ThemeMode parse(String? name) => ThemeMode.values.firstWhere(
    (m) => m.name == name,
    orElse: () => ThemeMode.system,
  );

  /// Applies [mode] at once and saves it.
  Future<void> select(ThemeMode mode) async {
    if (mode == value) return;
    value = mode;
    await save(mode);
  }
}
