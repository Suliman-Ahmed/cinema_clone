import 'package:cinema_clone/features/playback/domain/models/subtitle_cue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses SRT and normalizes the literal RTL marker', () {
    final cues = parseSubtitles('''
1
00:00:01,000 --> 00:00:03,500
[U+200F]مرحبا

2
00:00:04,000 --> 00:00:05,000
السطر الثاني
''');

    expect(cues, hasLength(2));
    expect(cues.first.start, const Duration(seconds: 1));
    expect(cues.first.end, const Duration(milliseconds: 3500));
    expect(cues.first.text, startsWith('\u200F'));
  });

  test('parses WEBVTT cues and removes markup', () {
    final cues = parseSubtitles('''WEBVTT

00:01.000 --> 00:02.000
<b>Hello</b>
''');

    expect(cues.single.text, 'Hello');
  });
}
