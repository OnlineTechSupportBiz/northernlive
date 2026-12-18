// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Allows widget tests (and non-Android platforms) to skip the PlatformView.
final Provider<bool> previewEnabledProvider = Provider<bool>((ref) => true);

/// Hosts the native camera preview. Streaming itself runs in NativeEngine, so
/// this widget can be rebuilt or unmounted without interrupting a live stream.
class NativePreview extends ConsumerWidget {
  const NativePreview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(previewEnabledProvider);
    if (!enabled || kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const ColoredBox(color: Colors.black);
    }
    return AndroidView(
      viewType: 'northernlive/preview',
      layoutDirection: TextDirection.ltr,
      gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
    );
  }
}
