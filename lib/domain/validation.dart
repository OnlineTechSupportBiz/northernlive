// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'models.dart';

/// Resolution options are stored as landscape pixel dimensions; the encoder
/// rotation handles portrait output (720p = 1280x720 encoded, 720x1280 shown).
class ResolutionOption {
  const ResolutionOption(this.id, this.label, this.width, this.height, this.defaultBitrate);
  final String id;
  final String label;
  final int width;
  final int height;
  final int defaultBitrate;

  static const ResolutionOption p480 = ResolutionOption('480p', '480p', 854, 480, 1500000);
  static const ResolutionOption p720 = ResolutionOption('720p', '720p', 1280, 720, 2500000);
  static const ResolutionOption p1080 = ResolutionOption('1080p', '1080p', 1920, 1080, 5000000);

  static const List<ResolutionOption> all = <ResolutionOption>[p480, p720, p1080];

  static ResolutionOption byId(String id) =>
      all.firstWhere((r) => r.id == id, orElse: () => p720);
}

const List<int> kSupportedFps = <int>[24, 30, 60];

class StreamSettings {
  const StreamSettings({
    this.resolutionId = '720p',
    this.fps = 30,
    this.videoBitrate = 2500000,
    this.audioBitrate = 128000,
    this.orientation = 'portrait',
    this.keyframeInterval = 2,
    this.adaptiveBitrate = true,
    this.videoSource = 'back',
    this.audioSource = 'mic',
    this.recordWhileLive = true,
    this.usingSystemAudio = false,
  });

  final String resolutionId;
  final int fps;
  final int videoBitrate;
  final int audioBitrate;

  /// portrait | landscape
  final String orientation;
  final int keyframeInterval;
  final bool adaptiveBitrate;

  /// back | front | usb | screen
  final String videoSource;

  /// mic | system
  final String audioSource;
  final bool recordWhileLive;
  final bool usingSystemAudio;

  ResolutionOption get resolution => ResolutionOption.byId(resolutionId);
  bool get isPortrait => orientation == 'portrait';
  bool get isScreenSource => videoSource == 'screen';

  StreamSettings copyWith({
    String? resolutionId,
    int? fps,
    int? videoBitrate,
    int? audioBitrate,
    String? orientation,
    int? keyframeInterval,
    bool? adaptiveBitrate,
    String? videoSource,
    String? audioSource,
    bool? recordWhileLive,
    bool? usingSystemAudio,
  }) {
    return StreamSettings(
      resolutionId: resolutionId ?? this.resolutionId,
      fps: fps ?? this.fps,
      videoBitrate: videoBitrate ?? this.videoBitrate,
      audioBitrate: audioBitrate ?? this.audioBitrate,
      orientation: orientation ?? this.orientation,
      keyframeInterval: keyframeInterval ?? this.keyframeInterval,
      adaptiveBitrate: adaptiveBitrate ?? this.adaptiveBitrate,
      videoSource: videoSource ?? this.videoSource,
      audioSource: audioSource ?? this.audioSource,
      recordWhileLive: recordWhileLive ?? this.recordWhileLive,
      usingSystemAudio: usingSystemAudio ?? this.usingSystemAudio,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'resolutionId': resolutionId,
        'fps': fps,
        'videoBitrate': videoBitrate,
        'audioBitrate': audioBitrate,
        'orientation': orientation,
        'keyframeInterval': keyframeInterval,
        'adaptiveBitrate': adaptiveBitrate,
        'videoSource': videoSource,
        'audioSource': audioSource,
        'recordWhileLive': recordWhileLive,
        'usingSystemAudio': usingSystemAudio,
      };

  static StreamSettings fromMap(Map<dynamic, dynamic> map) => StreamSettings(
        resolutionId: map['resolutionId'] as String? ?? '720p',
        fps: (map['fps'] as num?)?.toInt() ?? 30,
        videoBitrate: (map['videoBitrate'] as num?)?.toInt() ?? 2500000,
        audioBitrate: (map['audioBitrate'] as num?)?.toInt() ?? 128000,
        orientation: map['orientation'] as String? ?? 'portrait',
        keyframeInterval: (map['keyframeInterval'] as num?)?.toInt() ?? 2,
        adaptiveBitrate: map['adaptiveBitrate'] as bool? ?? true,
        videoSource: map['videoSource'] as String? ?? 'back',
        audioSource: map['audioSource'] as String? ?? 'mic',
        recordWhileLive: map['recordWhileLive'] as bool? ?? true,
        usingSystemAudio: map['usingSystemAudio'] as bool? ?? false,
      );

  /// Config map consumed by the native `prepare` call.
  Map<String, dynamic> toNativeConfig({required bool muted}) {
    final res = resolution;
    return <String, dynamic>{
      'width': res.width,
      'height': res.height,
      'fps': fps,
      'videoBitrate': videoBitrate,
      'audioBitrate': audioBitrate,
      'orientation': orientation,
      'keyframeInterval': keyframeInterval,
      'adaptiveBitrate': adaptiveBitrate,
      'source': videoSource,
      'audioSource': audioSource,
      'muted': muted,
    };
  }
}

class ValidationResult {
  const ValidationResult.ok() : error = null;
  const ValidationResult.error(this.error);
  final String? error;
  bool get isValid => error == null;
}

final RegExp _rtmpScheme = RegExp(r'^rtmps?://', caseSensitive: false);
final RegExp _whitespace = RegExp(r'\s');

ValidationResult validateServerUrl(String value) {
  final url = value.trim();
  if (url.isEmpty) return const ValidationResult.error('Server URL is required');
  if (_whitespace.hasMatch(url)) return const ValidationResult.error('Server URL cannot contain spaces');
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return const ValidationResult.error('Enter a valid URL such as rtmp://host/app');
  }
  if (!_rtmpScheme.hasMatch(url)) {
    return const ValidationResult.error('URL must start with rtmp:// or rtmps://');
  }
  if (uri.hasPort && (uri.port <= 0 || uri.port > 65535)) {
    return const ValidationResult.error('Port must be between 1 and 65535');
  }
  return const ValidationResult.ok();
}

