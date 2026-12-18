import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/auth/auth_state.dart';
import 'package:planlayici/core/errors/failure.dart';
import 'package:planlayici/features/auth/presentation/bloc/login_cubit.dart';
import 'package:planlayici/features/auth/presentation/screens/login_screen.dart';

import '../../../../fakes/fake_session_manager.dart';
import '../../../../helpers/a11y.dart';
import '../../../../helpers/pump_screen.dart';

void main() {
  late FakeSessionManager session;

  Future<void> pump(WidgetTester tester) => pumpScreen(
    tester,
    BlocProvider(
      create: (_) => LoginCubit(session),
      child: const LoginScreen(),
    ),
  );

  setUp(() => session = FakeSessionManager());

  group('LoginScreen', () {
    testWidgets('empty fields show required errors, nothing is sent', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Giriş yap'));
      await tester.pump();
      expect(find.text('Bu alan zorunlu.'), findsNWidgets(2));
      expect(session.attempts, isEmpty);
    });

    testWidgets('signs in with username and password', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField).at(0), ' owner ');
      await tester.enterText(find.byType(TextField).at(1), 'secret');
      await tester.tap(find.widgetWithText(FilledButton, 'Giriş yap'));
      await tester.pump();
      expect(session.attempts.single, ('owner', 'secret'));
      expect(session.state.value, isA<Authenticated>());
    });

    testWidgets('dev build: the button signs in with empty fields', (
      tester,
    ) async {
      session.devKey = true;
      await pump(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Giriş yap'));
      await tester.pump();
      expect(find.text('Bu alan zorunlu.'), findsNothing);
      expect(session.attempts, isEmpty);
      expect(session.devSignIns, 1);
      expect(session.state.value, isA<Authenticated>());
    });

    testWidgets('wrong credentials show the server message', (tester) async {
      session.answer = const UnauthorizedFailure(code: 'INVALID_CREDENTIALS');
      await pump(tester);
      await tester.enterText(find.byType(TextField).at(0), 'owner');
      await tester.enterText(find.byType(TextField).at(1), 'nope');
      await tester.tap(find.widgetWithText(FilledButton, 'Giriş yap'));
      await tester.pump();
      expect(find.text('Kullanıcı adı ya da şifre hatalı.'), findsOneWidget);
    });

    testWidgets('meets a11y guidelines in light and dark', (tester) async {
      await pump(tester);
      await expectMeetsA11y(tester);
      await pumpScreen(
        tester,
        BlocProvider(
          create: (_) => LoginCubit(session),
          child: const LoginScreen(),
        ),
        brightness: Brightness.dark,
      );
      await expectMeetsA11y(tester);
    });
  });
}
