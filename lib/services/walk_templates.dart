import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/place.dart';
import 'routing.dart';

const walkInterests = {
  'cafe': 'Кофейня',
  'green': 'Парки и сады',
  'water': 'У воды',
  'gallery': 'Искусство',
};

bool matchesInterest(Place place, String interest) => switch (interest) {
  'green' => ['park', 'garden'].contains(place.category),
  'water' => ['water', 'embankment'].contains(place.category),
  _ => place.category == interest,
};

class WalkTemplate {
  const WalkTemplate({
    required this.title,
    required this.places,
    required this.route,
    required this.interests,
    required this.missing,
    required this.baseline,
  });
  final String title;
  final List<Place> places;
  final WalkRoute route;
  final Set<String> interests, missing;
  final WalkRoute baseline;
  double get extraMeters =>
      math.max(0, route.distanceMeters - baseline.distanceMeters);
}

/// Drafts only use the selected corridor. No more than one stop per interest.
/// Walking distance and feasibility are checked separately by the routing service.
List<List<Place>> templateDrafts({
  required List<Place> candidates,
  required Set<String> interests,
  required WalkRoute baseline,
  required Map<String, PathPosition> positions,
}) {
  if (interests.isEmpty) return [];
  final pathLength = baseline.points.length < 2
      ? 0.0
      : positions.values.fold<double>(0, (a, b) => math.max(a, b.alongMeters));
  final pools = <String, List<Place>>{};
  for (final interest in walkInterests.keys.where(interests.contains)) {
    final pool = candidates
        .where(
          (p) => matchesInterest(p, interest) && p.evidence != 'review_mixed',
        )
        .toList();
    double score(Place p) {
      final position = positions[p.id]!;
      // Small diversions matter more than being exactly in the middle.
      return position.offsetMeters * 2 +
          (position.alongMeters - pathLength * .5).abs() * .08 -
          (p.hasReview ? 100 : 0) -
          (p.coordinateStatus == 'editorial_approximate' ? 0 : 35);
    }

    pool.sort((a, b) {
      final d = score(a).compareTo(score(b));
      return d == 0 ? a.id.compareTo(b.id) : d;
    });
    pools[interest] = pool.take(8).toList();
  }
  final drafts = <List<Place>>[];
  final signatures = <String>{};
  for (var variant = 0; variant < 3; variant++) {
    final chosen = <Place>[];
    for (final interest in pools.keys) {
      final pool = pools[interest]!;
      if (pool.isEmpty) continue;
      final offset = variant % pool.length;
      final rotated = [...pool.skip(offset), ...pool.take(offset)];
      final options = rotated.where(
        (p) => !chosen.any(
          (q) =>
              q.id == p.id ||
              const Distance().as(LengthUnit.Meter, p.point, q.point) < 120,
        ),
      );
      if (options.isNotEmpty) chosen.add(options.first);
    }
    if (chosen.isEmpty) continue;
    chosen.sort(
      (a, b) =>
          positions[a.id]!.alongMeters.compareTo(positions[b.id]!.alongMeters),
    );
    final signature = (chosen.map((p) => p.id).toList()..sort()).join('|');
    if (signatures.add(signature)) drafts.add(chosen);
  }
  return drafts;
}

List<LatLng> walkingWaypoints(LatLng from, LatLng to, List<Place> stops) {
  final result = <LatLng>[from];
  for (final place in stops) {
    final points = place.routeWaypoints.isEmpty
        ? [place.point]
        : place.routeWaypoints;
    final forward =
        const Distance().as(LengthUnit.Meter, result.last, points.first) +
        const Distance().as(LengthUnit.Meter, points.last, to);
    final backward =
        const Distance().as(LengthUnit.Meter, result.last, points.last) +
        const Distance().as(LengthUnit.Meter, points.first, to);
    result.addAll(backward < forward ? points.reversed : points);
  }
  result.add(to);
  return result;
}
