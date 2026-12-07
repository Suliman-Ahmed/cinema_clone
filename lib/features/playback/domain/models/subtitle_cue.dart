final class SubtitleCue {
  const SubtitleCue({
    required this.start,
    required this.end,
    required this.text,
  });
  final Duration start;
  final Duration end;
  final String text;
}

List<SubtitleCue> parseSubtitles(String source) {
  final normalized = source
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('[U+200F]', '\u200F')
      .trim();
  final blocks = normalized.split(RegExp(r'\n{2,}'));
  final cues = <SubtitleCue>[];
  final timing = RegExp(
    r'(\d{1,2}:)?\d{1,2}:\d{2}[,.]\d{3}\s*-->\s*(\d{1,2}:)?\d{1,2}:\d{2}[,.]\d{3}',
  );
  for (final block in blocks) {
    final lines = block.split('\n');
    final timingIndex = lines.indexWhere((line) => timing.hasMatch(line));
    if (timingIndex < 0) continue;
    final values = lines[timingIndex].split('-->');
    final start = _parseSubtitleTime(values[0].trim());
    final end = _parseSubtitleTime(values[1].trim().split(' ').first);
    if (start == null || end == null || end <= start) continue;
    final text = lines
        .skip(timingIndex + 1)
        .join('\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .trim();
    if (text.isNotEmpty) {
      cues.add(SubtitleCue(start: start, end: end, text: text));
    }
  }
  cues.sort((a, b) => a.start.compareTo(b.start));
  return cues;
}

Duration? _parseSubtitleTime(String value) {
  final parts = value.replaceAll(',', '.').split(':');
  if (parts.length != 2 && parts.length != 3) return null;
  final seconds = double.tryParse(parts.last);
  final minutes = int.tryParse(parts[parts.length - 2]);
  final hours = parts.length == 3 ? int.tryParse(parts.first) : 0;
  if (seconds == null || minutes == null || hours == null) return null;
  return Duration(
    hours: hours,
    minutes: minutes,
    milliseconds: (seconds * 1000).round(),
  );
}
