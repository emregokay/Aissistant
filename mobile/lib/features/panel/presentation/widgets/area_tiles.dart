import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/app_motion.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/utils/formatters.dart';
import 'package:planlayici/core/utils/life_area.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/panel/domain/entities/today_board.dart';
import 'package:planlayici/features/panel/presentation/bloc/panel_cubit.dart';
import 'package:planlayici/features/panel/presentation/bloc/panel_state.dart';
import 'package:planlayici/features/panel/presentation/models/today_labels.dart';
import 'package:planlayici/features/panel/presentation/widgets/today_item_row.dart';

/// Alanlar: a glass tile per life area, two up (an odd last tile and large
/// text go full width): the area's badge and progress ring, its name over a
/// bold value, and one line on what is overdue or next. Tapping a tile opens
/// that area's items, one under another, in a sheet.
class AreaTiles extends StatelessWidget {
  const AreaTiles({required this.stacks, required this.actionsFor, super.key});

  final List<AreaStack> stacks;

  /// The quick actions, bound to the context they run in (the sheet's, so
  /// their snack bars show above it).
  final TodayActions Function(BuildContext context) actionsFor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final gap = tokens.space.md;
    final single =
        MediaQuery.textScalerOf(context).scale(1) >= tokens.stackTextScale;
    final rows = <Widget>[];
    for (var i = 0; i < stacks.length; i += single ? 1 : 2) {
      final last = single || i + 1 == stacks.length;
      rows.add(
        last
            ? _tile(context, stacks[i], wide: true)
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _tile(context, stacks[i])),
                    SizedBox(width: gap),
                    Expanded(child: _tile(context, stacks[i + 1])),
                  ],
                ),
              ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          rows[i],
        ],
      ],
    );
  }

  Widget _tile(BuildContext context, AreaStack s, {bool wide = false}) =>
      _AreaTile(
        key: ValueKey(s.area),
        stack: s,
        wide: wide,
        onOpen: s.items.isEmpty ? null : () => _open(context, s.area),
      );

  Future<void> _open(BuildContext context, LifeArea area) {
    unawaited(HapticFeedback.selectionClick());
    final cubit = context.read<PanelCubit>();
    final count = stacks.firstWhere((s) => s.area == area).items.length;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final screen = MediaQuery.sizeOf(context).height;
    final tokens = context.tokens;
    // Header, bar, rows and the bottom inset (the drag handle sits above),
    // so a short area opens short; the sheet scrolls when this falls short.
    final estimate =
        tokens.areaBadgeLarge +
        tokens.space.lg * 3 +
        tokens.progressHeight +
        count * tokens.minTapTarget * 1.25 * scale +
        MediaQuery.paddingOf(context).bottom;
    return showAppSheet(
      context,
      fraction: estimate / screen,
      builder: (context, controller) => BlocProvider.value(
        value: cubit,
        child: _AreaSheet(
          area: area,
          controller: controller,
          actionsFor: actionsFor,
        ),
      ),
    );
  }
}

class _AreaTile extends StatefulWidget {
  const _AreaTile({
    required this.stack,
    required this.wide,
    required this.onOpen,
    super.key,
  });

  final AreaStack stack;
  final bool wide;
  final VoidCallback? onOpen;

  @override
  State<_AreaTile> createState() => _AreaTileState();
}

class _AreaTileState extends State<_AreaTile> {
  bool _down = false;

