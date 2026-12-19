/// The speaker receives narration, never markup, logs or model instructions.
String cleanSpeechText(String input) {
  var text = input.replaceAll(RegExp(r'```[\s\S]*?```'), ' ');
  text = text.replaceAllMapped(
    RegExp(r'\[([^\]]+)\]\(https?://[^)]+\)'),
    (m) => m[1]!,
  );
  text = text.replaceAll(RegExp(r'https?://\S+|<[^>]*>|\[\[[\s\S]*?\]\]'), ' ');
  text = text.replaceAll(
    RegExp(
      r'\[(?:pause|break|silence|speed|rate|voice|pitch|пауза)[^\]]*\]',
      caseSensitive: false,
    ),
    ' ',
  );
  text = text.replaceAll(
    RegExp(
      r'^\s*(?:system|assistant|user|role|instructions|instruction|voice|speaker|model|event|type|ssml|команда|инструкция)\s*[:=].*$',
      multiLine: true,
      caseSensitive: false,
    ),
    ' ',
  );
  text = text.replaceAll(RegExp(r'\{[^{}]*\}|[*_`#]|[→↗↘•·×]'), ' ');
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

List<String> speechParts(String text) {
  final result = <String>[];
  var rest = cleanSpeechText(text);
  while (rest.isNotEmpty) {
    if (rest.length <= 700) {
      result.add(rest);
      break;
    }
    var cut = rest.lastIndexOf(RegExp(r'[.!?]'), 699);
    if (cut < 150) cut = rest.lastIndexOf(' ', 699);
    if (cut < 1) cut = 699;
    result.add(rest.substring(0, cut + 1).trim());
    rest = rest.substring(cut + 1).trim();
  }
  return result;
}
