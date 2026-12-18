// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/services.dart';

/// Dart side of the native streaming channel (see NativeController.kt for API docs).
class NativeStreamChannel {
  NativeStreamChannel._();

  static const MethodChannel _method =
      MethodChannel('biz.onlinetechsupport.northernlive/stream');
  static const EventChannel _events =
      EventChannel('biz.onlinetechsupport.northernlive/events');

  static Stream<Map<String, dynamic>>? _eventStream;

  static Stream<Map<String, dynamic>> get events {
    _eventStream ??= _events.receiveBroadcastStream().map((event) {
      return Map<String, dynamic>.from(event as Map);
    }).asBroadcastStream();
    return _eventStream!;
  }

  static Future<bool> requestScreenCapture() async {
    final result = await _method.invokeMethod<bool>('requestScreenCapture');
    return result ?? false;
  }

  static Future<bool> hasScreenCapture() async {
    final result = await _method.invokeMethod<bool>('hasScreenCapture');
    return result ?? false;
  }

  static Future<void> prepare({
    required Map<String, dynamic> config,
    required List<Map<String, dynamic>> destinations,
  }) async {
    await _method.invokeMethod<void>('prepare', <String, dynamic>{
      'config': config,
      'destinations': destinations,
    });
  }

  static Future<void> startStream({
    required List<Map<String, dynamic>> destinations,
    required bool record,
  }) async {
    await _method.invokeMethod<void>('startStream', <String, dynamic>{
      'destinations': destinations,
      'record': record,
    });
  }

  static Future<void> stopStream() => _method.invokeMethod<void>('stopStream');

  static Future<void> release() => _method.invokeMethod<void>('release');

  static Future<void> switchCamera() => _method.invokeMethod<void>('switchCamera');

  static Future<void> setTorch(bool enabled) =>
      _method.invokeMethod<void>('setTorch', <String, dynamic>{'enabled': enabled});

  static Future<void> setMuted(bool muted) =>
      _method.invokeMethod<void>('setMuted', <String, dynamic>{'muted': muted});

  static Future<({double min, double max})> getZoomRange() async {
    final result = await _method.invokeMethod<Map>('getZoomRange');
    if (result == null) return (min: 1.0, max: 1.0);
    return (
      min: (result['min'] as num?)?.toDouble() ?? 1.0,
      max: (result['max'] as num?)?.toDouble() ?? 1.0,
    );
  }

  static Future<void> setZoom(double level) =>
      _method.invokeMethod<void>('setZoom', <String, dynamic>{'level': level});

  static Future<void> tapToFocus(double x, double y) =>
      _method.invokeMethod<void>('tapToFocus', <String, dynamic>{'x': x, 'y': y});

  static Future<void> setOverlays(List<Map<String, dynamic>> overlays) =>
      _method.invokeMethod<void>('setOverlays', <String, dynamic>{'overlays': overlays});
}
