// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/responsive.dart';
import '../../domain/validation.dart';
import '../../state/providers.dart';
import '../overlays/overlay_sheet.dart';
import 'live_controller.dart';
import 'widgets/native_preview.dart';

class LiveScreen extends ConsumerStatefulWidget {
  const LiveScreen({super.key});

  @override
  ConsumerState<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends ConsumerState<LiveScreen> {
  double _scaleStartZoom = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(liveControllerProvider.notifier).initialize();
    });
  }

  void _showError(String message, bool opensSettings) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        action: opensSettings
            ? SnackBarAction(
                label: 'Settings',
                onPressed: () {
                  // Opening Android app settings is handled by the permission helper.
                  ref.read(liveControllerProvider.notifier).goLive();
                },
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(liveControllerProvider);
    final settings = ref.watch(settingsControllerProvider);
    final destinations = ref.watch(destinationControllerProvider).value ?? const [];
    final overlayState = ref.watch(overlayControllerProvider);
    final controller = ref.read(liveControllerProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    ref.listen<LiveState>(liveControllerProvider, (previous, next) {
      if (next.notice != null && next.noticeId != previous?.noticeId) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(next.notice!)));
        controller.clearNotice();
      }
      if (next.errorMessage != null && next.errorMessage != previous?.errorMessage) {
        _showError(next.errorMessage!, next.errorOpensSettings);
        controller.clearError();
      }
    });

    final canPreview = state.prepared && !settings.isScreenSource;
    final statusLabel = state.live ? 'LIVE' : (state.preparing ? 'STARTING' : 'READY');

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = isCompactLiveLayout(constraints);
            return Stack(
          fit: StackFit.expand,
          children: [
            // Preview with tap-to-focus and pinch-to-zoom.
            LayoutBuilder(
              builder: (context, constraints) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    if (!canPreview) return;
                    final size = constraints.biggest;
                    controller.tapToFocus(
                      details.localPosition.dx / size.width,
                      details.localPosition.dy / size.height,
                    );
                  },
                  onScaleStart: (_) => _scaleStartZoom = state.zoom,
                  onScaleUpdate: (details) {
                    if (!canPreview || state.zoomMax <= 1) return;
                    controller.setZoom(_scaleStartZoom * details.scale);
                  },
                  child: const NativePreview(),
                );
              },
            ),
            if (!canPreview)
              IgnorePointer(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        settings.isScreenSource ? Icons.screen_share_outlined : Icons.videocam_outlined,
                        size: 56,
                        color: Colors.white54,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        settings.isScreenSource
                            ? 'Screen capture'
                            : (state.preparing ? 'Starting camera...' : 'Camera preview'),
                        style: const TextStyle(color: Colors.white70, fontSize: 16),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        settings.isScreenSource
                            ? 'The broadcast fills with your screen.'
                            : 'Tap Go Live to allow camera and start the preview.',
                        style: const TextStyle(color: Colors.white38, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            // Top scrim with live status.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: EdgeInsets.fromLTRB(16, compact ? 8 : 12, 16, compact ? 18 : 28),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xB3000000), Color(0x00000000)],
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: state.live ? Colors.red.shade600 : Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            state.live ? Icons.circle : Icons.radio_button_unchecked,
                            size: 10,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            statusLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (state.live) ...[
                      const SizedBox(width: 10),
                      Text(
                        state.durationLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    if (state.recording) ...[
                      const SizedBox(width: 8),
                      const Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 14),
                      const Text('REC', style: TextStyle(color: Colors.white, fontSize: 11)),
                    ],
                    const Spacer(),
                    if (settings.adaptiveBitrate && !compact)
                      const _Pill(icon: Icons.auto_graph, label: 'Adaptive'),
                    if (state.connections.length > 1 && !compact) ...[
                      const SizedBox(width: 8),
                      _Pill(icon: Icons.podcasts, label: '${state.connections.length} out'),
                    ],
                  ],
                    ),
                  ),
                ),
              ),
            ),
            // Bottom control panel.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: EdgeInsets.fromLTRB(16, compact ? 18 : 36, 16, compact ? 10 : 16),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xE6000000)],
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: kLivePanelMaxWidth),
                    child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (state.warning != null) _WarningBanner(message: state.warning!),
                    if (state.errorsOrWarningsVisible) const SizedBox(height: 4),
                    if (state.connections.isNotEmpty) ...[
                      SizedBox(
                        height: compact ? 30 : 34,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: state.connections.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final c = state.connections[i];
                            return _ConnectionChip(connection: c);
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    _StatsRow(state: state, settings: settings),
                    if (!compact) ...[
                      const SizedBox(height: 10),
                      Text(
                        destinations.isEmpty
                            ? 'Add a destination to go live.'
                            : bandwidthNote(destinations.length, settings),
                        style: const TextStyle(color: Colors.white60, fontSize: 11.5, height: 1.35),
                      ),
                    ],
                    SizedBox(height: compact ? 8 : 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _RoundControl(
                          tooltip: state.muted ? 'Unmute microphone' : 'Mute microphone',
                          icon: state.muted ? Icons.mic_off : Icons.mic,
                          active: state.muted,
                          onPressed: controller.toggleMute,
                        ),
                        _RoundControl(
                          tooltip: 'Flip camera',
                          icon: Icons.cameraswitch_outlined,
                          onPressed: (settings.isScreenSource || settings.videoSource == 'usb')
                              ? null
                              : controller.flipCamera,
                        ),
                        _RoundControl(
                          tooltip: 'Toggle flashlight',
                          icon: state.torch ? Icons.flash_on : Icons.flash_off,
                          active: state.torch,
                          onPressed: (settings.isScreenSource || settings.videoSource == 'usb')
                              ? null
                              : controller.toggleTorch,
                        ),
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _RoundControl(
                              tooltip: 'Overlays',
                              icon: Icons.layers_outlined,
                              onPressed: () => showOverlaySheet(context),
                            ),
                            if (overlayState.active.isNotEmpty)
                              Positioned(
                                right: -2,
                                top: -2,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: scheme.primary,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${overlayState.active.length}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: scheme.onPrimary,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    SizedBox(height: compact ? 8 : 14),
                    _GoLiveButton(
                      live: state.live,
                      busy: state.preparing,
                      compact: compact,
                      onPressed: state.live ? controller.stopLive : controller.goLive,
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 8),
                      Text(
                        state.live
                            ? 'Streaming continues in the background. Use the notification to stop.'
                            : '${settings.resolution.label} • ${settings.fps} fps • ${settings.orientation}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white38, fontSize: 11),
                      ),
                    ],
                  ],
                ),
                ),
              ),
              ),
            ),
          ],
        );
          },
        ),
      ),
    );
  }
}

