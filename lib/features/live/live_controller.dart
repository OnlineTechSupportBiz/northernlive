// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/native_stream_channel.dart';
import '../../core/permissions.dart';
import '../../domain/models.dart';
import '../../domain/validation.dart';
import '../../state/providers.dart';

class DestinationConnection {
  const DestinationConnection({
    required this.id,
    required this.name,
    required this.state,
    this.reason,
  });

  final String id;
  final String name;
  final String state;
  final String? reason;

  bool get isConnected => state == 'connected';
  bool get isBusy => state == 'connecting' || state == 'reconnecting';

  static DestinationConnection fromEvent(Map<dynamic, dynamic> map) => DestinationConnection(
        id: map['id'] as String? ?? '',
        name: map['name'] as String? ?? '',
        state: map['state'] as String? ?? 'idle',
        reason: map['reason'] as String?,
      );
}

class LiveState {
  const LiveState({
    this.prepared = false,
    this.preparing = false,
    this.live = false,
    this.muted = false,
    this.torch = false,
    this.frontCamera = false,
    this.recording = false,
    this.zoom = 1,
    this.zoomMin = 1,
    this.zoomMax = 1,
    this.durationMs = 0,
    this.bitrateKbps = 0,
    this.configuredVideoKbps = 0,
    this.configuredAudioKbps = 0,
    this.fps = 0,
    this.droppedFrames = 0,
    this.connections = const <DestinationConnection>[],
    this.errorMessage,
    this.errorOpensSettings = false,
    this.warning,
    this.notice,
    this.noticeId = 0,
  });

  final bool prepared;
  final bool preparing;
  final bool live;
  final bool muted;
  final bool torch;
  final bool frontCamera;
  final bool recording;
  final double zoom;
  final double zoomMin;
  final double zoomMax;
  final int durationMs;
  final int bitrateKbps;
  final int configuredVideoKbps;
  final int configuredAudioKbps;
  final int fps;
  final int droppedFrames;
  final List<DestinationConnection> connections;
  final String? errorMessage;
  final bool errorOpensSettings;
  final String? warning;
  final String? notice;
  final int noticeId;

  String get durationLabel {
    final totalSeconds = durationMs ~/ 1000;
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '${two(h)}:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  LiveState copyWith({
    bool? prepared,
    bool? preparing,
    bool? live,
    bool? muted,
    bool? torch,
    bool? frontCamera,
    bool? recording,
    double? zoom,
    double? zoomMin,
    double? zoomMax,
    int? durationMs,
    int? bitrateKbps,
    int? configuredVideoKbps,
    int? configuredAudioKbps,
    int? fps,
    int? droppedFrames,
    List<DestinationConnection>? connections,
    String? errorMessage,
    bool? errorOpensSettings,
    String? warning,
    String? notice,
    int? noticeId,
    bool clearError = false,
    bool clearWarning = false,
    bool clearNotice = false,
  }) {
    return LiveState(
      prepared: prepared ?? this.prepared,
      preparing: preparing ?? this.preparing,
      live: live ?? this.live,
      muted: muted ?? this.muted,
      torch: torch ?? this.torch,
      frontCamera: frontCamera ?? this.frontCamera,
      recording: recording ?? this.recording,
      zoom: zoom ?? this.zoom,
      zoomMin: zoomMin ?? this.zoomMin,
      zoomMax: zoomMax ?? this.zoomMax,
      durationMs: durationMs ?? this.durationMs,
      bitrateKbps: bitrateKbps ?? this.bitrateKbps,
      configuredVideoKbps: configuredVideoKbps ?? this.configuredVideoKbps,
      configuredAudioKbps: configuredAudioKbps ?? this.configuredAudioKbps,
      fps: fps ?? this.fps,
      droppedFrames: droppedFrames ?? this.droppedFrames,
      connections: connections ?? this.connections,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      errorOpensSettings: clearError
          ? false
          : (errorOpensSettings ?? this.errorOpensSettings),
      warning: clearWarning ? null : (warning ?? this.warning),
      notice: clearNotice ? null : (notice ?? this.notice),
      noticeId: noticeId ?? this.noticeId,
    );
  }
}

