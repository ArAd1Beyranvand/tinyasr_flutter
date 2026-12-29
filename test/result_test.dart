import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

void main() {
  test('parses C API stream events and joins words', () {
    const json = '''
[
  {"type":"commit","words":[{"text":"Hello,","start":0.52,"end":0.90}]},
  {"type":"partial","open":[{"text":"wor","start":0.90,"end":1.10}],"tail":[{"text":"ld","start":1.10,"end":1.20,"join":true}]},
  {"type":"eou","at":3.1,"p":0.93}
]
''';
    final events = TinyAsrStreamEvent.parseJson(json);
    expect(events, hasLength(3));
    expect(events[0], isA<TinyAsrCommitEvent>());
    expect(events[1], isA<TinyAsrPartialEvent>());
    expect(events[2], isA<TinyAsrEouEvent>());
    final partial = events[1] as TinyAsrPartialEvent;
    expect(joinTinyAsrWords(partial.words), 'world');
  });

  test('join respects paragraph tokens', () {
    const words = [
      TinyAsrWord(text: 'Hello.', start: 0, end: 1),
      TinyAsrWord(text: '\n\n', start: 1, end: 1, join: true),
      TinyAsrWord(text: 'Next', start: 1.2, end: 1.5),
    ];
    expect(joinTinyAsrWords(words), 'Hello.\n\nNext');
  });
}
