import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class WalkRoute {
  const WalkRoute(
    this.points,
    this.distanceMeters,
    this.durationSeconds, {
    this.steps = const [],
  });
  final List<WalkStep> steps;
  final List<LatLng> points;
  final double distanceMeters, durationSeconds;
}

class WalkStep {
  const WalkStep(this.point, this.type, this.modifier, this.street);
  final LatLng point;
  final String type, modifier, street;
  String get instruction {
    final action = type == 'arrive'
        ? 'Вы у конца этого участка'
        : type == 'depart'
        ? 'Идите по отмеченному пути'
        : switch (modifier) {
            'left' || 'sharp left' => 'Поверните налево',
            'slight left' => 'Держитесь левее',
            'right' || 'sharp right' => 'Поверните направо',
            'slight right' => 'Держитесь правее',
            'uturn' => 'Развернитесь',
            _ => 'Продолжайте прямо',
          };
    return street.isEmpty || type == 'arrive' ? action : '$action · $street';
  }
}

class RoutingService {
  RoutingService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  Future<WalkRoute> route(List<LatLng> points) async {
    if (points.length < 2) throw const FormatException('Нужны две точки');
    final geometry = <LatLng>[];
    final steps = <WalkStep>[];
    double distance = 0, duration = 0;
    // Keep requests within public OSRM limits; join consecutive chunks at the same waypoint.
    for (var start = 0; start < points.length - 1; start += 35) {
      final end = math.min(start + 36, points.length);
      final part = await _request(points.sublist(start, end));
      geometry.addAll(geometry.isEmpty ? part.points : part.points.skip(1));
      steps.addAll(part.steps);
      distance += part.distanceMeters;
      duration += part.durationSeconds;
    }
    return WalkRoute(geometry, distance, duration, steps: steps);
  }

  Future<WalkRoute> _request(List<LatLng> points) async {
    final coords = points.map((p) => '${p.longitude},${p.latitude}').join(';');
    final uri = Uri.parse(
      'https://routing.openstreetmap.de/routed-foot/route/v1/foot/$coords?overview=full&geometries=geojson&steps=true',
    );
    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 18));
    if (response.statusCode != 200) {
      throw const FormatException('Маршрутизатор недоступен');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['code'] != 'Ok' || (data['routes'] as List?)?.isNotEmpty != true) {
      throw const FormatException('Пешеходный путь не найден');
    }
    final r = data['routes'][0];
    final geometry = (r['geometry']['coordinates'] as List)
        .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
        .toList();
    if (geometry.length < 2) throw const FormatException('Нет геометрии пути');
    return WalkRoute(
      geometry,
      (r['distance'] as num).toDouble(),
      (r['duration'] as num).toDouble(),
      steps: [
        for (final leg in (r['legs'] as List? ?? []))
          for (final step in (leg['steps'] as List? ?? []))
            if (step['maneuver']?['location'] is List)
              WalkStep(
                LatLng(
                  (step['maneuver']['location'][1] as num).toDouble(),
                  (step['maneuver']['location'][0] as num).toDouble(),
                ),
                step['maneuver']['type'] as String? ?? '',
                step['maneuver']['modifier'] as String? ?? '',
                step['name'] as String? ?? '',
              ),
      ],
    );
  }

  void dispose() => _client.close();
}

double segmentDistance(LatLng p, LatLng a, LatLng b) {
  final k = math.cos((a.latitude + b.latitude) / 2 * math.pi / 180);
  final x = (p.longitude - a.longitude) * k, y = p.latitude - a.latitude;
  final dx = (b.longitude - a.longitude) * k, dy = b.latitude - a.latitude;
  final d = dx * dx + dy * dy;
  final t = d == 0 ? 0.0 : ((x * dx + y * dy) / d).clamp(0.0, 1.0);
  return math.sqrt(math.pow(x - t * dx, 2) + math.pow(y - t * dy, 2)) * 111195;
}

double distanceToPath(LatLng p, List<LatLng> path) {
  var result = double.infinity;
  for (var i = 1; i < path.length; i++) {
    result = math.min(result, segmentDistance(p, path[i - 1], path[i]));
  }
  return result;
}

double positionAlong(LatLng p, LatLng a, LatLng b) {
  final k = math.cos(a.latitude * math.pi / 180);
  final dx = (b.longitude - a.longitude) * k, dy = b.latitude - a.latitude;
  final d = dx * dx + dy * dy;
  return d == 0
      ? 0
      : (((p.longitude - a.longitude) * k * dx +
                    (p.latitude - a.latitude) * dy) /
                d)
            .clamp(0.0, 1.0);
}

class PathPosition {
  const PathPosition(this.offsetMeters, this.alongMeters);
  final double offsetMeters, alongMeters;
}

/// Nearest position along the actual walking polyline, not the A–B chord.
PathPosition locateOnPath(
  LatLng p,
  List<LatLng> path, {
  double? nearAlong,
  double? minAlong,
  double? maxAlong,
}) {
  var offset = double.infinity, along = 0.0, travelled = 0.0;
  for (var i = 1; i < path.length; i++) {
    final a = path[i - 1], b = path[i];
    final k = math.cos((a.latitude + b.latitude) / 2 * math.pi / 180);
    final dx = (b.longitude - a.longitude) * k, dy = b.latitude - a.latitude;
    final x = (p.longitude - a.longitude) * k, y = p.latitude - a.latitude;
    final d = dx * dx + dy * dy;
    final t = d == 0 ? 0.0 : ((x * dx + y * dy) / d).clamp(0.0, 1.0);
    final meters =
        math.sqrt(math.pow(x - t * dx, 2) + math.pow(y - t * dy, 2)) * 111195;
    final length = math.sqrt(d) * 111195;
    final candidate = travelled + t * length;
    final allowed =
        (minAlong == null || candidate >= minAlong) &&
        (maxAlong == null || candidate <= maxAlong);
    final preferContinuity =
        nearAlong != null &&
        (meters - offset).abs() < 3 &&
        (candidate - nearAlong).abs() < (along - nearAlong).abs();
    if (allowed &&
        (meters < offset - (nearAlong == null ? 0 : 3) || preferContinuity)) {
      offset = meters;
      along = candidate;
    }
    travelled += length;
  }
  return PathPosition(offset, along);
}
