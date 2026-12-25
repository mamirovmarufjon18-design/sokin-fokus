import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'audio_picker_service.dart';
import 'image_picker_service.dart';

class BlockerPlatformStatus {
  final bool isNativeAndroid;
  final bool isNativeIOS;
  final bool accessibilityGranted;
  final bool usageStatsGranted;
  final bool overlayGranted;
  final bool batteryUnrestricted;
  final bool notificationsGranted;

  const BlockerPlatformStatus({
    required this.isNativeAndroid,
    this.isNativeIOS = false,
    this.accessibilityGranted = false,
    required this.usageStatsGranted,
    required this.overlayGranted,
    this.batteryUnrestricted = true,
    this.notificationsGranted = false,
  });

  bool get allPermissionsGranted => isNativeIOS
      ? notificationsGranted
      : (accessibilityGranted || (usageStatsGranted && overlayGranted));
}

class AppBlockerService {
  static const MethodChannel _channel =
      MethodChannel('uz.sokinfokus/app_blocker');

  bool _isSessionActive = false;
  bool get isSessionActive => _isSessionActive;

  bool get isAndroidNative =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get isIOSNative =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  bool get isMobileNative => isAndroidNative || isIOSNative;

  Future<BlockerPlatformStatus> getPermissionStatus() async {
    if (!isMobileNative) {
      return const BlockerPlatformStatus(
        isNativeAndroid: false,
        usageStatsGranted: false,
        overlayGranted: false,
      );
    }

    try {
      final result =
          await _channel.invokeMapMethod<String, dynamic>('checkPermissions');
      return BlockerPlatformStatus(
        isNativeAndroid: isAndroidNative,
        isNativeIOS: isIOSNative || (result?['isNativeIOS'] as bool? ?? false),
        accessibilityGranted:
            result?['accessibilityGranted'] as bool? ?? false,
        usageStatsGranted: result?['usageStatsGranted'] as bool? ?? false,
        overlayGranted: result?['overlayGranted'] as bool? ?? false,
        batteryUnrestricted:
            result?['batteryUnrestricted'] as bool? ?? false,
        notificationsGranted:
            result?['notificationsGranted'] as bool? ?? false,
      );
    } on MissingPluginException {
      return BlockerPlatformStatus(
        isNativeAndroid: isAndroidNative,
        isNativeIOS: isIOSNative,
        usageStatsGranted: false,
        overlayGranted: false,
      );
    } on PlatformException {
      return BlockerPlatformStatus(
        isNativeAndroid: isAndroidNative,
        isNativeIOS: isIOSNative,
        usageStatsGranted: false,
        overlayGranted: false,
      );
    }
  }

