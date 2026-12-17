import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/app/di/injection.dart';
import 'package:planlayici/app/env/app_env.dart';
import 'package:planlayici/core/l10n/generated/app_localizations.dart';
import 'package:planlayici/core/theme/app_theme.dart';
import 'package:planlayici/core/theme/theme_controller.dart';

/// One `MaterialApp.router`: theme (light + dark, as [ThemeController]
/// picks), tr locale, flavor banner.
class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    final env = getIt<AppEnv>();
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: getIt<ThemeController>(),
      builder: (context, mode, _) => MaterialApp.router(
        routerConfig: getIt<GoRouter>(),
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
        theme: AppTheme.build(brightness: Brightness.light),
        darkTheme: AppTheme.build(brightness: Brightness.dark),
        themeMode: mode,
        locale: AppLocalizations.supportedLocales.first,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        debugShowCheckedModeBanner: false,
        builder: (context, child) {
          final page = child ?? const SizedBox.shrink();
          return env.flavor.isProd
              ? page
              : Banner(
                  message: env.flavor.name.toUpperCase(),
                  location: BannerLocation.topEnd,
                  child: page,
                );
        },
      ),
    );
  }
}
