import 'services/walk_templates.dart';
import 'services/guide_narration.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/place.dart';
import 'services/routing.dart';

class AppState extends ChangeNotifier {
  AppState({RoutingService? routing}) : routing = routing ?? RoutingService();
  final RoutingService routing;
  List<Place> places = [], stations = [];
  Map<String, dynamic> databaseMeta = {};
  final Set<String> favorites = {}, stops = {};
  Place from = initialStations[0], to = initialStations[1];
  bool loaded = false, building = false, quietMode = true, reviewsOnly = false;
  bool routeConfirmed = false;
  final Set<String> interests = {'green', 'cafe'};
  List<WalkTemplate> templates = [];
  bool suggesting = false;
  String? templateError;
  int _templateRevision = 0;
  double radius = 1000;
  double? targetKm;
  String? loadError, routeError, storageError;
  WalkRoute? walk, direct;
  SharedPreferences? _prefs;
  final Map<String, PathPosition> _positions = {};
  Timer? _debounce;
  Future<void>? _job;
  bool _pending = false, _disposed = false;
  int _revision = 0;
  List<Place> get locations => [...stations, ...places];

  Future<void> load() async {
    loadError = null;
    try {
      final data = jsonDecode(
        await rootBundle.loadString('assets/data/places.json'),
      ) as Map<String, dynamic>;
      places = (data['places'] as List)
          .map((j) => Place.fromJson(j as Map<String, dynamic>))
          .toList();
      databaseMeta = data['meta'] as Map<String, dynamic>;
      final metro = jsonDecode(
        await rootBundle.loadString('assets/data/metro.json'),
      ) as Map<String, dynamic>;
      stations = (metro['stations'] as List)
          .map((j) => Place.fromJson(j as Map<String, dynamic>))
          .toList();
      from = stations.firstWhere((p) => p.name == 'Чистые пруды');
      to = stations.firstWhere((p) => p.name == 'Китай-город');
      try {
        _prefs = await SharedPreferences.getInstance();
        final savedInterests = _prefs!.getStringList('interests');
        if (savedInterests != null) {
          interests
            ..clear()
            ..addAll(savedInterests.where(walkInterests.containsKey));
        }
        final a = _prefs!.getString('from'), b = _prefs!.getString('to');
        from = stations.where((p) => p.id == a).firstOrNull ?? from;
        to = locations.where((p) => p.id == b).firstOrNull ?? to;
        favorites.addAll(
          (_prefs!.getStringList('favorites') ?? []).where(
            (id) => places.any((p) => p.id == id),
          ),
        );
        // Older versions saved stops without A/B. Do not attach them to a different walk.
        if (stations.any((p) => p.id == a) && locations.any((p) => p.id == b)) {
          stops.addAll(
            (_prefs!.getStringList('stops') ?? []).where(
              (id) =>
                  places.any((p) => p.id == id) && id != from.id && id != to.id,
            ),
          );
        }
      } catch (_) {
        storageError = 'Не удалось прочитать сохранённую прогулку.';
      }
      loaded = true;
    } catch (_) {
      loadError = 'Не удалось открыть коллекцию мест.';
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> _save() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final results = await Future.wait([
        _prefs!.setStringList('favorites', favorites.toList()),
        _prefs!.setStringList('stops', stops.toList()),
        _prefs!.setString('from', from.id),
        _prefs!.setString('to', to.id),
        _prefs!.setStringList('interests', interests.toList()),
      ]);
      if (results.any((ok) => !ok)) throw StateError('Storage failed');
      storageError = null;
    } catch (_) {
      storageError =
          'Изменения доступны в сеансе. Сохранить на устройстве не удалось.';
    }
    if (!_disposed) notifyListeners();
  }

  void favorite(Place p) {
    favorites.contains(p.id) ? favorites.remove(p.id) : favorites.add(p.id);
    notifyListeners();
    _save();
  }

  bool toggleStop(Place p) {
    if (p.id == from.id || p.id == to.id || p.category == 'metro') return false;
    quietMode = true;
    stops.contains(p.id) ? stops.remove(p.id) : stops.add(p.id);
    _selectionChanged();
    _save();
    return true;
  }

  void clearStops() {
    stops.clear();
    _selectionChanged();
    _save();
  }

