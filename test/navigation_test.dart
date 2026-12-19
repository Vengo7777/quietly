import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:quiet_route/models/place.dart';
import 'package:quiet_route/services/guide_narration.dart';
import 'package:quiet_route/services/guide_audio.dart';
import 'package:quiet_route/services/navigation_session.dart';
import 'package:quiet_route/services/routing.dart';

class FakeLocation implements WalkLocation {
  final controller = StreamController<LocationFix>();
  bool prepared = false;
  @override
  Future<void> prepare() async {
    prepared = true;
  }

  @override
  Stream<LocationFix> get fixes => controller.stream;
}

void main() {
  const a = LatLng(55.76, 37.60), b = LatLng(55.76, 37.62);
  const cafe = Place(
    id: 'coffee',
    name: 'Кофейня',
    category: 'cafe',
    point: LatLng(55.76, 37.61),
  );
  late FakeLocation location;
  late NavigationSession session;
  setUp(() {
    location = FakeLocation();
    session = NavigationSession(
      route: const WalkRoute([a, b], 1250, 1000),
      from: 'А',
      to: 'Б',
      stops: [cafe],
      location: location,
    );
  });
  tearDown(() async {
    session.dispose();
    unawaited(location.controller.close());
  });
  test('explicit start, real GPS progress, pause unsubscribes', () async {
    expect(location.prepared, false);
    await session.start();
    expect(location.prepared, true);
    session.accept(LocationFix(const LatLng(55.76, 37.605), 5, DateTime.now()));
    expect(session.fraction, closeTo(.25, .01));
    expect(session.remaining, closeTo(937.5, 5));
    expect(session.arrived, false);
    session.pause();
    session.accept(
      LocationFix(b, 5, DateTime.now().add(const Duration(seconds: 1))),
    );
    expect(session.arrived, false);
    expect(location.controller.hasListener, false);
  });
  test('far-away position never simulates walking or arrival', () async {
    await session.start();
    session.accept(LocationFix(const LatLng(50.11, 8.68), 10, DateTime.now()));
    expect(session.offRoute, true);
    expect(session.fraction, 0);
    expect(session.arrived, false);
    expect(session.hint, contains('До маршрута'));
  });
  test('poor accuracy and stale fixes do not advance', () async {
    await session.start();
    session.accept(
      LocationFix(b, 300, DateTime.now().subtract(const Duration(seconds: 2))),
    );
    expect(session.weakSignal, true);
    expect(session.arrived, false);
    expect(session.progress, 0);
    session.accept(
      LocationFix(b, 5, DateTime.now().subtract(const Duration(minutes: 2))),
    );
    expect(session.progress, 0);
    session.checkSignal(DateTime.now().add(const Duration(minutes: 2)));
    expect(session.weakSignal, true);
  });
  test('arrival requires near endpoint and precise fix', () async {
    await session.start();
    session.accept(
      LocationFix(
        const LatLng(55.762, 37.62),
        5,
        DateTime.now().subtract(const Duration(seconds: 1)),
      ),
    );
    expect(session.arrived, false);
    expect(session.offRoute, true);
  });
  test('arrival at real endpoint completes and cancels GPS', () async {
    await session.start();
    session.accept(LocationFix(b, 8, DateTime.now()));
    expect(session.arrived, true);
    expect(session.remaining, lessThan(1));
    expect(session.active, false);
    expect(location.controller.hasListener, false);
  });
  test('nearby place speaks once and can be skipped manually', () async {
    await session.start();
    session.accept(
      LocationFix(
        cafe.point,
        5,
        DateTime.now().subtract(const Duration(seconds: 2)),
      ),
    );
    expect(session.cue, contains('Кофейня'));
    final version = session.cueVersion;
    session.accept(LocationFix(cafe.point, 5, DateTime.now()));
    expect(session.cueVersion, version);
    session.skipStop();
    expect(session.upcoming, isNull);
  });
  test('out of order fixes ignored', () async {
    await session.start();
    final now = DateTime.now();
    session.accept(LocationFix(const LatLng(55.76, 37.605), 5, now));
    session.accept(LocationFix(b, 5, now.subtract(const Duration(seconds: 1))));
    expect(session.fraction, closeTo(.25, .01));
    expect(session.arrived, false);
  });
  test('late permission response cannot restart a paused walk', () async {
    final pending = Completer<void>();
    final delayed = NavigationSession(
      route: const WalkRoute([a, b], 1250, 1000),
      from: 'А',
      to: 'Б',
      stops: [],
      location: _DelayedLocation(pending),
    );
    final start = delayed.start();
    delayed.pause();
    pending.complete();
    await start;
    expect(delayed.active, false);
    delayed.dispose();
  });
  test(
    'overlapping return path uses recent progress instead of first segment',
    () {
      const path = [
        LatLng(55.76, 37.60),
        LatLng(55.76, 37.61),
        LatLng(55.761, 37.61),
        LatLng(55.76, 37.61),
        LatLng(55.76, 37.62),
      ];
      final first = locateOnPath(path[1], path);
      final returning = locateOnPath(
        path[1],
        path,
        nearAlong: first.alongMeters + 210,
        minAlong: first.alongMeters + 100,
        maxAlong: first.alongMeters + 350,
      );
      expect(returning.offsetMeters, lessThan(1));
      expect(returning.alongMeters, greaterThan(first.alongMeters + 200));
    },
  );
  test(
    'closed walking path has nonzero length and is not complete at start',
    () async {
      final loop = NavigationSession(
        route: const WalkRoute([a, b, LatLng(55.762, 37.62), a], 3000, 2400),
        from: 'А',
        to: 'А',
        stops: [],
        location: location,
      );
      expect(loop.pathLength, greaterThan(2500));
      await loop.start();
      loop.accept(LocationFix(a, 5, DateTime.now()));
      expect(loop.arrived, false);
      loop.dispose();
    },
  );
  test(
    'narration gives factual readable place advice, strips import metadata',
    () {
      const park = Place(
        id: 'dubki',
        name: 'Парк Дубки',
        category: 'park',
        point: a,
        summary: 'Небольшая дубрава с прудами и прогулочными дорожками.',
      );
      expect(GuideNarration.place(park), contains('прудами'));
      expect(GuideNarration.place(park), isNot(contains('1910')));
      const imported = Place(
        id: 'x',
        name: 'Сквер',
        category: 'park',
        point: a,
        summary: 'Зелёная территория из открытого каталога OpenStreetMap.',
      );
      expect(GuideNarration.place(imported), isNot(contains('OpenStreetMap')));
      expect(GuideNarration.place(cafe), contains('меню'));
      expect(GuideNarration.place(cafe), isNot(contains('десерт')));
    },
  );
  test('speech chunks preserve text and API limit', () {
    final input = List.filled(
      90,
      'Загляните в парк. Посмотрите на пруд.',
    ).join('\n\n');
    final parts = speechParts(input);
    expect(parts.length, greaterThan(1));
    expect(parts.every((p) => p.length <= 1200), true);
    String clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
    expect(clean(parts.join(' ')), clean(input));
  });
  test('walking API requests and preserves Russian maneuver data', () async {
    final r = RoutingService(
      client: MockClient((request) async {
        expect(request.url.queryParameters['steps'], 'true');
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 1000,
                'duration': 900,
                'geometry': {
                  'coordinates': [
                    [37.60, 55.76],
                    [37.62, 55.76],
                  ],
                },
                'legs': [
                  {
                    'steps': [
                      {
                        'name': 'Тихая улица',
                        'maneuver': {
                          'type': 'turn',
                          'modifier': 'left',
                          'location': [37.61, 55.76],
                        },
                      },
                    ],
                  },
                ],
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final route = await r.route([a, b]);
    expect(route.steps.single.instruction, 'Поверните налево · Тихая улица');
    r.dispose();
  });
}

class _DelayedLocation implements WalkLocation {
  _DelayedLocation(this.pending);
  final Completer<void> pending;
  @override
  Future<void> prepare() => pending.future;
  @override
  Stream<LocationFix> get fixes => const Stream.empty();
}
