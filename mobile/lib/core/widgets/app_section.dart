import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';

/// Inset-grouped section: header + cell block with hairline separators.
class AppSection extends StatelessWidget {
  const AppSection({required this.children, this.header, super.key});

  final String? header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final style = context.style;
    return Padding(
      padding: tokens.pageInsets.add(tokens.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null)
            Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.space.lg,
                0,
                tokens.space.lg,
                tokens.space.sm,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  header!.toUpperCase(),
                  style: context.text.labelLarge?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ClipRRect(
            borderRadius: style.cardRadius,
            child: Material(
              color: style.surface2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0)
                      Divider(
                        indent: tokens.space.lg,
                        height: style.borderWidth,
                      ),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