  void endpoints({Place? start, Place? end}) {
    if (start != null && !stations.any((p) => p.id == start.id)) return;
    if ((start == null || start.id == from.id) &&
        (end == null || end.id == to.id)) {
      return;
    }
    from = start ?? from;
    to = end ?? to;
    stops.clear();
    targetKm = null;
    invalidate();
    _save();
  }

  bool get canSwap => to.category == 'metro';
  void swap() {
    if (!canSwap) return;
    final old = from;
    from = to;
    to = old;
    stops.clear();
    targetKm = null;
    invalidate();
    _save();
  }

  // Endpoint changes discard the baseline; choice/filter changes keep it.
  void invalidate() {
    _clearTemplates();
    _revision++;
    _pending = false;
    _debounce?.cancel();
    building = false;
    walk = null;
    direct = null;
    routeError = null;
    routeConfirmed = false;
    _positions.clear();
    notifyListeners();
  }

  void preferences({bool? quiet, bool? reviews, double? meters}) {
    final changedMode = quiet != null && quiet != quietMode;
    quietMode = quiet ?? quietMode;
    reviewsOnly = reviews ?? reviewsOnly;
    final nextRadius = (meters ?? radius).clamp(200, 2000).toDouble();
    if (nextRadius != radius || reviews != null) {
      _clearTemplates();
    }
    radius = nextRadius;
    if (changedMode) {
      _selectionChanged();
    } else {
      notifyListeners();
    }
  }

  double get minimumKm => (direct?.distanceMeters ?? 0) / 1000;
  double get maximumTargetKm => minimumKm + 15;
  void setTargetKm(double km) {
    _clearTemplates();
    targetKm = km.clamp(minimumKm, maximumTargetKm);
    notifyListeners();
  }

  double offsetMeters(Place p) =>
      _positions[p.id]?.offsetMeters ?? double.infinity;
  List<Place> get recommendations {
    if (direct == null) return [];
    final list = places
        .where(
          (p) =>
              p.id != from.id &&
              p.id != to.id &&
              (!reviewsOnly || p.hasReview) &&
              offsetMeters(p) <= radius,
        )
        .toList();
    list.sort((a, b) {
      final d = (_positions[a.id]?.alongMeters ?? 0).compareTo(
        _positions[b.id]?.alongMeters ?? 0,
      );
      return d != 0 ? d : a.id.compareTo(b.id);
    });
    return list;
  }

  List<Place> get chosenPlaces {
    final result = places
        .where((p) => stops.contains(p.id) && p.id != from.id && p.id != to.id)
        .toList();
    result.sort((a, b) {
      final aa =
          _positions[a.id]?.alongMeters ??
          positionAlong(a.point, from.point, to.point);
      final bb =
          _positions[b.id]?.alongMeters ??
          positionAlong(b.point, from.point, to.point);
      return aa.compareTo(bb);
    });
    return result;
  }

  List<Place> get itinerary => quietMode ? chosenPlaces : [];

  void _selectionChanged() {
    _revision++;
    routeConfirmed = false;
    routeError = null;
    walk = null;
    _debounce?.cancel();
    building = direct != null;
    if (direct != null) {
      _debounce = Timer(const Duration(milliseconds: 450), () {
        if (_disposed) return;
        _pending = true;
        _drain();
      });
    }
    notifyListeners();
  }

  Future<void> buildRoute() async {
    if (from.id == to.id) {
      routeError = 'Выберите разные точки начала и конца.';
      notifyListeners();
      return;
    }
    _debounce?.cancel();
    _revision++;
    _pending = true;
    routeConfirmed = false;
    building = true;
    routeError = null;
    notifyListeners();
    await _drain();
  }

  Future<void> _drain() {
    if (_job != null) return _job!;
    final future = _runPending();
    _job = future;
    return future;
  }

  Future<void> _runPending() async {
    try {
      while (_pending && !_disposed) {
        _pending = false;
        await _calculate(_revision);
      }
    } finally {
      _job = null;
      if (!_disposed && !(_debounce?.isActive ?? false)) {
        building = false;
        notifyListeners();
      }
    }
  }

