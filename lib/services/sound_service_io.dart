import 'package:flutter/services.dart';

import 'app_blocker_service.dart';

final AppBlockerService _nativeChannel = AppBlockerService();

Future<void> playCompletionChime() async {
  try {
    await HapticFeedback.mediumImpact();
    await SystemSound.play(SystemSoundType.alert);
  } catch (_) {
    // Ignore platform audio unavailability in tests.
  }
  await _nativeChannel.playCompletionChime();
}

Future<void> startAmbient(
  String mode, {
  double volume = 0.7,
  String? customUri,
}) async {
  await _nativeChannel.startAmbientSound(
    mode,
    volume: volume,
    customUri: customUri,
  );
}

Future<void> setAmbientVolume(double volume) async {
  await _nativeChannel.setAmbientVolume(volume);
}

Future<void> stopAmbient() async {
  await _nativeChannel.stopAmbientSound();
}
