import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/core/l10n/generated/app_localizations.dart';

/// `context.l10n`.
extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// `Failure.messageKey` → localized text.
extension FailureMessage on AppLocalizations {
  String failure(Failure f) => switch (f.messageKey) {
    'errorNetwork' => errorNetwork,
    'errorTimeout' => errorTimeout,
    'errorSessionExpired' => errorSessionExpired,
    'errorForbidden' => errorForbidden,
    'errorNotFound' => errorNotFound,
    'errorValidation' => errorValidation,
    'errorStorage' => errorStorage,
    'errorInvalidCredentials' => errorInvalidCredentials,
    'errorUserLocked' => errorUserLocked,
    'errorRateLimited' => errorRateLimited,
    'errorServer' => errorServer,
    _ => errorUnexpected,
  };
}
