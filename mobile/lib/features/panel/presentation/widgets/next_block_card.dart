import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/presentation/models/today_labels.dart';

/// Sıradaki: the running or next block, filled in its area's plate colour,
/// with the one-tap ok. When no block is left, a quiet card says so.
class NextBlockCard extends StatelessWidget {
  const NextBlockCard({
    required this.board,
    required this.now,
    required this.onOk,
    super.key,
  });

  final TodayBoard board;

  /// `HH:MM`.
  final String now;
  final ValueChanged<BlockItem> onOk;

  @override
  Widget build(BuildContext context) {
    final next = board.nextAt(now);
    return next == null ? _quiet(context) : _hero(context, next);
  }

  Widget _hero(BuildContext context, BlockItem b) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final style = context.style;
    final fill = tokens.areas.of(b.area);
    final on = tokens.areas.on(b.area);
    final meta = [l10n.area(b.area), ?b.projectName].join(' · ');
    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(style.radiusXl),
        ),
        child: Padding(
          padding: tokens.heroInsets,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          b.start,
                          style: context.text.displayMedium?.copyWith(
                            color: on,
                          ),
                        ),
                        SizedBox(height: tokens.space.sm),
                        Text(
                          '${l10n.relative(b.start, now)} · '
                          '${l10n.panelEnds(b.end)}',
                          style: context.text.labelMedium?.copyWith(color: on),
                        ),
                      ],
                    ),
                  ),
                  _OkButton(
                    background: on,
                    foreground: fill,
                    onTap: () => onOk(b),
                  ),
                ],
              ),
              SizedBox(height: tokens.space.md),
              Text(
                b.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.text.headlineLarge?.copyWith(color: on),
              ),
              SizedBox(height: tokens.space.xs),
              Text(meta, style: context.text.bodyMedium?.copyWith(color: on)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quiet(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final style = context.style;
    final none = board.blocks.isEmpty;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.surface2,
        borderRadius: BorderRadius.circular(style.radiusXl),
      ),
      child: Padding(
        padding: tokens.heroInsets,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              none ? l10n.panelNoBlocks : l10n.panelBlocksOver,
              style: context.text.headlineLarge,
            ),
            SizedBox(height: tokens.space.xs),
            Text(
              none
                  ? l10n.panelNoBlocksHint
                  : l10n.panelBlocksOk(board.blocks.length, board.blocksDone),
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OkButton extends StatelessWidget {
  const _OkButton({
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = context.tokens.heroAction;
    return Semantics(
      button: true,
      label: context.l10n.panelOkHint,
      excludeSemantics: true,
      child: Material(
        color: background,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: d,
            child: Center(
              child: Text(
                context.l10n.panelOk,
                style: context.text.titleSmall?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
