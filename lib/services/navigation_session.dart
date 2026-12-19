import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/place.dart';
import 'guide_narration.dart';
import 'routing.dart';

class LocationFix {
  const LocationFix(this.point, this.accuracy, this.time);
  final LatLng point;
  final double accuracy;
  final DateTime time;
}

abstract class WalkLocation {
  Future<void> prepare();
  Stream<LocationFix> get fixes;
}

class DeviceWalkLocation implements WalkLocation {
  @override
  Future<void> prepare() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception('Включите геопозицию на устройстве.');
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    if (p == LocationPermission.denied ||
        p == LocationPermission.deniedForever) {
      throw Exception(
        'Разрешите доступ к геопозиции в настройках браузера или приложения.',
      );
    }
  }

  @override
  Stream<LocationFix> get fixes =>
      Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).map(
        (p) => LocationFix(
          LatLng(p.latitude, p.longitude),
          p.accuracy,
          p.timestamp,
        ),
      );
}

class NavigationSession extends ChangeNotifier {
  NavigationSession({
    required WalkRoute route,
    required this.from,
    required this.to,
    required List<Place> stops,
    WalkLocation? location,
  }) : route = WalkRoute(
         List.unmodifiable(route.points),
         route.distanceMeters,
         route.durationSeconds,
         steps: List.unmodifiable(route.steps),
       ),
       stops = List.unmodifiable(stops),
       location = location ?? DeviceWalkLocation() {
    pathLength = 0;
    for (var i = 1; i < route.points.length; i++) {
      final a = route.points[i - 1], b = route.points[i];
      final dx =
          (b.longitude - a.longitude) *
          math.cos((a.latitude + b.latitude) / 2 * math.pi / 180);
      final dy = b.latitude - a.latitude;
      pathLength += math.sqrt(dx * dx + dy * dy) * 111195;
    }
    stopPositions = this.stops
        .map((p) => locateOnPath(p.point, route.points).alongMeters)
        .toList();
    stepPositions = route.steps
        .map((p) => locateOnPath(p.point, route.points).alongMeters)
        .toList();
  }
  final WalkRoute route;
  final String from, to;
  final List<Place> stops;
  final WalkLocation location;
  late double pathLength;
  late final List<double> stopPositions, stepPositions;
  StreamSubscription<LocationFix>? _subscription;
  Timer? _signalTimer;
  bool active = false,
      connecting = false,
      arrived = false,
      offRoute = false,
      weakSignal = false,
      _disposed = false;
  int _revision = 0, cueVersion = 0;
  String? error;
  String cue = '', hint = 'Включите геопозицию, чтобы идти по маршруту.';
  LocationFix? fix;
  double progress = 0, offset = 0;
  int nextStop = 0;
  final Set<int> _announcedStops = {}, _announcedSteps = {};
  DateTime? _lastCue, _progressTime;
  double get fraction =>
      pathLength <= 0 ? 0 : (progress / pathLength).clamp(0, 1);
  double get remaining => route.distanceMeters * (1 - fraction);
  int get remainingMinutes =>
      (route.durationSeconds * (1 - fraction) / 60).ceil();
  Place? get upcoming => nextStop < stops.length ? stops[nextStop] : null;
  double? get stopDistance =>
      upcoming == null ? null : math.max(0, stopPositions[nextStop] - progress);
  bool get reliable => active && !weakSignal && !offRoute && fix != null;

