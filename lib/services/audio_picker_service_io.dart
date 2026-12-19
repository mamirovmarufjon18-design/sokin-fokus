import 'app_blocker_service.dart';
import 'audio_picker_service.dart';

final AppBlockerService _nativeChannel = AppBlockerService();

Future<PickedAudioTrack?> pickAudioTrack() => _nativeChannel.pickAudioTrack();
