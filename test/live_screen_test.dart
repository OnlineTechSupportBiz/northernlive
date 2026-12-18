// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:northernlive/core/theme.dart';
import 'package:northernlive/data/repositories.dart';
import 'package:northernlive/features/live/live_controller.dart';
import 'package:northernlive/features/live/live_screen.dart';
import 'package:northernlive/features/live/widgets/native_preview.dart';
import 'package:northernlive/state/providers.dart';

class _FakeLiveController extends LiveController {
  _FakeLiveController(this.fixture);
  final LiveState fixture;
  int goLiveCalls = 0;

  @override
  LiveState build() => fixture;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> goLive() async {
    goLiveCalls += 1;
  }

  @override
  Future<void> stopLive() async {}
}

void main() {
  late Directory tempDir;
  late AppRepositories repositories;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('northernlive_test');
    Hive.init(tempDir.path);
    repositories = AppRepositories(
      destinations: DestinationRepository(
        await Hive.openBox<dynamic>('destinations'),
        SecureKeyStore(),
      ),
      settings: SettingsRepository(await Hive.openBox<dynamic>('settings')),
      overlays: OverlayRepository(await Hive.openBox<dynamic>('overlays')),
      recordings: RecordingRepository(await Hive.openBox<dynamic>('recordings')),
    );
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  Future<_FakeLiveController> pumpLive(WidgetTester tester, LiveState fixture) async {
    final controller = _FakeLiveController(fixture);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoriesProvider.overrideWithValue(repositories),
          previewEnabledProvider.overrideWithValue(false),
          liveControllerProvider.overrideWith(() => controller),
        ],
        child: MaterialApp(
          theme: NorthernTheme.dark(),
          home: const LiveScreen(),
        ),
      ),
    );
    await tester.pump();
    return controller;
  }

  testWidgets('live screen shows ready controls and starts a broadcast', (tester) async {
    final controller = await pumpLive(
      tester,
      const LiveState(
        prepared: true,
        connections: [
          DestinationConnection(id: 'd1', name: 'YouTube Main', state: 'idle'),
        ],
      ),
    );

    expect(find.text('Go Live'), findsOneWidget);
    expect(find.text('READY'), findsOneWidget);
    expect(find.text('YouTube Main'), findsOneWidget);
    expect(find.text('Duration'), findsOneWidget);
    expect(find.text('Bitrate'), findsOneWidget);
    expect(find.text('FPS'), findsOneWidget);
    expect(find.text('Dropped'), findsOneWidget);
    expect(find.byTooltip('Mute microphone'), findsOneWidget);
    expect(find.byTooltip('Flip camera'), findsOneWidget);
    expect(find.byTooltip('Overlays'), findsOneWidget);

    await tester.tap(find.byKey(const Key('go-live-button')));
    await tester.pump();
    expect(controller.goLiveCalls, 1);
  });

  testWidgets('live screen shows live stats, warning banner and stop button', (tester) async {
    final controller = await pumpLive(
      tester,
      const LiveState(
        prepared: true,
        live: true,
        recording: true,
        durationMs: 42000,
        bitrateKbps: 2500,
        fps: 30,
        droppedFrames: 2,
        warning: 'Battery is at 12%. Streaming may stop soon.',
        connections: [
          DestinationConnection(id: 'd1', name: 'Twitch', state: 'connected'),
          DestinationConnection(id: 'd2', name: 'YouTube', state: 'reconnecting', reason: 'timeout'),
        ],
      ),
    );

    expect(find.text('Stop Broadcast'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('00:42'), findsNWidgets(2));
    expect(find.text('2.5 Mbps'), findsOneWidget);
    expect(find.text('Battery is at 12%. Streaming may stop soon.'), findsOneWidget);
    expect(find.text('Reconnecting'), findsOneWidget);
    expect(find.text('REC'), findsOneWidget);

    await tester.tap(find.byKey(const Key('go-live-button')));
    await tester.pump();
    expect(controller.goLiveCalls, 0);
  });
}
