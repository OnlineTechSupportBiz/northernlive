// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'dart:convert';
import 'dart:typed_data';

enum DestinationPreset { custom, youtube, facebook, twitch }

class Destination {
  const Destination({
    required this.id,
    required this.name,
    required this.serverUrl,
    required this.streamKey,
    required this.preset,
    required this.position,
  });

  final String id;
  final String name;
  final String serverUrl;
  final String streamKey;
  final DestinationPreset preset;
  final int position;

  /// Full RTMP/RTMPS endpoint built from server URL + stream key.
  String get endpoint => buildEndpoint(serverUrl, streamKey);

  Destination copyWith({
    String? id,
    String? name,
    String? serverUrl,
    String? streamKey,
    DestinationPreset? preset,
    int? position,
  }) {
    return Destination(
      id: id ?? this.id,
      name: name ?? this.name,
      serverUrl: serverUrl ?? this.serverUrl,
      streamKey: streamKey ?? this.streamKey,
      preset: preset ?? this.preset,
      position: position ?? this.position,
    );
  }

  Map<String, dynamic> toMetaMap() => <String, dynamic>{
        'id': id,
        'name': name,
        'serverUrl': serverUrl,
        'preset': preset.name,
        'position': position,
      };

  Map<String, dynamic> toNativeMap() => <String, dynamic>{
        'id': id,
        'name': name,
        'endpoint': endpoint,
      };

  static Destination fromMetaMap(Map<dynamic, dynamic> map, String streamKey) {
    return Destination(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      serverUrl: map['serverUrl'] as String? ?? '',
      streamKey: streamKey,
      preset: DestinationPreset.values.firstWhere(
        (p) => p.name == (map['preset'] as String? ?? 'custom'),
        orElse: () => DestinationPreset.custom,
      ),
      position: (map['position'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Joins a server URL and stream key without doubling slashes.
String buildEndpoint(String serverUrl, String streamKey) {
  final base = serverUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  final key = streamKey.trim().replaceFirst(RegExp(r'^/+'), '');
  if (base.isEmpty) return '';
  if (key.isEmpty) return base;
  return '$base/$key';
}

class PresetInfo {
  const PresetInfo(this.preset, this.label, this.serverUrl, this.keyHint, this.help);
  final DestinationPreset preset;
  final String label;
  final String serverUrl;
  final String keyHint;
  final String help;

  static const List<PresetInfo> all = <PresetInfo>[
    PresetInfo(
      DestinationPreset.youtube,
      'YouTube Live',
      'rtmp://a.rtmp.youtube.com/live2',
      'Stream key from YouTube Studio',
      'YouTube Studio > Live > Stream settings > Stream key',
    ),
    PresetInfo(
      DestinationPreset.facebook,
      'Facebook Live',
      'rtmps://live-api-s.facebook.com:443/rtmp/',
      'Persistent or one-time stream key',
      'Facebook Live Producer > Stream key',
    ),
    PresetInfo(
      DestinationPreset.twitch,
      'Twitch',
      'rtmp://live.twitch.tv/app',
      'Primary stream key from Twitch dashboard',
      'Twitch Dashboard > Settings > Stream > Primary Stream Key',
    ),
    PresetInfo(
      DestinationPreset.custom,
      'Custom RTMP',
      '',
      'Stream key or path',
      'Any server accepting RTMP or RTMPS, such as MediaMTX or nginx-rtmp',
    ),
  ];
}

class OverlayItem {
  const OverlayItem({
    required this.id,
    required this.type,
    this.text = '',
    this.imageName,
    this.imageBase64,
    this.x = 0,
    this.y = 0,
    this.width = 30,
    this.height = 10,
    this.opacity = 1,
  });

  final String id;

  /// text | image | timestamp
  final String type;
  final String text;
  final String? imageName;
  final String? imageBase64;

  /// Sprite position/size in percent of the frame (0..100).
  final double x;
  final double y;
  final double width;
  final double height;
  final double opacity;

  Uint8List? get imageBytes => imageBase64 == null ? null : base64Decode(imageBase64!);

  OverlayItem copyWith({
    String? id,
    String? type,
    String? text,
    String? imageName,
    String? imageBase64,
    double? x,
    double? y,
    double? width,
    double? height,
    double? opacity,
  }) {
    return OverlayItem(
      id: id ?? this.id,
      type: type ?? this.type,
      text: text ?? this.text,
      imageName: imageName ?? this.imageName,
      imageBase64: imageBase64 ?? this.imageBase64,
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      opacity: opacity ?? this.opacity,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'type': type,
        'text': text,
        'imageName': imageName,
        'imageBase64': imageBase64,
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'opacity': opacity,
      };

  Map<String, dynamic> toNativeMap() => <String, dynamic>{
        'id': id,
        'type': type,
        'text': text,
        if (type == 'image' && imageBase64 != null) 'bytes': base64Decode(imageBase64!),
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'opacity': opacity,
      };

  static OverlayItem fromMap(Map<dynamic, dynamic> map) => OverlayItem(
        id: map['id'] as String? ?? '',
        type: map['type'] as String? ?? 'text',
        text: map['text'] as String? ?? '',
        imageName: map['imageName'] as String?,
        imageBase64: map['imageBase64'] as String?,
        x: (map['x'] as num?)?.toDouble() ?? 0,
        y: (map['y'] as num?)?.toDouble() ?? 0,
        width: (map['width'] as num?)?.toDouble() ?? 30,
        height: (map['height'] as num?)?.toDouble() ?? 10,
        opacity: (map['opacity'] as num?)?.toDouble() ?? 1,
      );
}

class OverlayPreset {
  const OverlayPreset({required this.id, required this.name, required this.items});
  final String id;
  final String name;
  final List<OverlayItem> items;

  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'name': name,
        'items': items.map((e) => e.toMap()).toList(),
      };

  static OverlayPreset fromMap(Map<dynamic, dynamic> map) => OverlayPreset(
        id: map['id'] as String? ?? '',
        name: map['name'] as String? ?? 'Preset',
        items: (map['items'] as List<dynamic>? ?? <dynamic>[])
            .map((e) => OverlayItem.fromMap(Map<dynamic, dynamic>.from(e as Map)))
            .toList(),
      );
}

class RecordingItem {
  const RecordingItem({
    required this.id,
    required this.name,
    required this.uri,
    required this.createdAtMillis,
    required this.durationMs,
    required this.sizeBytes,
  });

  final String id;
  final String name;
  final String? uri;
  final int createdAtMillis;
  final int durationMs;
  final int sizeBytes;

  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'name': name,
        'uri': uri,
        'createdAtMillis': createdAtMillis,
        'durationMs': durationMs,
        'sizeBytes': sizeBytes,
      };

  static RecordingItem fromMap(Map<dynamic, dynamic> map) => RecordingItem(
        id: map['id'] as String? ?? '',
        name: map['name'] as String? ?? 'Recording',
        uri: map['uri'] as String?,
        createdAtMillis: (map['createdAtMillis'] as num?)?.toInt() ?? 0,
        durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
        sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      );
}