extension on LiveState {
  bool get errorsOrWarningsVisible => warning != null;
}

class _GoLiveButton extends StatelessWidget {
  const _GoLiveButton({
    required this.live,
    required this.busy,
    required this.onPressed,
    this.compact = false,
  });
  final bool live;
  final bool busy;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: compact ? 48 : 56,
      child: FilledButton.icon(
        key: const Key('go-live-button'),
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: live ? const Color(0xFFD32F2F) : NorthernColors.accent,
          foregroundColor: live ? Colors.white : Colors.black,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 0.2),
        ),
        icon: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              )
            : Icon(live ? Icons.stop_circle_outlined : Icons.sensors),
        label: Text(live ? 'Stop Broadcast' : 'Go Live'),
      ),
    );
  }
}

class NorthernColors {
  static const Color accent = Color(0xFF33D6C4);
}

class _RoundControl extends StatelessWidget {
  const _RoundControl({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? NorthernColors.accent.withValues(alpha: 0.24) : Colors.white10,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(
              icon,
              color: !enabled
                  ? Colors.white24
                  : (active ? NorthernColors.accent : Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.state, required this.settings});
  final LiveState state;
  final StreamSettings settings;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _Stat(
          label: 'Duration',
          value: state.live ? state.durationLabel : '--:--',
        ),
        _Stat(
          label: 'Bitrate',
          value: state.live ? formatBitrate(state.bitrateKbps) : '${(settings.videoBitrate / 1000).round()}k',
        ),
        _Stat(
          label: 'FPS',
          value: state.live ? '${state.fps}' : '${settings.fps}',
        ),
        _Stat(
          label: 'Dropped',
          value: state.live ? '${state.droppedFrames}' : '0',
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white38, fontSize: 10.5)),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConnectionChip extends StatelessWidget {
  const _ConnectionChip({required this.connection});
  final DestinationConnection connection;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (connection.state) {
      'connected' => (Colors.greenAccent, 'Live'),
      'connecting' => (Colors.amberAccent, 'Connecting'),
      'reconnecting' => (Colors.orangeAccent, 'Reconnecting'),
      'failed' => (Colors.redAccent, 'Failed'),
      'disconnected' => (Colors.white54, 'Stopped'),
      _ => (Colors.white60, 'Ready'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: color),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Text(
              connection.name.isEmpty ? 'Destination' : connection.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: color, fontSize: 11)),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white70),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
        ],
      ),
    );
  }
}

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFF4A2D00),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFB7791F)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFFFC857), size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Color(0xFFFFE7B0), fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}
