class StudyResource {
  final String id;
  final String title;
  final String subtitle;
  final String url;

  const StudyResource({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.url,
  });

  static List<StudyResource> defaults() {
    return const [
      StudyResource(
        id: 'wordrecall',
        title: 'WordRecallUZ',
        subtitle: '4000 Essential English Words',
        url: 'https://wordrecalluz.netlify.app/',
      ),
      StudyResource(
        id: 'cambridge',
        title: 'Cambridge Lug\'at',
        subtitle: 'Inglizcha izohli lug\'at va talaffuz',
        url: 'https://dictionary.cambridge.org/',
      ),
    ];
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'url': url,
    };
  }

  factory StudyResource.fromJson(Map<String, dynamic> json) {
    return StudyResource(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Dars',
      subtitle: json['subtitle'] as String? ?? '',
      url: json['url'] as String? ?? 'https://wordrecalluz.netlify.app/',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is StudyResource &&
        other.id == id &&
        other.title == title &&
        other.subtitle == subtitle &&
        other.url == url;
  }

  @override
  int get hashCode => Object.hash(id, title, subtitle, url);
}
