import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quiet_route/app_state.dart';
import 'package:quiet_route/services/routing.dart';

http.Response routeResponse(http.Request req) {
  final coords = req.url.path
      .split('/')
      .last
      .split(';')
      .map((p) => p.split(',').map(double.parse).toList())
      .toList();
  double meters = 0;
  for (var i = 1; i < coords.length; i++) {
    meters += const Distance().as(
      LengthUnit.Meter,
      LatLng(coords[i - 1][1], coords[i - 1][0]),
      LatLng(coords[i][1], coords[i][0]),
    );
  }
  return http.Response(
    jsonEncode({
      'code': 'Ok',
      'routes': [
        {
          'distance': meters,
          'duration': meters / .8,
          'geometry': {'coordinates': coords},
        },
      ],
    }),
    200,
  );
}

AppState mockState([List<Uri>? urls]) => AppState(
  routing: RoutingService(
    client: MockClient((req) async {
      urls?.add(req.url);
      return routeResponse(req);
    }),
  ),
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('inventory and saved favourites and stops restored', () async {
    SharedPreferences.setMockInitialValues({
      'favorites': ['msk-001', 'deleted'],
      'stops': ['msk-049'],
      'from': 'metro-1.143',
      'to': 'metro-6.50',
    });
    final s = mockState();
    await s.load();
    expect(s.loaded, true);
    expect(s.places.length, s.databaseMeta['total_places']);
    expect(s.places.length, greaterThan(1000));
    expect(s.stations.length, 240);
    expect(s.favorites, {'msk-001'});
    expect(s.itinerary.single.id, 'msk-049');
    s.dispose();
  });
  test(
    'legacy stops without saved endpoints never leak into a new route',
    () async {
      SharedPreferences.setMockInitialValues({
        'stops': ['msk-049'],
        'favorites': ['msk-001'],
      });
      final s = mockState();
      await s.load();
      await s.buildRoute();
      expect(s.stops, isEmpty);
      expect(s.itinerary, isEmpty);
      expect(s.favorites, {'msk-001'});
      s.dispose();
    },
  );
  test('all recommendations use cached shortest route and radius never changes selected geometry', () async {
    final urls = <Uri>[];
    final s = mockState(urls);
    await s.load();
    expect(s.recommendations, isEmpty);
    await s.buildRoute();
    expect(urls.length, 1);
    expect(s.itinerary, isEmpty);
    expect(s.recommendations.length, greaterThan(8));
    final walk = s.walk;
    s.preferences(meters: 500);
    final small = s.recommendations.map((p) => p.id).toSet();
    s.preferences(meters: 1500);
    expect(s.recommendations.map((p) => p.id).toSet().containsAll(small), true);
    expect(s.walk, same(walk));
    expect(urls.length, 1);
    expect(
      s.recommendations.every(
        (p) => distanceToPath(p.point, s.direct!.points) <= 1500,
      ),
      true,
    );
    s.preferences(reviews: true);
    expect(s.recommendations.every((p) => p.hasReview), true);
    s.dispose();
  });
  test('no invented route if provider fails', () async {
    final s = AppState(
      routing: RoutingService(
        client: MockClient((_) async => http.Response('unavailable', 503)),
      ),
    );
    await s.load();
    await s.buildRoute();
    expect(s.walk, isNull);
    expect(s.direct, isNull);
    expect(s.routeError, isNotNull);
    expect(s.confirmRoute(), false);
    s.dispose();
  });
  test(
    'manual selection enters route and guide; baseline requested only once',
    () async {
      final urls = <Uri>[];
      final s = mockState(urls);
      await s.load();
      await s.buildRoute();
      final p = s.recommendations.firstWhere((p) => p.routeWaypoints.isEmpty);
      expect(s.stops, isEmpty);
      s.toggleStop(p);
      expect(s.walk, isNull);
      expect(s.confirmRoute(), false);
      await s.buildRoute();
      expect(urls.length, 2);
      expect(s.itinerary.single.id, p.id);
      expect(s.guideText, contains(p.name));
      expect(urls.last.path.split('/').last.split(';').length, 3);
      expect(s.confirmRoute(), true);
      s.toggleStop(p);
      expect(s.routeConfirmed, false);
      s.dispose();
    },
  );
  test('endpoint change discards pending response and old choices', () async {
    final waiting = Completer<http.Response>();
    http.Request? request;
    final s = AppState(
      routing: RoutingService(
        client: MockClient((r) {
          request = r;
          return waiting.future;
        }),
      ),
    );
    await s.load();
    s.toggleStop(s.places.first);
    final pending = s.buildRoute();
    await Future<void>.delayed(Duration.zero);
    s.swap();
    waiting.complete(routeResponse(request!));
    await pending;
    expect(s.walk, isNull);
    expect(s.direct, isNull);
    expect(s.stops, isEmpty);
    expect(s.building, false);
    s.dispose();
  });
  test('more than five stops remain selectable and persistent', () async {
    final s = mockState();
    await s.load();
    for (final p in s.places.take(9)) {
      expect(s.toggleStop(p), true);
    }
    await Future<void>.delayed(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('stops')!.length, 9);
    s.dispose();
  });
  test(
    'short mode ignores chosen stops and switching back restores them',
    () async {
      final urls = <Uri>[];
      final s = mockState(urls);
      await s.load();
      await s.buildRoute();
      s.toggleStop(s.recommendations.first);
      await s.buildRoute();
      expect(s.itinerary.length, 1);
      s.preferences(quiet: false);
      await s.buildRoute();
      expect(s.walk, same(s.direct));
      expect(s.itinerary, isEmpty);
      expect(s.stops.length, 1);
      expect(urls.length, 2);
      s.preferences(quiet: true);
      await s.buildRoute();
      expect(s.itinerary.length, 1);
      expect(urls.length, 3);
      s.dispose();
    },
  );
  test(
    'rapid choices are debounced and real distance changes automatically',
    () async {
      final urls = <Uri>[];
      final s = mockState(urls);
      await s.load();
      await s.buildRoute();
      final initial = s.walk!.distanceMeters;
      for (final p in s.recommendations.take(3)) {
        s.toggleStop(p);
      }
      expect(s.building, true);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(urls.length, 2);
      expect(s.building, false);
      expect(s.walk!.distanceMeters, greaterThan(initial));
      expect(s.itinerary.length, 3);
      s.dispose();
    },
  );
  test('failed recalculation keeps choices and cached baseline but prevents confirmation', () async {
    var calls = 0;
    var fail = true;
    final s = AppState(
      routing: RoutingService(
        client: MockClient((r) async {
          calls++;
          return calls > 1 && fail
              ? http.Response('error', 503)
              : routeResponse(r);
        }),
      ),
    );
    await s.load();
    await s.buildRoute();
    s.toggleStop(s.recommendations.first);
    await s.buildRoute();
    expect(s.direct, isNotNull);
    expect(s.walk, isNull);
    expect(s.stops.length, 1);
    expect(s.confirmRoute(), false);
    fail = false;
    await s.buildRoute();
    expect(calls, 3);
    expect(s.confirmRoute(), true);
    s.dispose();
  });
  test('geometry measurements follow the actual polyline', () {
    expect(
      segmentDistance(
        const LatLng(0, 2),
        const LatLng(0, 0),
        const LatLng(0, 1),
      ),
      closeTo(111195, 1),
    );
    final path = [const LatLng(0, 0), const LatLng(1, 0), const LatLng(1, 1)];
    final position = locateOnPath(const LatLng(1, .5), path);
    expect(position.offsetMeters, closeTo(0, .01));
    expect(position.alongMeters, greaterThan(111000));
  });
  test(
    'large waypoint lists are chunked without losing intermediate stops',
    () async {
      final requests = <Uri>[];
      final routing = RoutingService(
        client: MockClient((r) async {
          requests.add(r.url);
          return routeResponse(r);
        }),
      );
      final points = List.generate(80, (i) => LatLng(55.75, 37.60 + i * .0001));
      final route = await routing.route(points);
      expect(requests.length, 3);
      expect(route.points, points);
      expect(
        requests.every((u) => u.path.split('/').last.split(';').length <= 36),
        true,
      );
      routing.dispose();
    },
  );
}
