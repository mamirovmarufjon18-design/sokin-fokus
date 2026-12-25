# Sokin Fokus — iOS versiyasi bo'yicha qo'llanma

Android versiyaga tegmasdan, `ios/` papkasi va GitHub Actions orqali alohida iOS versiya tayyorlangan.

## Nimalar ishlaydi
- Vazifalar, kunlik jadval, statistika va Pro/Admin rejimi
- Doimiy saqlash (`Application Support/SokinFokus`)
- Fokus taymeri, Pomodoro va fon tovushlari (`rain`, `fireplace`, `forest`, `lofi`, `calm`, `custom` MP3 — ekran o'chganida ham ishlaydi)
- Qo'ng'iroq/Siri tugagach fon tovushini avtomatik davom ettirish
- Lokal bildirishnomalar (`UNUserNotificationCenter`) — eslatmalar va sessiya yakuni
- WordRecallUZ ilova ichida (`WKWebView`) va Cambridge Lug'at
- Galereyadan rasm tanlash va siqish (`PHPickerViewController`)
- Audio/MP3 tanlash (`UIDocumentPickerViewController`)
- Sokin Fokus ikonkasi (barcha 15 o'lcham, shaffofliksiz) va to'q-yashil ochilish ekrani (`LaunchScreen.storyboard`)
- App Store / TestFlight uchun `PrivacyInfo.xcprivacy`

## Mac'siz `.ipa` yig'ish (bepul)
1. Loyihani GitHub'ga `push` qiling.
2. GitHub'da **Actions → Sokin Fokus iOS Build → Run workflow** tugmasini bosing.
3. Build tugagach, **Artifacts** bo'limidan `SokinFokus-iOS-unsigned-ipa` (`SokinFokus_unsigned.ipa`) faylini yuklab oling.

## iPhone'ga o'rnatish (bepul yo'llar)
- **PWA (eng oson, 7 kunlik cheklovsiz):** GitHub Pages'dagi saytni iPhone **Safari**'da oching → **Share → Add to Home Screen**.
- **Sideloadly (haqiqiy `.ipa` ilova):** Windows'ga Sideloadly o'rnating, `SokinFokus_unsigned.ipa` faylini yuklang va oddiy bepul Apple ID bilan iPhone'ga o'rnating (har 7 kunda qayta imzolanadi).

## Muhim eslatma: ilovalarni bloklash
iOS tizimi Android'dagidek `AccessibilityService` yoki overlay orqali boshqa ilovalarni (Instagram, TikTok, YouTube, Telegram) yopishga ruxsat bermaydi. Tizimli bloklash faqat **Apple Screen Time API** (`FamilyControls`, `ManagedSettings`, `DeviceActivity`) orqali ishlaydi va buning uchun pullik **Apple Developer Program** ($99/yil) hamda Apple'ning maxsus ruxsati kerak.
