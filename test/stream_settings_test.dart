// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter_test/flutter_test.dart';
import 'package:northernlive/domain/validation.dart';

void main() {
  group('StreamSettings', () {
    test('defaults are a sane 720p30 portrait setup', () {
      const s = StreamSettings();
      expect(s.resolutionId, '720p');
      expect(s.resolution.width, 1280);
      expect(s.resolution.height, 720);
      expect(s.fps, 30);
      expect(s.videoBitrate, 2500000);
      expect(s.audioBitrate, 128000);
      expect(s.orientation, 'portrait');
      expect(s.isPortrait, isTrue);
      expect(s.adaptiveBitrate, isTrue);
      expect(validateSettings(s).isValid, isTrue);
    });

    test('map round trip preserves every field', () {
      const s = StreamSettings(
        resolutionId: '1080p',
        fps: 60,
        videoBitrate: 6000000,
        audioBitrate: 192000,
        orientation: 'landscape',
        keyframeInterval: 4,
        adaptiveBitrate: false,
        videoSource: 'screen',
        audioSource: 'system',
        recordWhileLive: false,
      );
      final restored = StreamSettings.fromMap(s.toMap());
      expect(restored.resolutionId, '1080p');
      expect(restored.fps, 60);
      expect(restored.videoBitrate, 6000000);
      expect(restored.audioBitrate, 192000);
      expect(restored.orientation, 'landscape');
      expect(restored.keyframeInterval, 4);
      expect(restored.adaptiveBitrate, isFalse);
      expect(restored.videoSource, 'screen');
      expect(restored.audioSource, 'system');
      expect(restored.recordWhileLive, isFalse);
    });

    test('fromMap tolerates missing keys', () {
      final restored = StreamSettings.fromMap(<String, dynamic>{});
      expect(restored.resolutionId, '720p');
      expect(restored.fps, 30);
    });

    test('toNativeConfig maps orientation and dimensions', () {
      const s = StreamSettings(
        resolutionId: '480p',
        fps: 24,
        videoBitrate: 1500000,
        audioBitrate: 96000,
        orientation: 'portrait',
        keyframeInterval: 3,
        adaptiveBitrate: false,
        videoSource: 'front',
      );
      final config = s.toNativeConfig(muted: true);
      expect(config['width'], 854);
      expect(config['height'], 480);
      expect(config['fps'], 24);
      expect(config['videoBitrate'], 1500000);
      expect(config['audioBitrate'], 96000);
      expect(config['orientation'], 'portrait');
      expect(config['keyframeInterval'], 3);
      expect(config['adaptiveBitrate'], isFalse);
      expect(config['source'], 'front');
      expect(config['muted'], isTrue);
    });

    test('copyWith keeps untouched fields', () {
      const s = StreamSettings();
      final next = s.copyWith(fps: 60, orientation: 'landscape');
      expect(next.fps, 60);
      expect(next.orientation, 'landscape');
      expect(next.isPortrait, isFalse);
      expect(next.videoBitrate, s.videoBitrate);
      expect(next.resolutionId, s.resolutionId);
    });

    test('validateSettings rejects invalid combinations', () {
      expect(validateSettings(const StreamSettings(fps: 25)).isValid, isFalse);
      expect(validateSettings(const StreamSettings(videoBitrate: 1000000, resolutionId: '1080p')).isValid, isFalse);
      expect(validateSettings(const StreamSettings(audioBitrate: 1000)).isValid, isFalse);
      expect(validateSettings(const StreamSettings(keyframeInterval: 20)).isValid, isFalse);
    });
  });
}
