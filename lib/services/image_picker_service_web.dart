import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'image_picker_service.dart';

Future<PickedCompressedImage?> pickAndCompressImage() async {
  final completer = Completer<PickedCompressedImage?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/*';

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
    final originalSize = file.size;
    final fileName = file.name;
    final reader = web.FileReader();

    reader.onLoadEnd.listen((_) {
      final result = reader.result;
      if (result == null) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final dataUrl = (result as JSString).toDart;
      final img = web.HTMLImageElement();

      img.onLoad.listen((_) {
        try {
          const maxDim = 1024;
          final srcW = img.naturalWidth > 0 ? img.naturalWidth : 1024;
          final srcH = img.naturalHeight > 0 ? img.naturalHeight : 1024;
          final scale = math.min(
            1.0,
            maxDim / math.max(srcW, srcH).toDouble(),
          );
          final targetW = math.max(1, (srcW * scale).round());
          final targetH = math.max(1, (srcH * scale).round());

          final canvas = web.HTMLCanvasElement()
            ..width = targetW
            ..height = targetH;
          final ctx = canvas.context2D;
          ctx.drawImage(img, 0, 0, targetW.toDouble(), targetH.toDouble());

          final compressedDataUrl = canvas.toDataURL('image/jpeg', 0.78.toJS);
          final commaIdx = compressedDataUrl.indexOf(',');
          if (commaIdx == -1) {
            if (!completer.isCompleted) completer.complete(null);
            return;
          }
          final bytes = base64Decode(compressedDataUrl.substring(commaIdx + 1));
          if (!completer.isCompleted) {
            completer.complete(
              PickedCompressedImage(
                bytes: Uint8List.fromList(bytes),
                mimeType: 'image/jpeg',
                fileName: fileName,
                originalBytes: originalSize,
              ),
            );
          }
        } catch (_) {
          if (!completer.isCompleted) completer.complete(null);
        }
      });

      img.onError.listen((_) {
        if (!completer.isCompleted) completer.complete(null);
      });

      img.src = dataUrl;
    });

    reader.readAsDataURL(file);
  });

  input.click();
  return completer.future.timeout(
    const Duration(minutes: 3),
    onTimeout: () => null,
  );
}
