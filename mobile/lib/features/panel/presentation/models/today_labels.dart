import 'package:planlayici/core/l10n/generated/app_localizations.dart';
import 'package:planlayici/core/utils/life_area.dart';

/// Wire values and areas → Turkish labels.
extension TodayLabels on AppLocalizations {
  String area(LifeArea a) => switch (a) {
    LifeArea.work => taskAreaWork,
    LifeArea.course => taskAreaCourse,
    LifeArea.gym => taskAreaGym,
    LifeArea.nutrition => taskAreaNutrition,
    LifeArea.personal => taskAreaPersonal,
  };

  String meal(String wire) => switch (wire) {
    'breakfast' => mealBreakfast,
    'snack' => mealSnack,
    'lunch' => mealLunch,
    'pre_workout' => mealPreWorkout,
    'post_workout' => mealPostWorkout,
    'dinner' => mealDinner,
    _ => mealNight,
  };

  String deadlineKind(String wire) => switch (wire) {
    'midterm' => deadlineMidterm,
    'final' => deadlineFinal,
    'quiz' => deadlineQuiz,
    'assignment' => deadlineAssignment,
    'project' => deadlineProject,
    'presentation' => deadlinePresentation,
    _ => deadlineOther,
  };

  /// `25 dk sonra` · `1 sa 20 dk sonra` · `Şimdi`, for a block starting at
  /// [start] seen at [now] (both `HH:MM`).
  String relative(String start, String now) {
    final m = _minutes(start) - _minutes(now);
    if (m <= 0) return panelNow;
    return m < 60 ? panelInMinutes(m) : panelInHours(m ~/ 60, m % 60);
  }

  /// `3 gün gecikti` or `bugün`.
  String due(int overdueDays) =>
      overdueDays > 0 ? panelOverdueDays(overdueDays) : panelToday;

  static int _minutes(String hhmm) {
    final p = hhmm.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }
}
