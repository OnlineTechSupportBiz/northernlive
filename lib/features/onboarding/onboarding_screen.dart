// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/permissions.dart';
import '../../core/responsive.dart';
import '../../state/providers.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _page = 0;

  PermissionOutcome? _cameraOutcome;
  PermissionOutcome? _micOutcome;
  PermissionOutcome? _notificationOutcome;
  bool _requesting = false;

  static const int _pageCount = 5;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _request(Permission permission, void Function(PermissionOutcome) assign) async {
    setState(() => _requesting = true);
    final outcome = await requestPermission(permission);
    if (!mounted) return;
    setState(() {
      _requesting = false;
      assign(outcome);
    });
  }

  void _next() {
    if (_page >= _pageCount - 1) {
      ref.read(onboardingControllerProvider.notifier).complete();
      return;
    }
    _pageController.nextPage(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _back() {
    if (_page == 0) return;
    _pageController.previousPage(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  if (_page > 0)
                    IconButton(
                      tooltip: 'Back',
                      onPressed: _back,
                      icon: const Icon(Icons.arrow_back),
                    ),
                  const Spacer(),
                  if (_page < _pageCount - 1)
                    TextButton(
                      onPressed: () => _pageController.jumpToPage(_pageCount - 1),
                      child: const Text('Skip'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (value) => setState(() => _page = value),
                children: [
                  ContentWidth(
                    maxWidth: 560,
                    child: _IntroPage(
                    icon: Icons.sensors,
                    title: 'Broadcast from your pocket',
                    body:
                        'NorthernLive sends your camera, a USB camera, or your screen to YouTube, Facebook, Twitch, or any RTMP server you run.',
                    bullets: const [
                      'Up to several destinations at once',
                      'Text, logo, and timestamp overlays',
                      'Records to your Gallery while you stream',
                    ],
                  ),
                  ),
                  ContentWidth(
                    maxWidth: 560,
                    child: _PermissionPage(
                    icon: Icons.camera_alt_outlined,
                    title: 'Camera access',
                    body:
                        'NorthernLive needs the camera to build the video preview and the broadcast. Nothing is recorded until you tap Go Live.',
                    buttonLabel: _cameraOutcome == null ? 'Allow camera' : 'Allow camera again',
                    outcome: _cameraOutcome,
                    busy: _requesting,
                    onRequest: () => _request(Permission.camera, (o) => _cameraOutcome = o),
                  ),
                  ),
                  ContentWidth(
                    maxWidth: 560,
                    child: _PermissionPage(
                    icon: Icons.mic_none,
                    title: 'Microphone access',
                    body:
                        'The microphone carries your voice into the stream. You can mute yourself at any time on the live screen.',
                    buttonLabel: _micOutcome == null ? 'Allow microphone' : 'Allow microphone again',
                    outcome: _micOutcome,
                    busy: _requesting,
                    onRequest: () => _request(Permission.microphone, (o) => _micOutcome = o),
                  ),
                  ),
                  ContentWidth(
                    maxWidth: 560,
                    child: _PermissionPage(
                    icon: Icons.notifications_active_outlined,
                    title: 'Live notification',
                    body:
                        'A small ongoing notification keeps the broadcast alive when you switch apps, and it has a Stop button.',
                    buttonLabel:
                        _notificationOutcome == null ? 'Allow notifications' : 'Allow notifications again',
                    outcome: _notificationOutcome,
                    busy: _requesting,
                    onRequest: () =>
                        _request(Permission.notification, (o) => _notificationOutcome = o),
                    optional: true,
                  ),
                  ),
                  ContentWidth(
                    maxWidth: 560,
                    child: const _IntroPage(
                    icon: Icons.check_circle_outline,
                    title: 'You are ready',
                    body:
                        'Add a destination, pick your resolution and frame rate, then tap Go Live. You can change sources, overlays, and bitrate before every broadcast.',
                    bullets: [
                      'Check Settings for 1080p and 60 fps options',
                      'Use the Destinations tab to keep keys safe',
                      'Recordings land in the Library tab and your Gallery',
                    ],
                  ),
                  ),
                ],
              ),
            ),
            ContentWidth(
              maxWidth: 560,
              child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _pageCount,
                  (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: index == _page ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: index == _page
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
            ),
            ContentWidth(
              maxWidth: 560,
              child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _next,
                  child: Text(_page == _pageCount - 1 ? 'Start broadcasting' : 'Continue'),
                ),
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IntroPage extends StatelessWidget {
  const _IntroPage({
    required this.icon,
    required this.title,
    required this.body,
    required this.bullets,
  });

  final IconData icon;
  final String title;
  final String body;
  final List<String> bullets;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 16),
      children: [
        Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 44, color: scheme.primary),
        ),
        const SizedBox(height: 28),
        Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Text(body, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.45)),
        const SizedBox(height: 24),
        ...bullets.map(
          (b) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.check_circle, size: 20, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(child: Text(b, style: Theme.of(context).textTheme.bodyMedium)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PermissionPage extends StatelessWidget {
  const _PermissionPage({
    required this.icon,
    required this.title,
    required this.body,
    required this.buttonLabel,
    required this.outcome,
    required this.busy,
    required this.onRequest,
    this.optional = false,
  });

  final IconData icon;
  final String title;
  final String body;
  final String buttonLabel;
  final PermissionOutcome? outcome;
  final bool busy;
  final VoidCallback onRequest;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 16),
      children: [
        Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 44, color: scheme.primary),
        ),
        const SizedBox(height: 28),
        Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Text(body, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.45)),
        if (optional)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Optional, but recommended while broadcasting.',
                style: Theme.of(context).textTheme.bodySmall),
          ),
        const SizedBox(height: 22),
        if (outcome == PermissionOutcome.granted)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.green),
                SizedBox(width: 8),
                Text('Permission granted'),
              ],
            ),
          )
        else ...[
          if (outcome == PermissionOutcome.denied)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                optional
                    ? 'Notifications stay off. You can still go live.'
                    : 'Permission was denied. Tap below to try again.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (outcome == PermissionOutcome.permanentlyDenied) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Android blocked this permission. Open settings to turn it on.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => openAppSettings(),
              icon: const Icon(Icons.settings),
              label: const Text('Open app settings'),
            ),
            const SizedBox(height: 10),
          ],
          FilledButton.icon(
            onPressed: busy ? null : onRequest,
            icon: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(icon),
            label: Text(buttonLabel),
          ),
        ],
      ],
    );
  }
}
