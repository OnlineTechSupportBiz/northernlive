// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/responsive.dart';
import '../../domain/validation.dart';
import '../../state/providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final settingsController = ref.read(settingsControllerProvider.notifier);
    final themeMode = ref.watch(themeControllerProvider);
    final destinations = ref.watch(destinationControllerProvider).value ?? const [];

    Future<void> apply(StreamSettings next) async {
      await settingsController.update(next);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ContentWidth(
        maxWidth: 720,
        child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const _SectionHeader('Video'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Resolution'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ResolutionOption.all
                        .map(
                          (r) => ChoiceChip(
                            label: Text(r.label),
                            selected: settings.resolutionId == r.id,
                            onSelected: (_) {
                              apply(settings.copyWith(
                                resolutionId: r.id,
                                videoBitrate: r.defaultBitrate,
                              ));
                            },
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 16),
                  const Text('Frame rate'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: kSupportedFps
                        .map(
                          (fps) => ChoiceChip(
                            label: Text('$fps fps'),
                            selected: settings.fps == fps,
                            onSelected: (_) => apply(settings.copyWith(fps: fps)),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Text('Video bitrate'),
                      const Spacer(),
                      Text(formatBitrate(settings.videoBitrate ~/ 1000)),
                    ],
                  ),
                  Slider(
                    value: settings.videoBitrate.toDouble(),
                    min: 250000,
                    max: 12000000,
                    divisions: 47,
                    label: formatBitrate(settings.videoBitrate ~/ 1000),
                    onChanged: (v) {
                      final rounded = ((v / 250000).round() * 250000).clamp(250000, 12000000);
                      apply(settings.copyWith(videoBitrate: rounded));
                    },
                  ),
                  Text(
                    'Allowed for ${settings.resolution.label}: '
                    '${((settings.resolution.defaultBitrate * 0.25) / 1000).round()} to '
                    '${((settings.resolution.defaultBitrate * 2.5) / 1000).round()} kbps.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  const Text('Orientation'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        avatar: const Icon(Icons.stay_current_portrait, size: 18),
                        label: const Text('Portrait'),
                        selected: settings.orientation == 'portrait',
                        onSelected: (_) => apply(settings.copyWith(orientation: 'portrait')),
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.stay_current_landscape, size: 18),
                        label: const Text('Landscape'),
                        selected: settings.orientation == 'landscape',
                        onSelected: (_) => apply(settings.copyWith(orientation: 'landscape')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const _SectionHeader('Audio'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('Audio bitrate'),
                      const Spacer(),
                      Text('${settings.audioBitrate ~/ 1000} kbps'),
                    ],
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    initialValue: settings.audioBitrate,
                    decoration: const InputDecoration(labelText: 'Audio quality'),
                    items: const [64000, 96000, 128000, 192000, 256000, 320000]
                        .map((v) => DropdownMenuItem(value: v, child: Text('${v ~/ 1000} kbps')))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) apply(settings.copyWith(audioBitrate: value));
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text('Keyframe interval'),
                  Row(
                    children: [
                      Expanded(
                        child: Slider(
                          value: settings.keyframeInterval.toDouble(),
                          min: 1,
                          max: 10,
                          divisions: 9,
                          label: '${settings.keyframeInterval}s',
                          onChanged: (v) =>
                              apply(settings.copyWith(keyframeInterval: v.round())),
                        ),
                      ),
                      SizedBox(width: 44, child: Text('${settings.keyframeInterval}s')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const _SectionHeader('Sources'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Video source'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _sourceChip(context, ref, settings, 'back', 'Back camera', Icons.camera_alt_outlined),
                      _sourceChip(context, ref, settings, 'front', 'Front camera', Icons.camera_front_outlined),
                      _sourceChip(context, ref, settings, 'usb', 'USB / UVC', Icons.usb),
                      _sourceChip(context, ref, settings, 'screen', 'Screen', Icons.screen_share_outlined),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    switch (settings.videoSource) {
                      'usb' => 'Connect a UVC camera over USB OTG. Android asks for permission when it starts.',
                      'screen' => 'Streams the device screen. Android asks for screen capture consent when you go live or return to Live.',
                      'front' => 'Uses the front-facing camera. Switch during a broadcast with the flip button.',
                      _ => 'Uses the rear camera. Switch during a broadcast with the flip button.',
                    },
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (settings.videoSource == 'screen') ...[
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Use system audio'),
                      subtitle: const Text('Captures app audio (Android 10+). Turn off to use the microphone.'),
                      value: settings.audioSource == 'system',
                      onChanged: (value) => apply(
                        settings.copyWith(audioSource: value ? 'system' : 'mic'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const _SectionHeader('Broadcast'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Adaptive bitrate'),
                  subtitle: const Text('Lowers and restores the video bitrate when the connection is congested.'),
                  value: settings.adaptiveBitrate,
                  onChanged: (value) => apply(settings.copyWith(adaptiveBitrate: value)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Record while streaming'),
                  subtitle: const Text('Saves an MP4 to the Gallery when the broadcast ends.'),
                  value: settings.recordWhileLive,
                  onChanged: (value) => apply(settings.copyWith(recordWhileLive: value)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Text(
              destinations.isEmpty
                  ? bandwidthNote(1, settings)
                  : bandwidthNote(destinations.length, settings),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const _SectionHeader('Appearance'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Theme'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final mode in const [ThemeMode.system, ThemeMode.dark, ThemeMode.light])
                        ChoiceChip(
                          label: Text(switch (mode) {
                            ThemeMode.system => 'System',
                            ThemeMode.dark => 'Dark',
                            ThemeMode.light => 'Light',
                          }),
                          selected: themeMode == mode,
                          onSelected: (_) async {
                            await ref.read(themeControllerProvider.notifier).setMode(mode);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const _SectionHeader('About'),
          Card(
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('NorthernLive'),
                  subtitle: Text('Version 1.0.0'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.replay),
                  title: const Text('Show onboarding again'),
                  onTap: () async {
                    await ref.read(onboardingControllerProvider.notifier).reset();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _sourceChip(
    BuildContext context,
    WidgetRef ref,
    StreamSettings settings,
    String value,
    String label,
    IconData icon,
  ) {
    return ChoiceChip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      selected: settings.videoSource == value,
      onSelected: (_) async {
        final next = settings.copyWith(
          videoSource: value,
          audioSource: value == 'screen' ? settings.audioSource : 'mic',
        );
        await ref.read(settingsControllerProvider.notifier).update(next);
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              letterSpacing: 1.1,
              fontWeight: FontWeight.w800,
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}
