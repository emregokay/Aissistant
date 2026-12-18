import 'package:material_ui/material_ui.dart';

/// Duration and easing tokens.
abstract final class AppMotion {
  /// A skeleton never appears before this (standards/loading-empty-...).
  static const skeletonDelay = Duration(milliseconds: 200);

  /// A Bugün stack opening or closing.
  static const expand = Duration(milliseconds: 320);

  /// Extra delay per card as an opened stack lays its cards out.
  static const stagger = Duration(milliseconds: 45);

  /// A tile sinking under the finger and springing back.
  static const press = Duration(milliseconds: 120);

  /// Siblings dimming while a stack is open.
  static const dim = Duration(milliseconds: 200);

  /// The tab bar's lens sliding to a newly selected destination.
  static const slide = Duration(milliseconds: 420);

  /// A tab glyph's small wiggle as its destination becomes selected.
  static const shake = Duration(milliseconds: 460);

  static const Curve easeOut = Curves.easeOutCubic;

  /// [d], or zero when the user asked for reduced motion.
  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;
}
