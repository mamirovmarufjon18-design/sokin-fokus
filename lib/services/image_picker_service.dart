import 'dart:typed_data';

import 'image_picker_service_stub.dart'
    if (dart.library.js_interop) 'image_picker_service_web.dart'
    if (dart.library.io) 'image_picker_service_io.dart' as impl;

class PickedCompressedImage {
  final Uint8List bytes;
  final String mimeType;
  final String fileName;
  final int originalBytes;

  const PickedCompressedImage({
    required this.bytes,
    required this.mimeType,
    required this.fileName,
    required this.originalBytes,
  });

  int get compressedBytes => bytes.length;

  int get savedPercent {
    if (originalBytes <= 0 || compressedBytes >= originalBytes) return 0;
    return (((originalBytes - compressedBytes) / originalBytes) * 100).round();
  }
}

Future<PickedCompressedImage?> pickAndCompressImage() =>
    impl.pickAndCompressImage();
