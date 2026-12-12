import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/generated/app_localizations.dart';
import 'package:planlayici/core/theme/app_theme.dart';
import 'package:planlayici/core/utils/formatters.dart';

/// Pumps [child] inside the app's theme and tr localizations.
Future<void> pumpScreen(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
}) async {
  await initializeDateFormatting(AppFormat.locale);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(brightness: brightness),
      locale: AppLocalizations.supportedLocales.first,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
  await tester.pump();
}
