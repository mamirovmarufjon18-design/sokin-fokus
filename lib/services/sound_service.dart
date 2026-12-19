import 'sound_service_stub.dart'
    if (dart.library.js_interop) 'sound_service_web.dart'
    if (dart.library.io) 'sound_service_io.dart' as impl;

enum AmbientSoundMode {
  off,
  rain,
  calm,
  lofi,
  fireplace,
  forest,
  custom;

  String get label => switch (this) {
    AmbientSoundMode.off => 'O\'chiq',
    AmbientSoundMode.rain => 'Yomg\'ir',
    AmbientSoundMode.calm => 'Sokin ohang',
    AmbientSoundMode.lofi => 'Lo-fi musiqa',
    AmbientSoundMode.fireplace => 'Kamin',
    AmbientSoundMode.forest => 'O\'rmon',
    AmbientSoundMode.custom => 'O\'z musiqam',
  };

  String get id => switch (this) {
    AmbientSoundMode.off => 'off',
    AmbientSoundMode.rain => 'rain',
    AmbientSoundMode.calm => 'calm',
    AmbientSoundMode.lofi => 'lofi',
    AmbientSoundMode.fireplace => 'fireplace',
    AmbientSoundMode.forest => 'forest',
    AmbientSoundMode.custom => 'custom',
  };
}

class SoundService {
  SoundService._();

  static final SoundService instance = SoundService._();

  AmbientSoundMode _activeMode = AmbientSoundMode.off;
  double _volume = 0.7;
  String? _customUri;
  String? _customTitle;

  AmbientSoundMode get activeMode => _activeMode;
  double get volume => _volume;
  String? get customUri => _customUri;
  String? get customTitle => _customTitle;

  Future<void> playCompletionChime() => impl.playCompletionChime();

  Future<void> setVolume(double value) async {
    final clamped = value.clamp(0.0, 1.0);
    _volume = clamped;
    await impl.setAmbientVolume(clamped);
  }

  Future<void> setCustomTrack({
    required String uri,
    required String title,
  }) async {
    _customUri = uri;
    _customTitle = title;
    _activeMode = AmbientSoundMode.custom;
    await impl.startAmbient('custom', volume: _volume, customUri: uri);
  }

  Future<void> setAmbientMode(AmbientSoundMode mode) async {
    _activeMode = mode;
    if (mode == AmbientSoundMode.off) {
      await impl.stopAmbient();
    } else if (mode == AmbientSoundMode.custom) {
      if (_customUri == null || _customUri!.isEmpty) {
        await impl.stopAmbient();
        return;
      }
      await impl.startAmbient(
        'custom',
        volume: _volume,
        customUri: _customUri,
      );
    } else {
      await impl.startAmbient(mode.id, volume: _volume);
    }
  }

  Future<void> stopAmbient() async {
    _activeMode = AmbientSoundMode.off;
    await impl.stopAmbient();
  }
}
