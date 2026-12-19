import 'app_blocker_service.dart';
import 'image_picker_service.dart';

final AppBlockerService _nativeChannel = AppBlockerService();

Future<PickedCompressedImage?> pickAndCompressImage() =>
    _nativeChannel.pickAndCompressImage();
