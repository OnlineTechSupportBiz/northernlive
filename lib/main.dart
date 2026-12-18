// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app.dart';
import 'data/repositories.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();

  final destinationBox = await Hive.openBox<dynamic>(DestinationRepository.boxName);
  final settingsBox = await Hive.openBox<dynamic>(SettingsRepository.boxName);
  final overlayBox = await Hive.openBox<dynamic>(OverlayRepository.boxName);
  final recordingBox = await Hive.openBox<dynamic>(RecordingRepository.boxName);

  final repositories = AppRepositories(
    destinations: DestinationRepository(destinationBox, SecureKeyStore()),
    settings: SettingsRepository(settingsBox),
    overlays: OverlayRepository(overlayBox),
    recordings: RecordingRepository(recordingBox),
  );

  runApp(
    ProviderScope(
      overrides: [repositoriesProvider.overrideWithValue(repositories)],
      child: const NorthernLiveApp(),
    ),
  );
}
