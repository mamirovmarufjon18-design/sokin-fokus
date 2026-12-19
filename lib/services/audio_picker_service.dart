import 'audio_picker_service_stub.dart'
    if (dart.library.js_interop) 'audio_picker_service_web.dart'
    if (dart.library.io) 'audio_picker_service_io.dart' as impl;

class PickedAudioTrack {
  final String title;
  final String uri;

  const PickedAudioTrack({
    required this.title,
    required this.uri,
  });
}

Future<PickedAudioTrack?> pickAudioTrack() => impl.pickAudioTrack();