  Future<void> start() async {
    if (connecting || active || _disposed) return;
    final revision = ++_revision;
    connecting = true;
    error = null;
    hint = 'Ждём геопозицию…';
    weakSignal = true;
    notifyListeners();
    try {
      await location.prepare();
      if (_disposed || revision != _revision) return;
      active = true;
      _subscription = location.fixes.listen(
        accept,
        onError: (Object _) {
          if (_disposed) return;
          error =
              'Не удалось получить геопозицию. Проверьте разрешение и сигнал.';
          pause();
        },
        onDone: () {
          if (!_disposed && active) pause();
        },
      );
      _signalTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => checkSignal(),
      );
    } catch (e) {
      if (_disposed || revision != _revision) return;
      error = e.toString().replaceFirst('Exception: ', '');
      hint = 'Геопозиция недоступна. Маршрут и остановки можно посмотреть на карте.';
    } finally {
      if (!_disposed && revision == _revision) {
        connecting = false;
        notifyListeners();
      }
    }
  }

  void checkSignal([DateTime? now]) {
    if (!active || _disposed) return;
    if (fix == null ||
        (now ?? DateTime.now()).difference(fix!.time).inSeconds > 30) {
      weakSignal = true;
      hint = 'Ждём свежую геопозицию. Продвижение временно не обновляется.';
      notifyListeners();
    }
  }

  void accept(LocationFix value) {
    if (!active || _disposed || arrived) return;
    if (fix != null && !value.time.isAfter(fix!.time)) return;
    final previous = fix;
    fix = value;
    weakSignal =
        !value.accuracy.isFinite ||
        value.accuracy > 60 ||
        value.accuracy < 0 ||
        DateTime.now().difference(value.time).inSeconds.abs() > 30;
    if (weakSignal) {
      hint = 'Геопозиция неточная. Подождите более уверенного сигнала.';
      notifyListeners();
      return;
    }
    final position = locateOnPath(value.point, route.points);
    offset = position.offsetMeters;
    final wasOff = offRoute;
    offRoute = offset > 70;
    if (offRoute) {
      hint =
          'До маршрута ${distanceLabel(offset)}. Вернитесь к пунктирной линии по доступным пешеходным дорожкам.';
      if (!wasOff) _say(hint, urgent: true);
      notifyListeners();
      return;
    }
    // Reject implausible GPS jumps after tracking has settled.
    final seconds = previous == null
        ? 0
        : value.time.difference(previous.time).inMilliseconds / 1000;
    final jump = previous == null
        ? 0.0
        : const Distance().as(LengthUnit.Meter, previous.point, value.point);
    if (previous != null &&
        seconds > 0 &&
        jump >
            math.max(120, seconds * 5 + value.accuracy + previous.accuracy)) {
      weakSignal = true;
      hint = 'Положение резко изменилось. Ждём уточнения геопозиции.';
      notifyListeners();
      return;
    }
    var located = position;
    if (_progressTime != null) {
      final elapsed = math.max(
        0,
        value.time.difference(_progressTime!).inMilliseconds / 1000,
      );
      final window = math.max(160.0, elapsed * 5 + value.accuracy + 50);
      located = locateOnPath(
        value.point,
        route.points,
        nearAlong: progress,
        minAlong: math.max(0, progress - window),
        maxAlong: progress + window,
      );
      if (located.offsetMeters > position.offsetMeters + 25) {
        weakSignal = true;
        hint = 'Уточняем положение на пересечении маршрута. Продолжайте по пунктирной линии.';
        notifyListeners();
        return;
      }
    }
    progress = located.alongMeters.clamp(0, pathLength);
    _progressTime = value.time;
    if (remaining < 35 &&
        const Distance().as(LengthUnit.Meter, value.point, route.points.last) <
            40) {
      arrived = true;
      hint = 'Вы пришли! Прогулка завершена.';
      _say(hint, urgent: true);
      _subscription?.cancel();
      _signalTimer?.cancel();
      active = false;
      notifyListeners();
      return;
    }
    hint = 'Идите по пунктирной линии.';
    for (var i = 0; i < route.steps.length; i++) {
      final d = stepPositions[i] - progress;
      final step = route.steps[i];
      if (d >= -8 && step.type != 'depart' && step.type != 'arrive') {
        hint =
            'Через ${distanceLabel(math.max(0, d))} ${step.instruction.toLowerCase()}.';
        if (d < 40 && !_announcedSteps.contains(i)) {
          if (_say(hint, urgent: true)) _announcedSteps.add(i);
        }
        break;
      }
    }
    if (upcoming != null) {
      final i = nextStop;
      final physical = const Distance().as(
        LengthUnit.Meter,
        value.point,
        upcoming!.point,
      );
      if (physical < 90 &&
          (stopPositions[i] - progress).abs() < 130 &&
          !_announcedStops.contains(i)) {
        if (_say('Рядом ${GuideNarration.place(upcoming!)}')) {
          _announcedStops.add(i);
        }
      }
      if (progress > stopPositions[i] + 100) nextStop++;
    }
    notifyListeners();
  }

  bool _say(String text, {bool urgent = false}) {
    final now = DateTime.now();
    if (_lastCue != null &&
        now.difference(_lastCue!).inSeconds < (urgent ? 8 : 25)) {
      return false;
    }
    cue = text;
    cueVersion++;
    _lastCue = now;
    return true;
  }

  void skipStop() {
    if (upcoming == null) return;
    nextStop++;
    notifyListeners();
  }

  void pause() {
    _revision++;
    connecting = false;
    active = false;
    _subscription?.cancel();
    _subscription = null;
    _signalTimer?.cancel();
    if (!arrived) {
      hint = 'Прогулка на паузе. Нажмите «Продолжить», когда будете готовы.';
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    super.dispose();
  }
}

String distanceLabel(double meters) => meters >= 1000
    ? '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} км'
    : '${meters.round()} м';
