final class Category {
  const Category({
    required this.id,
    required this.arabicTitle,
    required this.englishTitle,
    this.description,
    this.imageUrl,
    this.thumbnailUrl,
  });

  final String id;
  final String arabicTitle;
  final String englishTitle;
  final String? description;
  final Uri? imageUrl;
  final Uri? thumbnailUrl;
}
