import 'app_blocker_service.dart';

final AppBlockerService _channel = AppBlockerService();

Future<void> openExternalUrl(String url) => _channel.openExternalUrl(url);