final NotifierProvider<LiveController, LiveState> liveControllerProvider =
    NotifierProvider<LiveController, LiveState>(LiveController.new);

class LiveController extends Notifier<LiveState> {
  StreamSubscription<Map<String, dynamic>>? _subscription;
  Timer? _prepareDebounce;
  bool _preparing = false;
  int _noticeCounter = 0;

  @override
  LiveState build() {
    _subscription = NativeStreamChannel.events.listen(_onEvent);
    ref.onDispose(() {
      _subscription?.cancel();
      _prepareDebounce?.cancel();
    });
    ref.listen<StreamSettings>(settingsControllerProvider, (_, _) => _schedulePrepare());
    ref.listen<AsyncValue<List<Destination>>>(destinationControllerProvider, (_, _) => _schedulePrepare());
    ref.listen<OverlayState>(overlayControllerProvider, (_, next) {
      _pushOverlays(next.active);
    });
    return const LiveState();
  }

  Future<void> initialize() async {
    if (state.live) return;
    await prepareIfPermissionsGranted();
  }

  Future<bool> _hasStreamingPermissions() async {
    final settings = ref.read(settingsControllerProvider);
    final needsCamera = !settings.isScreenSource;
    final needsMic = !(settings.audioSource == 'system' && settings.isScreenSource);
    if (needsCamera && !(await Permission.camera.isGranted)) return false;
    if (needsMic && !(await Permission.microphone.isGranted)) return false;
    return true;
  }

  Future<void> prepareIfPermissionsGranted() async {
    if (state.live || _preparing) return;
    if (!await _hasStreamingPermissions()) return;
    await prepare();
  }

  void _schedulePrepare() {
    if (state.live) return;
    _prepareDebounce?.cancel();
    _prepareDebounce = Timer(const Duration(milliseconds: 350), () {
      prepareIfPermissionsGranted();
    });
  }

  Future<void> prepare() async {
    if (state.live || _preparing) return;
    _preparing = true;
    state = state.copyWith(preparing: true, clearError: true);
    try {
      final settings = ref.read(settingsControllerProvider);
      if (settings.isScreenSource) {
        final hasConsent = await NativeStreamChannel.hasScreenCapture();
        if (!hasConsent) {
          final granted = await NativeStreamChannel.requestScreenCapture();
          if (!granted) {
            state = state.copyWith(
              preparing: false,
              prepared: false,
              errorMessage: 'Screen capture permission was not granted.',
            );
            return;
          }
        }
      }
      final destinations = ref.read(destinationControllerProvider).value ?? <Destination>[];
      final wasPrepared = state.prepared;
      await NativeStreamChannel.prepare(
        config: settings.toNativeConfig(muted: state.muted),
        destinations: destinations.map((d) => d.toNativeMap()).toList(),
      );
      var zoomMin = 1.0;
      var zoomMax = 1.0;
      if (!settings.isScreenSource && settings.videoSource != 'usb') {
        final range = await NativeStreamChannel.getZoomRange();
        zoomMin = range.min;
        zoomMax = range.max;
      }
      state = state.copyWith(
        preparing: false,
        prepared: true,
        zoomMin: zoomMin,
        zoomMax: zoomMax,
        zoom: zoomMax <= 1 ? 1 : zoomMin,
        configuredVideoKbps: settings.videoBitrate ~/ 1000,
        configuredAudioKbps: settings.audioBitrate ~/ 1000,
        connections: destinations
            .map((d) => DestinationConnection(id: d.id, name: d.name, state: 'idle'))
            .toList(),
        frontCamera: settings.videoSource == 'front',
      );
      _pushOverlays(ref.read(overlayControllerProvider).active);
      if (wasPrepared) {
        // Source/settings changed while previewing; nothing else to do.
      }
    } catch (error) {
      state = state.copyWith(
        preparing: false,
        prepared: false,
        errorMessage: _friendlyError(error),
      );
    } finally {
      _preparing = false;
    }
  }

