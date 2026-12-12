/// One exercise of the A/B/C program.
final class ProgramLine {
  const ProgramLine({
    required this.day,
    required this.exercise,
    required this.sets,
    required this.repMin,
    required this.repMax,
  });

  /// Wire value: `a` · `b` · `c` · `cardio` · `other`.
  final String day;
  final String exercise;
  final int sets;
  final int repMin;
  final int repMax;
}
