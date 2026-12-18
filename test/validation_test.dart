// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter_test/flutter_test.dart';
import 'package:northernlive/core/formatters.dart';
import 'package:northernlive/domain/models.dart';
import 'package:northernlive/domain/validation.dart';

void main() {
  group('server URL validation', () {
    test('accepts rtmp and rtmps URLs', () {
      expect(validateServerUrl('rtmp://a.rtmp.youtube.com/live2').isValid, isTrue);
      expect(validateServerUrl('rtmps://live-api-s.facebook.com:443/rtmp/').isValid, isTrue);
      expect(validateServerUrl('rtmp://192.168.1.20:1935/live').isValid, isTrue);
    });

    test('rejects empty, wrong scheme, spaces and missing host', () {
      expect(validateServerUrl('').isValid, isFalse);
      expect(validateServerUrl('http://example.com/live').isValid, isFalse);
      expect(validateServerUrl('rtmp://exa mple.com/live').isValid, isFalse);
      expect(validateServerUrl('rtmp:///live').isValid, isFalse);
      expect(validateServerUrl('not a url').isValid, isFalse);
    });

    test('rejects out of range ports', () {
      expect(validateServerUrl('rtmp://host:70000/live').isValid, isFalse);
    });
  });

  group('stream key validation', () {
    test('accepts realistic keys', () {
      expect(validateStreamKey('abcd-1234-efgh-5678').isValid, isTrue);
      expect(validateStreamKey('live_abc123-XYZ').isValid, isTrue);
    });

    test('rejects empty, whitespace, and oversized keys', () {
      expect(validateStreamKey('').isValid, isFalse);
      expect(validateStreamKey('   ').isValid, isFalse);
      expect(validateStreamKey('key with space').isValid, isFalse);
      expect(validateStreamKey('a' * 513).isValid, isFalse);
    });
  });

  group('endpoint building', () {
    test('joins server URL and key without duplicate slashes', () {
      expect(
        buildEndpoint('rtmp://a.rtmp.youtube.com/live2', 'abc123'),
        'rtmp://a.rtmp.youtube.com/live2/abc123',
      );
      expect(
        buildEndpoint('rtmps://live-api-s.facebook.com:443/rtmp/', '/key-xyz'),
        'rtmps://live-api-s.facebook.com:443/rtmp/key-xyz',
      );
      expect(buildEndpoint('rtmp://host/app', ''), 'rtmp://host/app');
      expect(buildEndpoint('', 'key'), '');
    });

    test('preset ingest URLs are correct', () {
      final yt = PresetInfo.all.firstWhere((p) => p.preset == DestinationPreset.youtube);
      final fb = PresetInfo.all.firstWhere((p) => p.preset == DestinationPreset.facebook);
      final tw = PresetInfo.all.firstWhere((p) => p.preset == DestinationPreset.twitch);
      expect(yt.serverUrl, 'rtmp://a.rtmp.youtube.com/live2');
      expect(fb.serverUrl, 'rtmps://live-api-s.facebook.com:443/rtmp/');
      expect(tw.serverUrl, 'rtmp://live.twitch.tv/app');
    });
  });

  group('bitrate and bandwidth rules', () {
    test('validates video bitrate ranges per resolution', () {
      expect(validateVideoBitrate('720p', 2500000).isValid, isTrue);
      expect(validateVideoBitrate('720p', 50000).isValid, isFalse);
      expect(validateVideoBitrate('1080p', 6000000).isValid, isTrue);
      expect(validateVideoBitrate('480p', 9000000).isValid, isFalse);
    });

    test('validates audio bitrate, fps and keyframe interval', () {
      expect(validateAudioBitrate(128000).isValid, isTrue);
      expect(validateAudioBitrate(32000).isValid, isFalse);
      expect(validateFps(30).isValid, isTrue);
      expect(validateFps(25).isValid, isFalse);
      expect(validateKeyframeInterval(2).isValid, isTrue);
      expect(validateKeyframeInterval(0).isValid, isFalse);
    });

    test('computes required upload with headroom and multi-destination note', () {
      const settings = StreamSettings(videoBitrate: 2500000, audioBitrate: 128000);
      expect(requiredUploadKbps(1, settings), 3285);
      expect(requiredUploadKbps(3, settings), 9855);
      expect(bandwidthNote(3, settings), contains('3 destinations'));
    });
  });

  group('destination form checks', () {
    test('combines field validation', () {
      expect(
        validateDestinationFields(
          name: 'Main',
          serverUrl: 'rtmp://host/app',
          streamKey: 'key',
        ).isValid,
        isTrue,
      );
      expect(
        validateDestinationFields(name: '', serverUrl: 'rtmp://host/app', streamKey: 'key').error,
        'Name is required',
      );
      expect(
        validateDestinationFields(name: 'Main', serverUrl: 'rtmp://host/app', streamKey: '').error,
        'Stream key is required',
      );
    });

    test('overlay validation', () {
      const text = OverlayItem(id: 'a', type: 'text', text: 'Hello');
      const image = OverlayItem(id: 'b', type: 'image');
      expect(validateOverlay(text).isValid, isTrue);
      expect(validateOverlay(image).error, contains('image'));
      expect(
        validateOverlay(const OverlayItem(id: 'c', type: 'text', text: 'x', width: 2)).isValid,
        isFalse,
      );
    });
  });

  group('formatters', () {
    test('masks stream keys keeping last four characters', () {
      expect(maskStreamKey('abcdefgh1234'), '••••••••1234');
      expect(maskStreamKey('abcd'), '••••');
      expect(maskStreamKey(''), '');
    });

    test('formats durations and byte sizes', () {
      expect(formatDurationMs(0), '00:00');
      expect(formatDurationMs(65000), '01:05');
      expect(formatDurationMs(3661000), '01:01:01');
      expect(formatBytes(2048), '2.0 KB');
      expect(formatBitrate(2500), '2.5 Mbps');
    });
  });
}
