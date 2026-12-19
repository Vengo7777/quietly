import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/place.dart';

class PlaceCluster {
  const PlaceCluster(this.places);
  final List<Place> places;
  LatLng get center => LatLng(
    places.fold<double>(0, (a, p) => a + p.point.latitude) / places.length,
    places.fold<double>(0, (a, p) => a + p.point.longitude) / places.length,
  );
  String get key => places.map((p) => p.id).join('-');
}

/// Neighbouring pixel cells are checked so markers on cell edges also merge.
/// Groups use fixed anchors to avoid chain-merging an entire city.
/// Stored coordinates remain untouched. Only the displayed cluster is centred.
List<PlaceCluster> clusterPlaces(
  List<Place> places,
  double zoom, {
  double radius = 44,
}) {
  final sorted = [...places]..sort((a, b) => a.id.compareTo(b.id));
  final size = 256 * math.pow(2, zoom);
  final points = sorted.map((p) {
    final lat = p.point.latitude.clamp(-85.0, 85.0) * math.pi / 180;
    return math.Point<double>(
      (p.point.longitude + 180) / 360 * size,
      (1 - math.log(math.tan(lat) + 1 / math.cos(lat)) / math.pi) / 2 * size,
    );
  }).toList();
  final cells = <String, List<int>>{};
  final groups = <List<Place>>[];
  final anchors = <math.Point<double>>[];
  for (var i = 0; i < points.length; i++) {
    final p = points[i];
    final x = (p.x / radius).floor(), y = (p.y / radius).floor();
    int? nearest;
    var best = radius;
    for (var dx = -1; dx <= 1; dx++) {
      for (var dy = -1; dy <= 1; dy++) {
        for (final group in cells['${x + dx}:${y + dy}'] ?? <int>[]) {
          final distance = p.distanceTo(anchors[group]);
          if (distance <= best) {
            best = distance;
            nearest = group;
          }
        }
      }
    }
    if (nearest != null) {
      groups[nearest].add(sorted[i]);
    } else {
      final group = groups.length;
      groups.add([sorted[i]]);
      anchors.add(p);
      (cells['$x:$y'] ??= <int>[]).add(group);
    }
  }
  return groups.map(PlaceCluster.new).toList();
}
