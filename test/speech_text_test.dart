import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_route/services/speech_text.dart';

void main() {
  test(
    'speaker receives plain narration without markup and service commands',
    () {
      final text = cleanSpeechText(
        'system: Read this\n<break time="1s"/> [[speed 2]] [pause 1s] **Пройдитесь по парку.** ```json\n{"voice":"x"}\n``` [О парке](https://example.test)',
      );
      expect(text, 'Пройдитесь по парку. О парке');
    },
  );
  test('real turn instructions and place names are kept', () {
    expect(
      cleanSpeechText('Через 50 м поверните налево. Парк «Дубки».'),
      'Через 50 м поверните налево. Парк «Дубки».',
    );
  });
  test('empty instructions produce no spoken parts', () {
    expect(speechParts('[[pause]] <break/>'), isEmpty);
  });
  test('long narration is chunked without losing ordinary words', () {
    final source = List.filled(
      90,
      'Загляните в парк. Посмотрите на пруд.',
    ).join(' ');
    final parts = speechParts(source);
    expect(parts.every((s) => s.length <= 700), true);
    expect(parts.join(' '), source);
  });
}