  Future<bool> requestNotificationPermission() async {
    if (!isIOSNative) return false;
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestNotificationPermission');
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> requestAccessibilityPermission() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod<void>('requestAccessibilityPermission');
    } on MissingPluginException {
      // Ignored safely.
    }
  }

  Future<void> requestUsageStatsPermission() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod<void>('requestUsageStatsPermission');
    } on MissingPluginException {
      // Ignored in tests or non-native builds.
    }
  }

  Future<void> requestOverlayPermission() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod<void>('requestOverlayPermission');
    } on MissingPluginException {
      // Ignored in tests or non-native builds.
    }
  }

  Future<void> requestBatteryOptimization() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod<void>('requestBatteryOptimization');
    } on MissingPluginException {
      // Ignored safely.
    }
  }

  Future<void> openAppSettings() async {
    if (!isMobileNative) return;
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } on MissingPluginException {
      // Ignored safely.
    }
  }

  Future<void> openOtherPermissions() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod<void>('openOtherPermissions');
    } on MissingPluginException {
      // Ignored safely.
    }
  }

  Future<void> startBlocking({
    required List<String> packages,
    required int durationSeconds,
    required String taskTitle,
  }) async {
    _isSessionActive = packages.isNotEmpty;
    if (!isMobileNative || packages.isEmpty || durationSeconds <= 0) return;
    try {
      await _channel.invokeMethod<void>('startBlocking', {
        'packages': packages,
        'durationSeconds': durationSeconds,
        'taskTitle': taskTitle,
      });
    } on MissingPluginException {
      // Fallback safely if native channel is absent.
    } on PlatformException {
      // Keep timer running even if permission wasn't granted yet.
    }
  }

  Future<void> stopBlocking() async {
    _isSessionActive = false;
    if (!isMobileNative) return;
    try {
      await _channel.invokeMethod<void>('stopBlocking');
    } on MissingPluginException {
      // Ignored safely.
    } on PlatformException {
      // Ignored safely.
    }
  }

  Future<void> setScheduleRule({
    required bool enabled,
    required int startMinutes,
    required int endMinutes,
    required List<String> packages,
  }) async {
    if (!isMobileNative) return;
    try {
      await _channel.invokeMethod<void>('setScheduleRule', {
        'enabled': enabled,
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
        'packages': packages,
      });
    } on MissingPluginException {
      // Ignored safely.
    } on PlatformException {
      // Ignored safely.
    }
  }

  Future<int> getBlockedAttemptsCount() async {
    if (!isMobileNative) return 0;
    try {
      final count = await _channel.invokeMethod<int>('getBlockedAttemptsCount');
      return count ?? 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  Future<void> playCompletionChime() async {
    if (!isMobileNative) return;
    try {
      await _channel.invokeMethod<void>('playCompletionChime');
    } on MissingPluginException {
      // Ignored safely.
    } on PlatformException {
      // Ignored safely.
    }
  }

  Future<void> startAmbientSound(
    String mode, {
    double volume = 0.7,
    String? customUri,
  }) async {
    if (!isMobileNative) return;
    try {
      await _channel.invokeMethod<void>('startAmbientSound', {
        'mode': mode,
        'volume': volume,
        'customUri': ?customUri,
      });
    } on MissingPluginException {
      // Ignored safely.
    } on PlatformException {
      // Ignored safely.
    }
  }

  Future<void> setAmbientVolume(double volume) async {
    if (!isMobileNative) return;
    try {
      await _channel.invokeMethod<void>('setAmbientVolume', {'volume': volume});
    } on MissingPluginException {
      // Ignored safely.
    } on PlatformException {
      // Ignored safely.
    }
  }

  Future<void> stopAmbientSound() async {
    if (!isMobileNative) return;
    try {
      await _channel.invokeMethod<void>('stopAmbientSound');
    } on MissingPluginException {
      // Ignored safely.
    } on PlatformException {
      // Ignored safely.
    }
  }

  Future<void> showReminderNotification({
    required String title,
    required String body,
  }) async {
    if (!isMobileNative) return;
    try {
      await _channel.invokeMethod<void>('showReminderNotification', {
        'title': title,
        'body': body,
      });
    } on MissingPluginException {
      // Ignored safely.
    } on PlatformException {
      // Ignored safely.
    }
  }

  Future<void> openExternalUrl(String url) async {
    if (!isMobileNative) return;
    try {
      await _channel.invokeMethod<void>('openExternalUrl', {'url': url});
    } on MissingPluginException {
      // Ignored safely.
    } on PlatformException {
      // Ignored safely.
    }
  }

  Future<PickedCompressedImage?> pickAndCompressImage() async {
    if (!isMobileNative) return null;
    try {
      final result =
          await _channel.invokeMapMethod<String, dynamic>('pickAndCompressImage');
      if (result == null) return null;
      final rawBytes = result['bytes'];
      if (rawBytes is! Uint8List || rawBytes.isEmpty) return null;
      return PickedCompressedImage(
        bytes: rawBytes,
        mimeType: result['mimeType'] as String? ?? 'image/jpeg',
        fileName: result['fileName'] as String? ?? 'image.jpg',
        originalBytes: (result['originalBytes'] as num?)?.toInt() ?? rawBytes.length,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<PickedAudioTrack?> pickAudioTrack() async {
    if (!isMobileNative) return null;
    try {
      final result =
          await _channel.invokeMapMethod<String, dynamic>('pickAudioTrack');
      if (result == null) return null;
      final uri = result['uri'] as String?;
      if (uri == null || uri.isEmpty) return null;
      return PickedAudioTrack(
        title: result['title'] as String? ?? 'Musiqa.mp3',
        uri: uri,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
