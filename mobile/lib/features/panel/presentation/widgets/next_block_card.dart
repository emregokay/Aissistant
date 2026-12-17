import 'package:lucide_icons_flutter/lucide_icons_500.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/app_tokens.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/presentation/models/today_labels.dart';

/// Sıradaki: the one dark card. The running or next block with its time,
/// the day's blocks as segments, and the full-width ok. When no block is
/// left it says so.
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
    final tokens = context.tokens;
    final style = context.style;
    final next = board.nextAt(now);
    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: tokens.heroFill,
          borderRadius: style.cardRadius,
          border: Border.all(color: tokens.chrome.heroEdge),
          boxShadow: style.shadow3,
        ),
        child: Padding(
          padding: tokens.cardInsets,
          child: next == null ? _quiet(context) : _next(context, next),
        ),
      ),
    );
  }

  Widget _next(BuildContext context, BlockItem b) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final chrome = tokens.chrome;
    final text = context.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: _AreaChip(block: b),
              ),
            ),
            SizedBox(width: tokens.space.md),
            _Pill(
              child: Text(
                l10n.relative(b.start, now),
                style: text.labelMedium?.copyWith(
                  color: chrome.onHero,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTypography.tabular.fontFeatures,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.space.lg),
        Text(
          l10n.panelNext,
          style: text.labelMedium?.copyWith(color: chrome.onHeroMuted),
        ),
        SizedBox(height: tokens.space.xs),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: b.start),
              TextSpan(
                text: ' – ${b.end}',
                style: text.headlineSmall?.copyWith(
                  color: chrome.onHeroMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          style: text.displayMedium?.copyWith(color: chrome.onHero),
        ),
        SizedBox(height: tokens.space.sm),
        Text(
          b.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: text.titleLarge?.copyWith(color: chrome.onHero),
        ),
        SizedBox(height: tokens.space.lg),
        _DaySegments(board: board, current: b),
        SizedBox(height: tokens.space.lg),
        _OkButton(onTap: () => onOk(b)),
      ],
    );
  }

  Widget _quiet(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final chrome = tokens.chrome;
    final none = board.blocks.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          none ? l10n.panelNoBlocks : l10n.panelBlocksOver,
          style: context.text.titleLarge?.copyWith(color: chrome.onHero),
        ),
        SizedBox(height: tokens.space.xs),
        Text(
          none
              ? l10n.panelNoBlocksHint
              : l10n.panelBlocksOk(board.blocks.length, board.blocksDone),
          style: context.text.bodyMedium?.copyWith(color: chrome.onHeroMuted),
        ),
        if (!none) ...[
          SizedBox(height: tokens.space.lg),
          _DaySegments(board: board),
        ],
      ],
    );
  }
}

/// Area and project of the next block, in a soft pill on the dark card.
class _AreaChip extends StatelessWidget {
  const _AreaChip({required this.block});
  final BlockItem block;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final chrome = tokens.chrome;
    final label = [
      context.l10n.area(block.area),
      ?block.projectName,
    ].join(' · ');
    return _Pill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              // The dark palette reads on the dark card in both modes.
              color: AreaColors.dark.of(block.area),
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(dimension: tokens.areaDot),
          ),
          SizedBox(width: tokens.space.sm),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelMedium?.copyWith(
                color: chrome.onHero,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A soft pill on the dark card (area chip, relative time).
class _Pill extends StatelessWidget {
  const _Pill({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: tokens.chrome.heroChip,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space.md,
          vertical: tokens.space.xs + tokens.space.xs / 2,
        ),
        child: child,
      ),
    );
  }
}

/// Today's blocks as a row of segments: ok in white, something else done
/// in grey, the next one in its area colour, open or skipped faint; the ok
/// count at the end.
class _DaySegments extends StatelessWidget {
  const _DaySegments({required this.board, this.current});
  final TodayBoard board;
  final BlockItem? current;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final chrome = tokens.chrome;
    final radius = BorderRadius.circular(tokens.progressHeight);
    return Row(
      children: [
        Expanded(
          child: ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < board.blocks.length; i++) ...[
                  if (i > 0) SizedBox(width: tokens.space.xs),
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        color: switch (board.blocks[i]) {
                          final b when b.id == current?.id =>
                            AreaColors.dark.of(b.area),
                          BlockItem(status: BlockStatus.doneAsPlanned) =>
                            chrome.onHero,
                          BlockItem(status: BlockStatus.doneOther) =>
                            chrome.onHeroMuted,
                          _ => chrome.heroChip,
                        },
                      ),
                      child: SizedBox(height: tokens.progressHeight),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        SizedBox(width: tokens.space.md),
        Text(
          context.l10n.panelDayProgress(board.blocksDone, board.blocks.length),
          style: context.text.labelSmall?.copyWith(color: chrome.onHeroMuted),
        ),
      ],
    );
  }
}

class _OkButton extends StatelessWidget {
  const _OkButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final chrome = tokens.chrome;
    final ink = chrome.heroBottom;
    return Semantics(
      button: true,
      label: context.l10n.panelOkHint,
      excludeSemantics: true,
      child: Material(
        color: chrome.onHero,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: tokens.heroAction,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(LucideIcons500.check, size: tokens.iconGlyph, color: ink),
                SizedBox(width: tokens.space.sm),
                Text(
                  context.l10n.panelOk,
                  style: context.text.labelLarge?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
