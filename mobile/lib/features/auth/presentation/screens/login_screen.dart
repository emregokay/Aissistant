import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/l10n/l10n.dart';
import 'package:planlayici/core/theme/theme_context.dart';
import 'package:planlayici/core/widgets/widgets.dart';
import 'package:planlayici/features/auth/presentation/bloc/login_cubit.dart';
import 'package:planlayici/features/auth/presentation/bloc/login_state.dart';

/// Owner sign-in (username + password, no sign-up).
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppScaffold(
      body: SafeArea(
        child: BlocBuilder<LoginCubit, LoginState>(
          builder: (context, state) {
            final cubit = context.read<LoginCubit>();
            String? error(String field) =>
                state.fieldErrors[field] == null ? null : l10n.fieldRequired;
            final space = context.tokens.space;
            return AutofillGroup(
              child: CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: context.tokens.blockInsets,
                          child: Column(
                            children: [
                              AppLogo(
                                large: true,
                                semanticLabel: l10n.appTitle,
                              ),
                              SizedBox(height: space.xl),
                              Semantics(
                                header: true,
                                child: Text(
                                  l10n.loginTitle,
                                  style: context.text.headlineMedium,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              SizedBox(height: space.xs),
                              Text(
                                l10n.loginSubtitle,
                                textAlign: TextAlign.center,
                                style: context.text.bodyMedium?.copyWith(
                                  color: context.colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        AppSection(
                          children: [
                            AppTextField(
                              label: l10n.loginUsername,
                              autofillHints: const [AutofillHints.username],
                              textInputAction: TextInputAction.next,
                              errorText: error('username'),
                              onChanged: cubit.setUsername,
                            ),
                            AppTextField(
                              label: l10n.loginPassword,
                              obscureText: true,
                              autofillHints: const [AutofillHints.password],
                              textInputAction: TextInputAction.done,
                              errorText: error('password'),
                              onChanged: cubit.setPassword,
                              onSubmitted: (_) => cubit.submit(),
                            ),
                          ],
                        ),
                        if (state.failure != null)
                          Padding(
                            padding: context.tokens.blockInsets,
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                l10n.failure(state.failure!),
                                style: TextStyle(color: context.colors.error),
                              ),
                            ),
                          ),
                        Padding(
                          padding: context.tokens.blockInsets,
                          child: AppButton.primary(
                            label: l10n.loginSubmit,
                            loading: state.submitting,
                            onPressed: () {
                              TextInput.finishAutofillContext();
                              unawaited(cubit.submit());
                            },
                          ),
                        ),
                        SizedBox(height: space.xxl),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
