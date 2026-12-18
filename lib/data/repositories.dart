// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive/hive.dart';

import '../../domain/models.dart';
import '../../domain/validation.dart';

/// Keys are stored in the Android keystore-backed secure storage, never in Hive.
class SecureKeyStore {
  SecureKeyStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _key(String destinationId) => 'northernlive.streamKey.$destinationId';

  Future<String> read(String destinationId) async {
    try {
      return await _storage.read(key: _key(destinationId)) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> write(String destinationId, String value) async {
    await _storage.write(key: _key(destinationId), value: value);
  }

  Future<void> delete(String destinationId) async {
    try {
      await _storage.delete(key: _key(destinationId));
    } catch (_) {
      // Nothing to delete.
    }
  }
}

class DestinationRepository {
  DestinationRepository(this._box, this._keys);

  static const String boxName = 'destinations';
  static const String _itemsKey = 'items';

  final Box<dynamic> _box;
  final SecureKeyStore _keys;

  Future<List<Destination>> load() async {
    final raw = (_box.get(_itemsKey) as List<dynamic>? ?? <dynamic>[]);
    final result = <Destination>[];
    for (final entry in raw) {
      final map = Map<dynamic, dynamic>.from(entry as Map);
      final id = map['id'] as String;
      final key = await _keys.read(id);
      result.add(Destination.fromMetaMap(map, key));
    }
    result.sort((a, b) => a.position.compareTo(b.position));
    return result;
  }

  Future<void> save(List<Destination> destinations) async {
    for (final d in destinations) {
      await _keys.write(d.id, d.streamKey);
    }
    final encoded = <Map<String, dynamic>>[];
    for (var i = 0; i < destinations.length; i++) {
      encoded.add(destinations[i].copyWith(position: i).toMetaMap());
    }
    await _box.put(_itemsKey, encoded);
  }

  Future<void> deleteKey(String id) => _keys.delete(id);
}

class SettingsRepository {
  SettingsRepository(this._box);

  static const String boxName = 'settings';
  static const String _streamKey = 'stream';
  static const String _themeKey = 'themeMode';
  static const String _onboardedKey = 'onboarded';

  final Box<dynamic> _box;

  StreamSettings loadSettings() {
    final raw = _box.get(_streamKey);
    if (raw is Map) {
      return StreamSettings.fromMap(raw);
    }
    return const StreamSettings();
  }

  Future<void> saveSettings(StreamSettings settings) =>
      _box.put(_streamKey, settings.toMap());

  /// system | dark | light
  String loadThemeMode() => _box.get(_themeKey) as String? ?? 'dark';

  Future<void> saveThemeMode(String mode) => _box.put(_themeKey, mode);

  bool get hasOnboarded => _box.get(_onboardedKey) as bool? ?? false;

  Future<void> setOnboarded(bool value) => _box.put(_onboardedKey, value);
}

class OverlayRepository {
  OverlayRepository(this._box);

  static const String boxName = 'overlays';
  static const String _presetsKey = 'presets';
  static const String _historyKey = 'history';

  final Box<dynamic> _box;

  List<OverlayPreset> loadPresets() {
    final raw = _box.get(_presetsKey) as List<dynamic>? ?? <dynamic>[];
    return raw
        .map((e) => OverlayPreset.fromMap(Map<dynamic, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> savePresets(List<OverlayPreset> presets) =>
      _box.put(_presetsKey, presets.map((e) => e.toMap()).toList());

  List<OverlayItem> loadActiveOverlays() {
    final raw = _box.get(_historyKey) as List<dynamic>? ?? <dynamic>[];
    return raw
        .map((e) => OverlayItem.fromMap(Map<dynamic, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> saveActiveOverlays(List<OverlayItem> items) =>
      _box.put(_historyKey, items.map((e) => e.toMap()).toList());
}

class RecordingRepository {
  RecordingRepository(this._box);

  static const String boxName = 'recordings';
  static const String _itemsKey = 'items';

  final Box<dynamic> _box;

  List<RecordingItem> load() {
    final raw = _box.get(_itemsKey) as List<dynamic>? ?? <dynamic>[];
    return raw
        .map((e) => RecordingItem.fromMap(Map<dynamic, dynamic>.from(e as Map)))
        .toList()
      ..sort((a, b) => b.createdAtMillis.compareTo(a.createdAtMillis));
  }

  Future<void> save(List<RecordingItem> items) =>
      _box.put(_itemsKey, items.map((e) => e.toMap()).toList());
}

/// Decodes an image picked from the gallery for an image overlay.
String encodeImageBytes(List<int> bytes) => base64Encode(bytes);