ValidationResult validateStreamKey(String value) {
  final key = value.trim();
  if (key.isEmpty) return const ValidationResult.error('Stream key is required');
  if (_whitespace.hasMatch(key)) return const ValidationResult.error('Stream key cannot contain spaces');
  if (key.length > 512) return const ValidationResult.error('Stream key is too long');
  return const ValidationResult.ok();
}

ValidationResult validateDestinationName(String value) {
  final name = value.trim();
  if (name.isEmpty) return const ValidationResult.error('Name is required');
  if (name.length > 60) return const ValidationResult.error('Name must be 60 characters or fewer');
  return const ValidationResult.ok();
}

ValidationResult validateVideoBitrate(String resolutionId, int bitrate) {
  final res = ResolutionOption.byId(resolutionId);
  final min = (res.defaultBitrate * 0.25).round();
  final max = (res.defaultBitrate * 2.5).round();
  if (bitrate < min) {
    return ValidationResult.error(
      'Bitrate must be at least ${(min / 1000).round()} kbps for ${res.label}',
    );
  }
  if (bitrate > max) {
    return ValidationResult.error(
      'Bitrate must be at most ${(max / 1000).round()} kbps for ${res.label}',
    );
  }
  return const ValidationResult.ok();
}

ValidationResult validateAudioBitrate(int bitrate) {
  if (bitrate < 64000 || bitrate > 320000) {
    return const ValidationResult.error('Audio bitrate must be between 64 and 320 kbps');
  }
  return const ValidationResult.ok();
}

ValidationResult validateFps(int fps) {
  if (!kSupportedFps.contains(fps)) {
    return ValidationResult.error('FPS must be one of ${kSupportedFps.join(', ')}');
  }
  return const ValidationResult.ok();
}

ValidationResult validateKeyframeInterval(int seconds) {
  if (seconds < 1 || seconds > 10) {
    return const ValidationResult.error('Keyframe interval must be between 1 and 10 seconds');
  }
  return const ValidationResult.ok();
}

ValidationResult validateSettings(StreamSettings settings) {
  final checks = <ValidationResult>[
    validateVideoBitrate(settings.resolutionId, settings.videoBitrate),
    validateAudioBitrate(settings.audioBitrate),
    validateFps(settings.fps),
    validateKeyframeInterval(settings.keyframeInterval),
  ];
  for (final check in checks) {
    if (!check.isValid) return check;
  }
  return const ValidationResult.ok();
}

int requiredUploadKbps(int destinations, StreamSettings settings) {
  final count = destinations < 1 ? 1 : destinations;
  final perStream = (settings.videoBitrate + settings.audioBitrate) / 1000;
  // 25% headroom for protocol overhead and bitrate spikes.
  return (perStream * count * 1.25).ceil();
}

String bandwidthNote(int destinations, StreamSettings settings) {
  final kbps = requiredUploadKbps(destinations, settings);
  final mbps = (kbps / 1000).toStringAsFixed(1);
  if (destinations <= 1) {
    return 'Plan for at least $mbps Mbps of upload bandwidth.';
  }
  return 'Streaming to $destinations destinations needs about $mbps Mbps of upload bandwidth '
      'at the same time. On slower connections, lower the bitrate or use fewer destinations.';
}

/// Sanity check for an overlay edit form.
ValidationResult validateOverlay(OverlayItem item) {
  if (item.type == 'text' && item.text.trim().isEmpty) {
    return const ValidationResult.error('Enter the overlay text');
  }
  if (item.type == 'image' && (item.imageBase64 == null || item.imageBase64!.isEmpty)) {
    return const ValidationResult.error('Choose an image for this overlay');
  }
  if (item.width < 5 || item.width > 100 || item.height < 5 || item.height > 100) {
    return const ValidationResult.error('Overlay size must be between 5% and 100%');
  }
  if (item.x < 0 || item.x > 100 || item.y < 0 || item.y > 100) {
    return const ValidationResult.error('Overlay position must stay within the frame');
  }
  if (item.opacity < 0.05 || item.opacity > 1) {
    return const ValidationResult.error('Opacity must be between 5% and 100%');
  }
  return const ValidationResult.ok();
}

/// Convenience used by forms to check a destination before saving.
ValidationResult validateDestinationFields({
  required String name,
  required String serverUrl,
  required String streamKey,
}) {
  final checks = <ValidationResult>[
    validateDestinationName(name),
    validateServerUrl(serverUrl),
    validateStreamKey(streamKey),
  ];
  for (final check in checks) {
    if (!check.isValid) return check;
  }
  return const ValidationResult.ok();
}
