// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories.dart';
import '../domain/models.dart';
import '../domain/validation.dart';

class AppRepositories {
  AppRepositories({
    required this.destinations,
    required this.settings,
    required this.overlays,
    required this.recordings,
  });

  final DestinationRepository destinations;
  final SettingsRepository settings;
  final OverlayRepository overlays;
  final RecordingRepository recordings;
}

final Provider<AppRepositories> repositoriesProvider =
    Provider<AppRepositories>((ref) => throw UnimplementedError('Override repositoriesProvider'));

// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------

final NotifierProvider<SettingsController, StreamSettings> settingsControllerProvider =
    NotifierProvider<SettingsController, StreamSettings>(SettingsController.new);

class SettingsController extends Notifier<StreamSettings> {
  @override
  StreamSettings build() => ref.read(repositoriesProvider).settings.loadSettings();

  Future<bool> update(StreamSettings next) async {
    final check = validateSettings(next);
    if (!check.isValid) return false;
    state = next;
    await ref.read(repositoriesProvider).settings.saveSettings(next);
    return true;
  }
}

// ---------------------------------------------------------------------------
// Theme
// ---------------------------------------------------------------------------

final NotifierProvider<ThemeController, ThemeMode> themeControllerProvider =
    NotifierProvider<ThemeController, ThemeMode>(ThemeController.new);

class ThemeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final mode = ref.read(repositoriesProvider).settings.loadThemeMode();
    return switch (mode) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    final label = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await ref.read(repositoriesProvider).settings.saveThemeMode(label);
  }
}

// ---------------------------------------------------------------------------
// Onboarding
// ---------------------------------------------------------------------------

final NotifierProvider<OnboardingController, bool> onboardingControllerProvider =
    NotifierProvider<OnboardingController, bool>(OnboardingController.new);

class OnboardingController extends Notifier<bool> {
  @override
  bool build() => ref.read(repositoriesProvider).settings.hasOnboarded;

  Future<void> complete() async {
    state = true;
    await ref.read(repositoriesProvider).settings.setOnboarded(true);
  }

  Future<void> reset() async {
    state = false;
    await ref.read(repositoriesProvider).settings.setOnboarded(false);
  }
}

// ---------------------------------------------------------------------------
// Destinations
// ---------------------------------------------------------------------------

final AsyncNotifierProvider<DestinationController, List<Destination>> destinationControllerProvider =
    AsyncNotifierProvider<DestinationController, List<Destination>>(DestinationController.new);

class DestinationController extends AsyncNotifier<List<Destination>> {
  DestinationRepository get _repo => ref.read(repositoriesProvider).destinations;

  @override
  Future<List<Destination>> build() => _repo.load();

  Future<void> _persist(List<Destination> next) async {
    final normalized = <Destination>[];
    for (var i = 0; i < next.length; i++) {
      normalized.add(next[i].copyWith(position: i));
    }
    await _repo.save(normalized);
    state = AsyncData(normalized);
  }

  Future<void> add(Destination destination) async {
    final current = state.value ?? await future;
    await _persist([...current, destination]);
  }

  Future<void> updateDestination(Destination destination) async {
    final current = state.value ?? await future;
    final next = current
        .map((d) => d.id == destination.id ? destination : d)
        .toList();
    await _persist(next);
  }

  Future<void> delete(String id) async {
    final current = state.value ?? await future;
    final next = current.where((d) => d.id != id).toList();
    await _repo.deleteKey(id);
    await _persist(next);
  }

  Future<void> reorder(int oldIndex, int newIndex) async {
    final current = [...(state.value ?? await future)];
    final moved = current.removeAt(oldIndex);
    current.insert(newIndex, moved);
    await _persist(current);
  }
}

// ---------------------------------------------------------------------------
// Overlays
// ---------------------------------------------------------------------------

class OverlayState {
  const OverlayState({required this.active, required this.presets});
  final List<OverlayItem> active;
  final List<OverlayPreset> presets;

  OverlayState copyWith({List<OverlayItem>? active, List<OverlayPreset>? presets}) =>
      OverlayState(active: active ?? this.active, presets: presets ?? this.presets);
}

final NotifierProvider<OverlayController, OverlayState> overlayControllerProvider =
    NotifierProvider<OverlayController, OverlayState>(OverlayController.new);

class OverlayController extends Notifier<OverlayState> {
  OverlayRepository get _repo => ref.read(repositoriesProvider).overlays;

  @override
  OverlayState build() =>
      OverlayState(active: _repo.loadActiveOverlays(), presets: _repo.loadPresets());

  Future<void> setActive(List<OverlayItem> items) async {
    state = state.copyWith(active: items);
    await _repo.saveActiveOverlays(items);
  }

  Future<void> addItem(OverlayItem item) => setActive([...state.active, item]);

  Future<void> updateItem(OverlayItem item) => setActive(
        state.active.map((e) => e.id == item.id ? item : e).toList(),
      );

  Future<void> removeItem(String id) =>
      setActive(state.active.where((e) => e.id != id).toList());

  Future<void> savePreset(String name) async {
    final preset = OverlayPreset(
      id: 'preset_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      items: List<OverlayItem>.from(state.active),
    );
    final presets = [...state.presets, preset];
    state = state.copyWith(presets: presets);
    await _repo.savePresets(presets);
  }

  Future<void> applyPreset(String presetId) async {
    final match = state.presets.where((p) => p.id == presetId);
    if (match.isEmpty) return;
    await setActive(List<OverlayItem>.from(match.first.items));
  }

  Future<void> deletePreset(String presetId) async {
    final presets = state.presets.where((p) => p.id != presetId).toList();
    state = state.copyWith(presets: presets);
    await _repo.savePresets(presets);
  }
}

// ---------------------------------------------------------------------------
// Recordings library
// ---------------------------------------------------------------------------

final NotifierProvider<RecordingController, List<RecordingItem>> recordingControllerProvider =
    NotifierProvider<RecordingController, List<RecordingItem>>(RecordingController.new);

class RecordingController extends Notifier<List<RecordingItem>> {
  RecordingRepository get _repo => ref.read(repositoriesProvider).recordings;

  @override
  List<RecordingItem> build() => _repo.load();

  Future<void> add(RecordingItem item) async {
    final next = [item, ...state.where((e) => e.id != item.id)];
    state = next;
    await _repo.save(next);
  }

  Future<void> remove(String id) async {
    final next = state.where((e) => e.id != id).toList();
    state = next;
    await _repo.save(next);
  }
}
