import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_controller.dart';

void main() {
  test('parse reads saved names and falls back to system', () {
    expect(ThemeController.parse('dark'), ThemeMode.dark);
    expect(ThemeController.parse('light'), ThemeMode.light);
    expect(ThemeController.parse(null), ThemeMode.system);
    expect(ThemeController.parse('sepia'), ThemeMode.system);
  });

  test('select applies, notifies and saves only a new choice', () async {
    final saved = <ThemeMode>[];
    final c = ThemeController(
      initial: ThemeMode.system,
      save: (m) async => saved.add(m),
    );
    var notified = 0;
    c.addListener(() => notified++);

    await c.select(ThemeMode.dark);
    await c.select(ThemeMode.dark);
    await c.select(ThemeMode.light);

    expect(c.value, ThemeMode.light);
    expect(notified, 2);
    expect(saved, [ThemeMode.dark, ThemeMode.light]);
    c.dispose();
  });
}
