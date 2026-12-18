// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/home_shell.dart';
import 'state/providers.dart';

class NorthernLiveApp extends ConsumerWidget {
  const NorthernLiveApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeControllerProvider);
    final onboarded = ref.watch(onboardingControllerProvider);

    return MaterialApp(
      title: 'NorthernLive',
      debugShowCheckedModeBanner: false,
      theme: NorthernTheme.light(),
      darkTheme: NorthernTheme.dark(),
      themeMode: themeMode,
      home: onboarded ? const HomeShell() : const OnboardingScreen(),
    );
  }
}
