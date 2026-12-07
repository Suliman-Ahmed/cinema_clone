final class Transcode {
  const Transcode({
    required this.name,
    required this.resolution,
    required this.container,
    required this.fileName,
    required this.url,
  });
  final String name;
  final String resolution;
  final String container;
  final String fileName;
  final Uri url;

  int get verticalResolution =>
      int.tryParse(resolution.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
}
