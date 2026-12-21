import 'package:material_ui/material_ui.dart';

import '../services/app_blocker_service.dart';

/// Shows the Play-Store-compliant prominent disclosure before navigating to
/// Android Accessibility settings.
Future<bool> showAccessibilityDisclosureDialog(BuildContext context) async {
  final accepted = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const Key('accessibility_disclosure_dialog'),
      icon: const Icon(Icons.accessibility_new_rounded, size: 32),
      title: const Text(
        'Maxsus imkoniyatlar (Accessibility) ruxsati',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sokin Fokus ilovasi siz belgilagan fokus taymeri yoki kunlik jadval vaqtida chalg\'ituvchi ilovalar (Instagram, TikTok, YouTube va h.k.) ochilganini aniqlab, ustiga diqqat qalqonini chiqarish uchun Maxsus imkoniyatlar (AccessibilityService) xizmatidan foydalanadi.',
              style: TextStyle(fontSize: 13.5, height: 1.4),
            ),
            SizedBox(height: 10),
            Text(
              '• Ekran matni, shaxsiy xabarlar, parollar yoki boshqa ma\'lumotlar mutlaqo o\'qilmaydi va tashqariga yuborilmaydi.\n'
              '• Faqat hozir ochiq bo\'lgan ilova paket nomi tekshiriladi.\n'
              '• Ruxsatni istalgan vaqtda telefon sozlamalaridan o\'chirib qo\'yishingiz mumkin.',
              style: TextStyle(fontSize: 12.5, height: 1.4),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Bekor qilish'),
        ),
        FilledButton(
          key: const Key('accessibility_disclosure_accept'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Roziman, sozlamaga o\'tish'),
        ),
      ],
    ),
  );
  return accepted ?? false;
}

/// Shows prominent disclosure first, then opens system Accessibility settings
/// if the user consents.
Future<bool> requestAccessibilityWithDisclosure(
  BuildContext context,
  AppBlockerService blockerService,
) async {
  final accepted = await showAccessibilityDisclosureDialog(context);
  if (!accepted) return false;
  await blockerService.requestAccessibilityPermission();
  return true;
}
