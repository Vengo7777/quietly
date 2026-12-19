import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quiet_route/app_state.dart';
import 'package:quiet_route/services/routing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('departure stays a metro station and a place cannot become start by swapping', () async {
    final s = AppState();
    await s.load();
    final original = s.from;
    s.endpoints(start: s.places.first);
    expect(s.from.id, original.id);
    s.endpoints(end: s.places.first);
    expect(s.canSwap, false);
    s.swap();
    expect(s.from.id, original.id);
    final station = s.stations.firstWhere((p) => p.name == 'Сокол');
    s.endpoints(start: station);
    expect(s.from.id, station.id);
    s.dispose();
  });

  test(
    'a manually selected embankment sends its whole section to route and guide',
    () async {
      final urls = <Uri>[];
      final s = AppState(
        routing: RoutingService(
          client: MockClient((req) async {
            urls.add(req.url);
            final coords = req.url.path
                .split('/')
                .last
                .split(';')
                .map((p) => p.split(',').map(double.parse).toList())
                .toList();
            return http.Response(
              jsonEncode({
                'code': 'Ok',
                'routes': [
                  {
                    'distance': 1800,
                    'duration': 1400,
                    'geometry': {'coordinates': coords},
                  },
                ],
              }),
              200,
            );
          }),
        ),
      );
      await s.load();
      s.endpoints(
        start: s.stations.firstWhere((p) => p.name == 'Спортивная'),
        end: s.stations.firstWhere(
          (p) => p.name == 'Воробьевы горы' || p.name == 'Воробьёвы горы',
        ),
      );
      s.preferences(meters: 2000);
      await s.buildRoute();
      expect(s.stops, isEmpty);
      final river = s.recommendations.firstWhere(
        (p) => p.category == 'embankment',
      );
      s.toggleStop(river);
      await s.buildRoute();
      expect(urls.length, 2);
      final requested = urls.last.path.split('/').last.split(';');
      for (final p in river.routeWaypoints) {
        expect(requested, contains('${p.longitude},${p.latitude}'));
      }
      expect(s.guideText, contains(river.name));
      s.dispose();
    },
  );

  test('expanded places retain provenance and excluded chains never enter the asset', () async {
    final data = jsonDecode(
      await rootBundle.loadString('assets/data/places.json'),
    );
    final records = data['places'] as List;
    final added = records.where((p) => !(p['id'] as String).startsWith('msk-'));
    expect(added.length, greaterThan(130));
    for (final p in added) {
      expect(p['address'], isNotEmpty);
      expect(p['sources'], isNotEmpty);
      expect(p['coordinate_status'], isNot('editorial_approximate'));
      expect(p['checked_at'], '2026-12-18');
    }
    expect(
      records.any(
        (p) => RegExp(
          'drinkit|дринкит|french coffee|френч кофе|cofix|кофикс',
          caseSensitive: false,
        ).hasMatch(p['name']),
      ),
      false,
    );
    expect(
      records.where((p) => p['brand'] == 'Surf Coffee').length,
      greaterThan(70),
    );
    final mixed = records.singleWhere(
      (p) => p['name'] == 'Surf Coffee × Botanica',
    );
    expect(mixed['evidence_status'], 'review_mixed');
    expect(mixed['route_eligible'], false);
    expect(records.any((p) => p['name'] == 'Новая Третьяковка'), true);
  });
}
