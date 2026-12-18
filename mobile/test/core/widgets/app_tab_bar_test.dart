import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_motion.dart';
import 'package:planlayici/core/widgets/app_glyph.dart';
import 'package:planlayici/core/widgets/app_tab_bar.dart';

import '../../helpers/pump_screen.dart';

const _tabs = [
  AppTab(glyph: AppGlyph.week, label: 'Hafta'),
  AppTab(glyph: AppGlyph.today, label: 'Bugün'),
];

Future<void> _pumpBar(WidgetTester tester) async {
  var selected = 0;
  await pumpScreen(
    tester,
    Scaffold(
      body: StatefulBuilder(
        builder: (context, setState) => Align(
          alignment: Alignment.bottomCenter,
          child: AppTabBar(
            tabs: _tabs,
            selected: selected,
            onSelect: (i) => setState(() => selected = i),
          ),
        ),
      ),
    ),
  );
}

/// The wiggle's rotation of the tab labelled [label], in turns.
double _turns(WidgetTester tester, String label) => tester
    .widget<RotationTransition>(
      find.descendant(
        of: find.bySemanticsLabel(label),
        matching: find.byType(RotationTransition),
      ),
    )
    .turns
    .value;

void main() {
  testWidgets('a newly selected tab wiggles, then comes to rest', (
    tester,
  ) async {
    await _pumpBar(tester);
    expect(_turns(tester, 'Bugün'), 0);

    await tester.tap(find.bySemanticsLabel('Bugün'));
    await tester.pump();
    await tester.pump(AppMotion.shake ~/ 10);
    expect(_turns(tester, 'Bugün'), isNot(0));
    expect(_turns(tester, 'Hafta'), 0);

    await tester.pumpAndSettle();
    expect(_turns(tester, 'Bugün'), 0);
  });

  testWidgets('reduced motion: no wiggle', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _pumpBar(tester);

    await tester.tap(find.bySemanticsLabel('Bugün'));
    await tester.pump();
    await tester.pump(AppMotion.shake ~/ 10);
    expect(_turns(tester, 'Bugün'), 0);
  });
}
