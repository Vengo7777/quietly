import 'package:latlong2/latlong.dart';

class Place {
  const Place({
    required this.id,
    required this.name,
    required this.category,
    required this.point,
    this.address = '',
    this.summary = '',
    this.evidence = 'candidate',
    this.quietEvidence = '',
    this.guide = '',
    this.guideFacts = '',
    this.sources = const [],
    this.checkedAt = '',
    this.reviewSampleCount = 0,
    this.coordinateStatus = 'editorial_approximate',
    this.line = '',
    this.waterfront = false,
    this.routeEligible = true,
    this.routeWaypoints = const [],
  });
  final String id,
      name,
      category,
      address,
      summary,
      evidence,
      quietEvidence,
      guide,
      guideFacts,
      checkedAt;
  final String coordinateStatus, line;
  final bool waterfront, routeEligible;
  final List<LatLng> routeWaypoints;
  final LatLng point;
  final List<String> sources;
  final int reviewSampleCount;
  bool get hasReview => evidence == 'review_signal';
  bool get isSourced =>
      evidence == 'review_signal' ||
      evidence == 'editorial' ||
      evidence == 'directory';
  String get categoryLabel =>
      const {
        'garden': 'Сады',
        'park': 'Парки и скверы',
        'cafe': 'Кофе и чай',
        'library': 'Читальни',
        'water': 'У воды',
        'metro': 'Метро',
        'gallery': 'Галереи и музеи',
        'embankment': 'Набережные',
      }[category] ??
      category;
  String get evidenceLabel => hasReview
      ? 'Упоминают тишину в отзывах'
      : evidence == 'review_mixed'
      ? 'Отзывы о тишине расходятся'
      : evidence == 'directory'
      ? 'Адрес из источника • тишина не проверена'
      : evidence == 'editorial'
      ? 'Из редакционной подборки'
      : 'Кандидат • тишина не проверена';
  factory Place.fromJson(Map<String, dynamic> j) => Place(
    id: j['id'] as String,
    name: j['name'] as String,
    category: j['category'] as String,
    point: LatLng((j['lat'] as num).toDouble(), (j['lon'] as num).toDouble()),
    address: j['address'] as String? ?? '',
    summary: j['summary'] as String? ?? '',
    evidence: j['evidence_status'] as String? ?? 'candidate',
    quietEvidence: j['quiet_evidence'] as String? ?? '',
    guide: j['guide_text'] as String? ?? '',
    guideFacts: j['guide_facts'] as String? ?? '',
    checkedAt: j['checked_at'] as String? ?? '',
    reviewSampleCount: j['review_sample_count'] as int? ?? 0,
    coordinateStatus:
        j['coordinate_status'] as String? ?? 'editorial_approximate',
    line: j['line'] as String? ?? '',
    waterfront: j['waterfront'] as bool? ?? false,
    routeEligible: j['route_eligible'] as bool? ?? true,
    routeWaypoints: (j['route_waypoints'] as List? ?? [])
        .map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
        .toList(),
    sources: (j['sources'] as List? ?? [])
        .map((s) => s['url'] as String)
        .toSet()
        .toList(),
  );
}

// Loading placeholders; replaced with sourced station records by AppState.load().
const initialStations = [
  Place(
    id: 'metro-chistye',
    name: 'Чистые пруды',
    category: 'metro',
    point: LatLng(55.7658, 37.6389),
  ),
  Place(
    id: 'metro-kitay',
    name: 'Китай-город',
    category: 'metro',
    point: LatLng(55.7565, 37.6339),
  ),
  Place(
    id: 'metro-pushkin',
    name: 'Пушкинская',
    category: 'metro',
    point: LatLng(55.7650, 37.6048),
  ),
  Place(
    id: 'metro-trubnaya',
    name: 'Трубная',
    category: 'metro',
    point: LatLng(55.7676, 37.6215),
  ),
];