  void _press(bool down) {
    if (widget.onOpen != null && _down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final text = context.text;
    final muted = context.colors.onSurfaceVariant;
    final stack = widget.stack;
    final name = l10n.area(stack.area);
    final s = _AreaSummary.from(context, stack);
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.2;

    final label = Text(name, style: text.bodyMedium?.copyWith(color: muted));
    final value = Text.rich(
      s.value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: text.headlineSmall?.merge(AppTypography.tabular),
    );
    final footer = Text.rich(
      s.line,
      maxLines: large ? 3 : (widget.wide ? 1 : 2),
      overflow: TextOverflow.ellipsis,
      style: text.bodySmall?.copyWith(color: muted),
    );
    final ring = s.progress == null
        ? null
        : AppProgressRing(value: s.progress!, area: stack.area);

    final body = widget.wide
        ? Row(
            children: [
              AppAreaIcon(area: stack.area),
              SizedBox(width: tokens.space.md + tokens.space.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    label,
                    value,
                    SizedBox(height: tokens.space.xs / 2),
                    footer,
                  ],
                ),
              ),
              if (ring != null) ...[SizedBox(width: tokens.space.md), ring],
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppAreaIcon(area: stack.area),
                  const Spacer(),
                  ?ring,
                ],
              ),
              SizedBox(height: tokens.space.lg),
              label,
              value,
              SizedBox(height: tokens.space.xs / 2),
              footer,
            ],
          );

    final reduce = MediaQuery.disableAnimationsOf(context);
    return MergeSemantics(
      child: Semantics(
        button: widget.onOpen != null,
        hint: widget.onOpen == null ? null : l10n.panelOpenStack(name),
        // A tap's own down/cancel, so a scroll that starts on a tile
        // never sinks it.
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          child: AnimatedScale(
            scale: _down && !reduce ? 0.97 : 1,
            duration: AppMotion.of(context, AppMotion.press),
            curve: AppMotion.easeOut,
            child: AppCard(
              onTap: widget.onOpen,
              child: Padding(
                padding: EdgeInsets.all(tokens.space.lg),
                child: body,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An area's sheet: its badge, name and summary over its items, one under
/// another, live from the board (a finished task leaves the list).
class _AreaSheet extends StatelessWidget {
  const _AreaSheet({
    required this.area,
    required this.controller,
    required this.actionsFor,
  });

  final LifeArea area;
  final ScrollController controller;
  final TodayActions Function(BuildContext context) actionsFor;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final text = context.text;
    final muted = context.colors.onSurfaceVariant;
    final actions = actionsFor(context);
    return BlocSelector<PanelCubit, PanelState, AreaStack?>(
      selector: (s) {
        for (final st in s.board?.stacks ?? const <AreaStack>[]) {
          if (st.area == area) return st;
        }
        return null;
      },
      builder: (context, stack) {
        final items = stack?.items ?? const <TodayItem>[];
        final s = stack == null ? null : _AreaSummary.from(context, stack);
        return CustomScrollView(
          controller: controller,
          slivers: [
            SliverPadding(
              padding: tokens.pageInsets,
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    AppAreaIcon(area: area, large: true),
                    SizedBox(width: tokens.space.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.area(area),
                              style: text.headlineSmall,
                            ),
                          ),
                          if (s != null)
                            Text.rich(
                              s.value,
                              style: text.bodyMedium
                                  ?.copyWith(color: muted)
                                  .merge(AppTypography.tabular),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (s?.progress != null)
              SliverPadding(
                padding: tokens.pageInsets.add(
                  EdgeInsets.only(top: tokens.space.lg),
                ),
                sliver: SliverToBoxAdapter(
                  child: AppProgressBar(value: s!.progress!, area: area),
                ),
              ),
            SliverPadding(
              padding: tokens.pageInsets.add(
                EdgeInsets.only(
                  top: tokens.space.lg,
                  bottom:
                      MediaQuery.paddingOf(context).bottom + tokens.space.lg,
                ),
              ),
              sliver: items.isEmpty
                  ? SliverToBoxAdapter(
                      child: Text(
                        l10n.panelAreaEmpty,
                        style: text.bodyMedium?.copyWith(color: muted),
                      ),
                    )
                  : SliverList.list(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          _Rise(
                            index: i,
                            child: TodayItemRow(
                              item: items[i],
                              actions: actions,
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// An area's bold value (unit muted), its one line (overdue in red, else
/// the most actionable item) and its progress (null = none).
final class _AreaSummary {
  const _AreaSummary(this.value, this.line, this.progress);

  factory _AreaSummary.from(BuildContext context, AreaStack stack) {
    final l10n = context.l10n;
    final unit = context.text.labelLarge?.copyWith(
      color: context.colors.onSurfaceVariant,
      fontWeight: FontWeight.w500,
    );
    TextSpan measure(String n, String rest) => TextSpan(
      children: [
        TextSpan(text: n),
        TextSpan(text: rest, style: unit),
      ],
    );
    if (stack.items.isEmpty) {
      return _AreaSummary(
        measure('0', ' ${l10n.panelOpen}'),
        TextSpan(text: l10n.panelAreaEmpty),
        null,
      );
    }
    switch (stack.area) {
      case LifeArea.gym:
        final w = stack.items.whereType<WorkoutItem>().first;
        final day = w.day.toUpperCase();
        return _AreaSummary(
          measure('${w.weekDays}', ' / ${w.weekTarget} ${l10n.panelDayUnit}'),
          TextSpan(
            text: w.doneToday
                ? l10n.panelWorkoutDone(day)
                : l10n.panelWorkoutNext(day),
          ),
          w.weekTarget == 0 ? null : w.weekDays / w.weekTarget,
        );
      case LifeArea.nutrition:
        final n = stack.items.whereType<NutritionItem>().first;
        return _AreaSummary(
          measure(
            AppFormat.number(n.proteinG),
            ' / ${l10n.panelGrams(AppFormat.number(n.proteinTarget))}',
          ),
          TextSpan(
            text:
                '${l10n.panelProteinLabel} · '
                '${l10n.panelKcal(AppFormat.number(n.kcal))} · '
                '${l10n.panelMeals(n.meals)}',
          ),
          n.proteinTarget == 0 ? null : n.proteinG / n.proteinTarget,
        );
      case LifeArea.work || LifeArea.course || LifeArea.personal:
        final blocks = stack.items.whereType<BlockItem>().toList();
        final done = blocks.where((b) => !b.isOpen).length;
        // Today's share of the area that is behind you: finished blocks
        // against finished + still open (blocks, tasks, deadlines).
        final total = done + stack.open;
        final overdue = stack.overdue;
        final error = context.colors.error;
        return _AreaSummary(
          measure('${stack.open}', ' ${l10n.panelOpen}'),
          overdue > 0
              ? TextSpan(
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(
                          end: context.tokens.space.xs,
                        ),
                        child: Icon(
                          LucideIcons500.circleAlert,
                          size: context.tokens.iconSm - 2,
                          color: error,
                        ),
                      ),
                    ),
                    TextSpan(
                      text: l10n.panelOverdueCount(overdue),
                      style: TextStyle(
                        color: error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(text: ' · ${_top(context, stack, blocks, done)}'),
                  ],
                )
              : TextSpan(text: _top(context, stack, blocks, done)),
          total == 0 ? null : done / total,
        );
    }
  }

  final InlineSpan value;
  final InlineSpan line;
  final double? progress;

  /// The most actionable item in a few words.
  static String _top(
    BuildContext context,
    AreaStack stack,
    List<BlockItem> blocks,
    int done,
  ) {
    final l10n = context.l10n;
    for (final i in stack.items) {
      switch (i) {
        case BlockItem(:final isOpen, :final start, :final title) when isOpen:
          return '$start · $title';
        case TaskItem(:final title):
          return title;
        case DeadlineItem(:final title, :final daysLeft):
          final left = daysLeft == 0
              ? l10n.panelToday
              : l10n.panelDaysLeft(daysLeft);
          return '$title · $left';
        default:
      }
    }
    return l10n.panelDayProgress(done, blocks.length);
  }
}

/// An item rising into place as its sheet opens, later the deeper it sits.
class _Rise extends StatelessWidget {
  const _Rise({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final lift = context.tokens.space.md;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.of(
        context,
        AppMotion.expand + AppMotion.stagger * index,
      ),
      curve: AppMotion.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * lift),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
