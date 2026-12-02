import '../../app/env.dart';

class HeroSlide {
  final int id;
  final String title;
  final String subtitle;
  final String? imagePath;
  final String? buttonLabel;
  final String? link;
  const HeroSlide(
      {required this.id,
      required this.title,
      required this.subtitle,
      this.imagePath,
      this.buttonLabel,
      this.link});
  String get imageUrl => Env.assetUrl(imagePath ?? '');
  factory HeroSlide.fromJson(Map<String, dynamic> j) => HeroSlide(
        id: (j['id'] ?? 0) as int,
        title: (j['title'] ?? '').toString(),
        subtitle: (j['subtitle'] ?? '').toString(),
        imagePath: j['image']?.toString(),
        buttonLabel: j['button_label']?.toString(),
        link: j['link']?.toString(),
      );
}

class HomeSection {
  final int id;
  final String key;
  final String title;
  final String source;
  final String? sourceValue;
  final int limit;
  const HomeSection(
      {required this.id,
      required this.key,
      required this.title,
      required this.source,
      this.sourceValue,
      this.limit = 10});
  factory HomeSection.fromJson(Map<String, dynamic> j) => HomeSection(
        id: (j['id'] ?? 0) as int,
        key: (j['key'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        source: (j['source'] ?? '').toString(),
        sourceValue: j['source_value']?.toString(),
        limit: ((j['limit'] ?? 10) as num).round(),
      );
}
