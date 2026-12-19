import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:quiet_route/models/place.dart';
import 'package:quiet_route/services/map_clusters.dart';

Place point(String id, double lat, double lon) =>
    Place(id: id, name: id, category: 'park', point: LatLng(lat, lon));
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('every database place appears once at every zoom', () async {
    final json = jsonDecode(
      await rootBundle.loadString('assets/data/places.json'),
    );
    final places = (json['places'] as List)
        .map((p) => Place.fromJson(p))
        .toList();
    for (final zoom in [8.0, 10.0, 13.0, 16.0, 18.0]) {
      final items = clusterPlaces(
        places,
        zoom,
      ).expand((c) => c.places).toList();
      expect(items.length, places.length);
      expect(items.map((p) => p.id).toSet().length, places.length);
      expect(items.map((p) => p.id).toSet(), places.map((p) => p.id).toSet());
    }
  });
  test('nearby venues split when zoom increases', () {
    final places = [point('a', 55.76, 37.64), point('b', 55.7608, 37.6415)];
    expect(clusterPlaces(places, 10).length, 1);
    expect(clusterPlaces(places, 18).length, 2);
  });
  test('grouping is independent of database ordering', () {
    final places = [
      point('a', 55.76, 37.64),
      point('b', 55.7601, 37.6401),
      point('c', 55.9, 37.4),
    ];
    expect(
      clusterPlaces(places, 14).map((c) => c.key),
      clusterPlaces(places.reversed.toList(), 14).map((c) => c.key),
    );
  });
  test(
    'coincident places remain a group and original positions are preserved',
    () {
      final places = [point('a', 55.76, 37.64), point('b', 55.76, 37.64)];
      final c = clusterPlaces(places, 18).single;
      expect(c.places.length, 2);
      expect(c.center, places.first.point);
      expect(c.places.first.point, const LatLng(55.76, 37.64));
    },
  );
  test('empty data produces no markers', () {
    expect(clusterPlaces([], 12), isEmpty);
  });
  test('a chain of neighbours does not merge distant endpoints', () {
    final places = [
      point('a', 55.76, 37.6400),
      point('b', 55.76, 37.64064),
      point('c', 55.76, 37.64128),
    ];
    final groups = clusterPlaces(places, 16);
    expect(groups.length, 2);
    expect(groups.map((g) => g.places.length).toList(), [2, 1]);
  });
}
