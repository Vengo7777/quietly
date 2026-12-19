import '../models/place.dart';
import 'routing.dart';

/// Only saved descriptions supply facts; suggestions never invent menus or history.
class GuideNarration {
  static String intro(String from, String to, WalkRoute? route, int stops) {
    final length = route == null
        ? ''
        : ' Это ${(route.distanceMeters / 1000).toStringAsFixed(1).replaceAll('.', ',')} километра, примерно ${(route.durationSeconds / 60).round()} минут без остановок.';
    return 'Начнём прогулку от «$from» и дойдём до «$to».$length '
        '${stops == 0 ? 'Пойдём по пешеходному пути на карте.' : 'По дороге заглянем в выбранные вами места.'} '
        'Я подскажу, когда подойдём к остановке. Можно идти в своём темпе и делать паузы.';
  }

  static String place(Place p) {
    if (p.guideFacts.isNotEmpty) return '${p.name}. ${p.guideFacts}';
    final action = switch (p.category) {
      'park' || 'garden' =>
        'Здесь можно сделать небольшой круг по дорожкам и отдохнуть от улиц.',
      'cafe' => 'Если хочется сделать паузу, загляните за кофе. Выберите напиток по меню и присмотритесь, где вам будет удобно посидеть.',
      'gallery' => 'Можно зайти посмотреть экспозицию. Перед входом проверьте часы работы и нужен ли билет.',
      'water' => 'Здесь можно сделать паузу у воды, осмотреться и затем продолжить путь.',
      'embankment' => 'Пройдитесь вдоль воды. Здесь можно остановиться и посмотреть на реку, прежде чем продолжить путь.',
      'library' => 'Если хочется почитать или немного посидеть, посмотрите, открыт ли вход для посетителей.',
      _ => 'Здесь можно ненадолго остановиться и осмотреться.',
    };
    final summary = p.summary.trim();
    // Catalog import notes are useful in the source card, but not as spoken stories.
    final generic =
        summary.isEmpty ||
        RegExp(
          r'спешелти-кофейня для остановки|кофейня.*для паузы|музыка и заполненность|уровень музыки|объект.*openstreetmap|территори.*openstreetmap|из открыт|кандидат|тишина не|координат|зел[её]ная территори|каталог|адрес.*источник',
          caseSensitive: false,
        ).hasMatch(summary);
    final facts = generic ? '' : ' $summary';
    return '${p.name}.$facts $action';
  }

  static String full(
    String from,
    String to,
    WalkRoute? route,
    List<Place> stops,
  ) => [intro(from, to, route, stops.length), ...stops.map(place)].join('\n\n');
}
