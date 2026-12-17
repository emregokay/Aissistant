import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/widgets/app_card.dart';

/// A titled glass card holding rows with hairline separators.
class AppSection extends StatelessWidget {
  const AppSection({required this.children, this.header, super.key});

  final String? header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: tokens.pageInsets.add(tokens.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null)
            Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.space.xs,
                0,
                tokens.space.xs,
                tokens.space.md,
              ),
              child: Semantics(
                header: true,
                child: Text(header!, style: context.text.titleMedium),
              ),
            ),
          AppCard(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.space.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0)
                      Divider(
                        indent: tokens.space.lg,
                        endIndent: tokens.space.lg,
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
