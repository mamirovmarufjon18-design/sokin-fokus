class BlockedApp {
  final String id;
  final String name;
  final String subtitle;
  final List<String> androidPackages;
  final bool isSelected;

  const BlockedApp({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.androidPackages,
    required this.isSelected,
  });

  BlockedApp copyWith({bool? isSelected}) {
    return BlockedApp(
      id: id,
      name: name,
      subtitle: subtitle,
      androidPackages: androidPackages,
      isSelected: isSelected ?? this.isSelected,
    );
  }

  static List<BlockedApp> defaults() {
    return const [
      BlockedApp(
        id: 'instagram',
        name: 'Instagram',
        subtitle: 'Reels va lentalardan himoya',
        androidPackages: [
          'com.instagram.android',
          'com.instagram.lite',
          'com.instagram.barcelona',
        ],
        isSelected: true,
      ),
      BlockedApp(
        id: 'tiktok',
        name: 'TikTok',
        subtitle: 'Qisqa videolar chalg\'ishini to\'xtatish',
        androidPackages: [
          'com.zhiliaoapp.musically',
          'com.ss.android.ugc.trill',
          'com.zhiliaoapp.musically.go',
          'com.ss.android.ugc.trill.go',
          'com.ss.android.ugc.aweme',
        ],
        isSelected: true,
      ),
      BlockedApp(
        id: 'youtube',
        name: 'YouTube',
        subtitle: 'Shorts va tavsiyalarni cheklash',
        androidPackages: [
          'com.google.android.youtube',
          'com.google.android.apps.youtube.kids',
        ],
        isSelected: false,
      ),
      BlockedApp(
        id: 'telegram',
        name: 'Telegram',
        subtitle: 'Guruh va kanallarga chalg\'imaslik',
        androidPackages: [
          'org.telegram.messenger',
          'org.telegram.plus',
          'org.thunderdog.challegram',
          'org.telegram.messenger.web',
        ],
        isSelected: false,
      ),
    ];
  }
}