  Future<void> _calculate(int revision) async {
    final start = from, end = to;
    try {
      final shortest = direct ?? await routing.route([start.point, end.point]);
      if (_disposed || revision != _revision) return;
      if (direct == null) {
        direct = shortest;
        _positions.clear();
        for (final p in places) {
          _positions[p.id] = locateOnPath(p.point, shortest.points);
        }
        targetKm ??= minimumKm + 2;
      }
      final via = itinerary;
      final waypoints = walkingWaypoints(start.point, end.point, via);
      final result = via.isEmpty ? shortest : await routing.route(waypoints);
      if (_disposed || revision != _revision) return;
      walk = result;
      routeError = null;
    } catch (_) {
      if (_disposed || revision != _revision) return;
      walk = null;
      routeConfirmed = false;
      routeError = direct == null
          ? 'Не удалось получить кратчайший пешеходный путь. Проверьте интернет и попробуйте снова.'
          : 'Не удалось пересчитать путь через выбранные места. Выбор сохранён — нажмите «Пересчитать». Подтверждение станет доступно после расчёта.';
    }
  }

  void _clearTemplates() {
    _templateRevision++;
    templates = [];
    suggesting = false;
    templateError = null;
  }

  void toggleInterest(String interest) {
    if (!walkInterests.containsKey(interest)) return;
    interests.contains(interest)
        ? interests.remove(interest)
        : interests.add(interest);
    _clearTemplates();
    notifyListeners();
    _save();
  }

  Future<void> suggestWalks() async {
    if (suggesting || building || interests.isEmpty) return;
    if (direct == null) await buildRoute();
    if (_disposed || direct == null || routeError != null) {
      return;
    }
    final revision = ++_templateRevision;
    final baseline = direct!;
    final selected = Set<String>.of(interests);
    final start = from, end = to;
    final budget =
        ((targetKm ?? minimumKm + 2) * 1000 - baseline.distanceMeters)
            .clamp(0, 15000)
            .toDouble();
    suggesting = true;
    templates = [];
    templateError = null;
    notifyListeners();
    final drafts = templateDrafts(
      candidates: recommendations,
      interests: selected,
      baseline: baseline,
      positions: _positions,
    );
    final results = <WalkTemplate>[];
    var failures = 0, rejected = 0;
    for (final draft in drafts) {
      if (_disposed || revision != _templateRevision) return;
      try {
        final route = await routing.route(
          walkingWaypoints(start.point, end.point, draft),
        );
        if (_disposed || revision != _templateRevision) return;
        if (route.distanceMeters - baseline.distanceMeters > budget + 50) {
          rejected++;
          continue;
        }
        final found = selected
            .where((i) => draft.any((p) => matchesInterest(p, i)))
            .toSet();
        results.add(
          WalkTemplate(
            title: 'Вариант ${results.length + 1}',
            places: List.unmodifiable(draft),
            route: route,
            interests: found,
            missing: selected.difference(found),
            baseline: baseline,
          ),
        );
      } catch (_) {
        failures++;
      }
    }
    if (_disposed || revision != _templateRevision) return;
    results.sort((a, b) {
      final complete = a.missing.length.compareTo(b.missing.length);
      return complete != 0
          ? complete
          : a.route.distanceMeters.compareTo(b.route.distanceMeters);
    });
    templates = results;
    suggesting = false;
    templateError = results.isNotEmpty
        ? null
        : failures > 0
        ? 'Не удалось проверить пешеходные варианты. Попробуйте ещё раз.'
        : rejected > 0
        ? 'Варианты получились длиннее вашего ориентира. Увеличьте длину прогулки или выберите меньше предпочтений.'
        : 'По этим предпочтениям в выбранном коридоре мест пока нет. Измените предпочтения или радиус.';
    notifyListeners();
  }

  bool applyTemplate(WalkTemplate template) {
    if (building ||
        !templates.contains(template) ||
        direct != template.baseline) {
      return false;
    }
    _revision++;
    _pending = false;
    _debounce?.cancel();
    stops
      ..clear()
      ..addAll(template.places.map((p) => p.id));
    quietMode = true;
    walk = template.route;
    routeError = null;
    routeConfirmed = false;
    notifyListeners();
    _save();
    return true;
  }

  bool confirmRoute() {
    if (building || walk == null || routeError != null) return false;
    routeConfirmed = true;
    notifyListeners();
    return true;
  }

  String get guideText =>
      GuideNarration.full(from.name, to.name, walk, itinerary);

  @override
  void dispose() {
    _templateRevision++;
    _disposed = true;
    _revision++;
    _debounce?.cancel();
    routing.dispose();
    super.dispose();
  }
}