  Future<void> goLive() async {
    if (state.live || _preparing) return;
    final settings = ref.read(settingsControllerProvider);
    final destinations = ref.read(destinationControllerProvider).value ?? <Destination>[];
    if (destinations.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Add a destination before going live.',
        clearError: false,
      );
      return;
    }
    for (final d in destinations) {
      final check = validateDestinationFields(
        name: d.name,
        serverUrl: d.serverUrl,
        streamKey: d.streamKey,
      );
      if (!check.isValid) {
        state = state.copyWith(errorMessage: '${d.name}: ${check.error}');
        return;
      }
    }
    final needsCamera = !settings.isScreenSource;
    final needsMic = !(settings.audioSource == 'system' && settings.isScreenSource);
    final missing = await ensureStreamingPermissions(
      needsCamera: needsCamera,
      needsMicrophone: needsMic,
    );
    if (missing != null) {
      state = state.copyWith(
        errorMessage: missing.message,
        errorOpensSettings: missing.openSettings,
      );
      return;
    }
    final preparedIds = state.connections.map((c) => c.id).toList();
    final wantedIds = destinations.map((d) => d.id).toList();
    if (!state.prepared || !listEquals(preparedIds, wantedIds)) {
      await prepare();
      if (!state.prepared) return;
    }
    state = state.copyWith(preparing: true, clearError: true, clearWarning: true);
    try {
      await NativeStreamChannel.startStream(
        destinations: destinations.map((d) => d.toNativeMap()).toList(),
        record: settings.recordWhileLive,
      );
      state = state.copyWith(
        preparing: false,
        live: true,
        recording: settings.recordWhileLive,
        connections: destinations
            .map((d) => DestinationConnection(id: d.id, name: d.name, state: 'connecting'))
            .toList(),
      );
    } catch (error) {
      state = state.copyWith(
        preparing: false,
        live: false,
        errorMessage: _friendlyError(error),
      );
    }
  }

  Future<void> stopLive() async {
    try {
      await NativeStreamChannel.stopStream();
    } catch (_) {
      // Engine may already be stopped.
    }
    state = state.copyWith(
      live: false,
      recording: false,
      durationMs: 0,
      bitrateKbps: 0,
      fps: 0,
      droppedFrames: 0,
      connections: state.connections
          .map((c) => DestinationConnection(id: c.id, name: c.name, state: 'idle'))
          .toList(),
    );
  }

  Future<void> toggleMute() async {
    final next = !state.muted;
    state = state.copyWith(muted: next);
    try {
      await NativeStreamChannel.setMuted(next);
    } catch (_) {}
  }

  Future<void> flipCamera() async {
    if (!state.prepared) return;
    try {
      await NativeStreamChannel.switchCamera();
    } catch (error) {
      state = state.copyWith(errorMessage: _friendlyError(error));
    }
  }

  Future<void> toggleTorch() async {
    if (!state.prepared) return;
    final next = !state.torch;
    try {
      await NativeStreamChannel.setTorch(next);
      state = state.copyWith(torch: next);
    } catch (_) {
      state = state.copyWith(errorMessage: 'Torch is not available on this camera.');
    }
  }

  Future<void> tapToFocus(double normX, double normY) async {
    if (!state.prepared) return;
    try {
      await NativeStreamChannel.tapToFocus(normX.clamp(0, 1), normY.clamp(0, 1));
    } catch (_) {}
  }

  Future<void> setZoom(double level) async {
    final clamped = level.clamp(state.zoomMin, state.zoomMax);
    state = state.copyWith(zoom: clamped);
    try {
      await NativeStreamChannel.setZoom(clamped);
    } catch (_) {}
  }

  Future<void> _pushOverlays(List<OverlayItem> items) async {
    if (!state.prepared && !state.live) return;
    try {
      await NativeStreamChannel.setOverlays(items.map((e) => e.toNativeMap()).toList());
    } catch (_) {}
  }

  Future<void> releaseEngine() async {
    if (state.live) return;
    try {
      await NativeStreamChannel.release();
    } catch (_) {}
    state = const LiveState();
  }

  void clearError() => state = state.copyWith(clearError: true);

  void clearNotice() => state = state.copyWith(clearNotice: true);

  void clearWarning() => state = state.copyWith(clearWarning: true);

  String _friendlyError(Object error) {
    final text = error.toString();
    if (text.contains('PlatformException')) {
      final match = RegExp(r'message: ([^,)]+)').firstMatch(text);
      return match?.group(1)?.trim() ?? 'The streaming engine reported an error.';
    }
    return text.replaceFirst('Exception: ', '');
  }

  void _onEvent(Map<String, dynamic> event) {
    final type = event['event'] as String?;
    switch (type) {
      case 'prepared':
        state = state.copyWith(prepared: true);
      case 'liveStarted':
        state = state.copyWith(live: true);
      case 'liveStopped':
        state = state.copyWith(live: false, recording: false);
      case 'connection':
        final raw = event['destination'];
        if (raw is Map) {
          _updateConnection(DestinationConnection.fromEvent(raw));
        }
      case 'stats':
        final list = _parseConnections(event['destinations']);
        state = state.copyWith(
          durationMs: (event['durationMs'] as num?)?.toInt() ?? state.durationMs,
          bitrateKbps: (event['bitrateKbps'] as num?)?.toInt() ?? 0,
          fps: (event['fps'] as num?)?.toInt() ?? 0,
          droppedFrames: (event['droppedFrames'] as num?)?.toInt() ?? 0,
          configuredVideoKbps:
              (event['videoBitrateKbps'] as num?)?.toInt() ?? state.configuredVideoKbps,
          configuredAudioKbps:
              (event['audioBitrateKbps'] as num?)?.toInt() ?? state.configuredAudioKbps,
          recording: event['recording'] as bool? ?? state.recording,
          connections: list.isEmpty ? state.connections : list,
        );
      case 'recording':
        state = state.copyWith(recording: event['active'] as bool? ?? false);
      case 'recordingSaved':
        _onRecordingSaved(event);
      case 'warning':
        state = state.copyWith(
          warning: event['message'] as String? ?? 'Stream health warning',
          clearNotice: false,
        );
      case 'error':
        state = state.copyWith(errorMessage: event['message'] as String? ?? 'Streaming error');
      case 'muted':
        state = state.copyWith(muted: event['muted'] as bool? ?? state.muted);
      case 'torch':
        state = state.copyWith(torch: event['enabled'] as bool? ?? state.torch);
      case 'cameraSwitched':
        state = state.copyWith(frontCamera: event['front'] as bool? ?? state.frontCamera);
      case 'bitrateAdjusted':
        state = state.copyWith(
          configuredVideoKbps:
              ((event['videoBitrate'] as num?)?.toInt() ?? state.configuredVideoKbps * 1000) ~/ 1000,
        );
    }
  }

  void _updateConnection(DestinationConnection incoming) {
    final updated = [...state.connections];
    final index = updated.indexWhere((c) => c.id == incoming.id);
    if (index >= 0) {
      updated[index] = incoming;
    } else {
      updated.add(incoming);
    }
    state = state.copyWith(connections: updated);
  }

  List<DestinationConnection> _parseConnections(Object? raw) {
    if (raw is! List) return const <DestinationConnection>[];
    return raw.whereType<Map>().map(DestinationConnection.fromEvent).toList();
  }

  void _onRecordingSaved(Map<String, dynamic> event) {
    final name = event['name'] as String? ?? 'Recording';
    final uri = event['uri'] as String?;
    final durationMs = (event['durationMs'] as num?)?.toInt() ?? 0;
    final sizeBytes = (event['sizeBytes'] as num?)?.toInt() ?? 0;
    final item = RecordingItem(
      id: 'rec_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      uri: uri,
      createdAtMillis: DateTime.now().millisecondsSinceEpoch,
      durationMs: durationMs,
      sizeBytes: sizeBytes,
    );
    ref.read(recordingControllerProvider.notifier).add(item);
    _noticeCounter += 1;
    final failed = event['error'] != null;
    state = state.copyWith(
      notice: failed ? 'Recording saved to app storage only' : 'Recording saved to Gallery',
      noticeId: _noticeCounter,
    );
  }
}
