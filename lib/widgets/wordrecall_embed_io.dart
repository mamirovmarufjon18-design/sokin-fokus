import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

Widget buildWordRecallEmbed({
  required String url,
  required int reloadVersion,
}) {
  if (!kIsWeb && Platform.isAndroid) {
    return AndroidView(
      key: ValueKey('android_wordrecall_${url.hashCode}_$reloadVersion'),
      viewType: 'uz.sokinfokus/wordrecall_webview',
      creationParams: <String, dynamic>{'url': url},
      creationParamsCodec: const StandardMessageCodec(),
    );
  }

  if (!kIsWeb && Platform.isIOS) {
    return UiKitView(
      key: ValueKey('ios_wordrecall_${url.hashCode}_$reloadVersion'),
      viewType: 'uz.sokinfokus/wordrecall_webview',
      creationParams: <String, dynamic>{'url': url},
      creationParamsCodec: const StandardMessageCodec(),
    );
  }

  return Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.menu_book_rounded, size: 42),
                const SizedBox(height: 10),
                const Text(
                  'WordRecallUZ — 4000 Essential English Words',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  'So\'zlarni rasmlar bilan yodlash, test va onlayn imtihon platformasi Android, iOS va brauzerda ilova ichida ochiladi.\n($url)',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
