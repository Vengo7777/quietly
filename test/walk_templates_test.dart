import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quiet_route/app_state.dart';
import 'package:quiet_route/models/place.dart';
import 'package:quiet_route/services/routing.dart';
import 'package:quiet_route/services/walk_templates.dart';

import 'app_state_test.dart' show mockState, routeResponse;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  const baseline = WalkRoute(
    [LatLng(55.76, 37.60), LatLng(55.76, 37.62)],
    1250,
    900,
  );
  final candidates = [
    const Place(
      id: 'c1',
      name: 'Кофе 1',
      category: 'cafe',
      point: LatLng(55.76, 37.604),
    ),
    const Place(
      id: 'c2',
      name: 'Кофе 2',
      category: 'cafe',
      point: LatLng(55.76, 37.608),
    ),
    const Place(
      id: 'c3',
      name: 'Кофе 3',
      category: 'cafe',
      point: LatLng(55.76, 37.612),
    ),
    const Place(
      id: 'bad',
      name: 'Шумная кофейня',
      category: 'cafe',
      point: LatLng(55.76, 37.61),
      evidence: 'review_mixed',
    ),
    const Place(
      id: 'p',
      name: 'Парк',
      category: 'park',
      point: LatLng(55.761, 37.601),
    ),
    const Place(
      id: 'w',
      name: 'У реки',
      category: 'embankment',
      point: LatLng(55.759, 37.619),
    ),
  ];
  final positions = {
    for (final p in candidates) p.id: locateOnPath(p.point, baseline.points),
  };
  test('coffee preference produces alternatives with exactly one cafe, never all cafes', () {
    final drafts = templateDrafts(
      candidates: candidates,
      interests: {'cafe'},
      baseline: baseline,
      positions: positions,
    );
    expect(drafts.length, 3);
    expect(
      drafts.every((d) => d.length == 1 && d.single.category == 'cafe'),
      true,
    );
    expect(drafts.expand((d) => d).any((p) => p.id == 'bad'), false);
    expect(drafts.map((d) => d.single.id).toSet().length, 3);
  });
  test('mixed interests include only requested types, one each and no duplicate points', () {
    final drafts = templateDrafts(
      candidates: candidates,
      interests: {'cafe', 'green', 'water'},
      baseline: baseline,
      positions: positions,
    );
    expect(drafts, isNotEmpty);
    for (final d in drafts) {
      expect(d.where((p) => p.category == 'cafe').length, 1);
      expect(d.where((p) => p.category == 'park').length, 1);
      expect(d.where((p) => p.category == 'embankment').length, 1);
      expect(d.map((p) => p.id).toSet().length, d.length);
    }
  });
  test('no invented stops when no matching interest, and empty preferences give no drafts', () {
    expect(
      templateDrafts(
        candidates: candidates,
        interests: {'gallery'},
        baseline: baseline,
        positions: positions,
      ),
      isEmpty,
    );
    expect(
      templateDrafts(
        candidates: candidates,
        interests: {},
        baseline: baseline,
        positions: positions,
      ),
      isEmpty,
    );
  });
  test('suggestions do not change manual walk; apply replaces stops with one cafe and uses checked route', () async {
    final s = mockState();
    await s.load();
    await s.buildRoute();
    s.interests
      ..clear()
      ..add('cafe');
    final before = s.walk;
    await s.suggestWalks();
    expect(s.templates, isNotEmpty);
    expect(s.stops, isEmpty);
    expect(s.walk, same(before));
    final t = s.templates.first;
    expect(t.places.where((p) => p.category == 'cafe').length, 1);
    expect(t.route.distanceMeters, lessThanOrEqualTo(s.targetKm! * 1000 + 50));
    expect(s.applyTemplate(t), true);
    expect(s.itinerary.single.id, t.places.single.id);
    expect(s.walk, same(t.route));
    s.endpoints(
      end: s.stations.firstWhere((p) => p.id != s.to.id && p.id != s.from.id),
    );
    expect(s.applyTemplate(t), false);
    s.dispose();
  });
  test(
    'actual long street diversions are rejected despite nearby map points',
    () async {
      final s = AppState(
        routing: RoutingService(
          client: MockClient((request) async {
            final response = routeResponse(request);
            final j = jsonDecode(response.body);
            if (request.url.path.split('/').last.split(';').length > 2) {
              j['routes'][0]['distance'] += 8000;
            }
            return http.Response(jsonEncode(j), 200);
          }),
        ),
      );
      await s.load();
      await s.buildRoute();
      s.interests
        ..clear()
        ..add('cafe');
      await s.suggestWalks();
      expect(s.templates, isEmpty);
      expect(s.templateError, contains('длиннее'));
      expect(s.stops, isEmpty);
      s.dispose();
    },
  );
  test(
    'late suggestion responses discarded after changing preferences',
    () async {
      final pending = Completer<http.Response>();
      var block = false;
      final s = AppState(
        routing: RoutingService(
          client: MockClient((request) async {
            if (block) return pending.future;
            return routeResponse(request);
          }),
        ),
      );
      await s.load();
      await s.buildRoute();
      s.interests
        ..clear()
        ..add('cafe');
      block = true;
      final job = s.suggestWalks();
      expect(s.suggesting, true);
      s.toggleInterest('water');
      pending.complete(http.Response('{"code":"NoRoute"}', 200));
      await job;
      expect(s.templates, isEmpty);
      expect(s.suggesting, false);
      expect(s.templateError, isNull);
      s.dispose();
    },
  );
  test('preferences persist independently of manually chosen places', () async {
    final s = mockState();
    await s.load();
    s.toggleInterest('water');
    await Future<void>.delayed(Duration.zero);
    final restored = mockState();
    await restored.load();
    expect(restored.interests, contains('water'));
    expect(restored.stops, isEmpty);
    s.dispose();
    restored.dispose();
  });
}
