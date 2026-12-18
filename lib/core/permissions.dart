// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:permission_handler/permission_handler.dart';

enum PermissionOutcome { granted, denied, permanentlyDenied }

Future<PermissionOutcome> requestPermission(Permission permission) async {
  var status = await permission.status;
  if (status.isGranted || status.isLimited) return PermissionOutcome.granted;
  if (status.isPermanentlyDenied) return PermissionOutcome.permanentlyDenied;
  status = await permission.request();
  if (status.isGranted || status.isLimited) return PermissionOutcome.granted;
  if (status.isPermanentlyDenied) return PermissionOutcome.permanentlyDenied;
  return PermissionOutcome.denied;
}

/// Requests the permissions needed to go live. Returns null when everything is
/// granted, otherwise a user-facing message describing what is missing.
Future<({String message, bool openSettings})?> ensureStreamingPermissions({
  required bool needsCamera,
  required bool needsMicrophone,
  PermissionOutcome? cameraOutcome,
  PermissionOutcome? microphoneOutcome,
}) async {
  if (needsCamera) {
    final outcome = cameraOutcome ?? await requestPermission(Permission.camera);
    if (outcome != PermissionOutcome.granted) {
      return (
        message: outcome == PermissionOutcome.permanentlyDenied
            ? 'Camera permission is blocked. Enable it in Android settings to stream.'
            : 'Camera permission is required to stream.',
        openSettings: outcome == PermissionOutcome.permanentlyDenied,
      );
    }
  }
  if (needsMicrophone) {
    final outcome = microphoneOutcome ?? await requestPermission(Permission.microphone);
    if (outcome != PermissionOutcome.granted) {
      return (
        message: outcome == PermissionOutcome.permanentlyDenied
            ? 'Microphone permission is blocked. Enable it in Android settings to include sound.'
            : 'Microphone permission is required to include sound.',
        openSettings: outcome == PermissionOutcome.permanentlyDenied,
      );
    }
  }
  // Notifications are optional for streaming; ask once for the live notification.
  await requestPermission(Permission.notification);
  return null;
}
