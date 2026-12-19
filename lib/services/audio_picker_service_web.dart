import 'dart:async';

import 'package:web/web.dart' as web;

import 'audio_picker_service.dart';

String? _lastBlobUrl;

Future<PickedAudioTrack?> pickAudioTrack() async {
  final completer = Completer<PickedAudioTrack?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'audio/*';

  input.onChange.listen((_) {
    final files = input.files;
    if (files == null || files.length == 0) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final file = files.item(0);
    if (file == null) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    if (_lastBlobUrl != null) {
      web.URL.revokeObjectURL(_lastBlobUrl!);
    }
    final objectUrl = web.URL.createObjectURL(file);
    _lastBlobUrl = objectUrl;
    if (!completer.isCompleted) {
      completer.complete(
        PickedAudioTrack(
          title: file.name,
          uri: objectUrl,
        ),
      );
    }
  });

  input.click();
  return completer.future.timeout(
    const Duration(minutes: 3),
    onTimeout: () => null,
  );
}
