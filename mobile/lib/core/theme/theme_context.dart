import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_style.dart';
import 'package:planlayici/core/theme/app_tokens.dart';

/// `context.colors` / `.text` / `.tokens` / `.style`.
extension ThemeContext on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  AppTokens get tokens => Theme.of(this).extension<AppTokens>()!;
  AppStyle get style => Theme.of(this).extension<AppStyle>()!;
}
