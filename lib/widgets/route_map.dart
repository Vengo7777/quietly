import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app_state.dart';
import '../models/place.dart';
import '../services/map_clusters.dart';
import 'place_card.dart';

final cityBounds = LatLngBounds(
  const LatLng(55.55, 37.34),
  const LatLng(55.94, 37.87),
);

class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    required this.state,
    this.overview = false,
    this.height = 360,
    this.onOpen,
    this.onFocus,
    this.initialFocus,
  });
  final AppState state;
  final bool overview;
  final double height;
  final VoidCallback? onOpen;
  final ValueChanged<LatLng>? onFocus;
  final LatLng? initialFocus;
  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap>
    with SingleTickerProviderStateMixin {
  final controller = MapController();
  bool failed = false, ready = false;
  Place? selected;
  String signature = '', category = 'all';
  int tileRevision = 0;
  List<PlaceCluster> _clusters = [];
  String _clusterSignature = '';
  late final AnimationController motion;
  VoidCallback? _motionTick;
  @override
  void initState() {
    super.initState();
    motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
  }

  void moveTo(LatLng target, double zoom) {
    if (!ready) return;
    motion.stop();
    if (_motionTick != null) motion.removeListener(_motionTick!);
    final start = controller.camera.center, startZoom = controller.camera.zoom;
    _motionTick = () {
      final t = Curves.easeOutCubic.transform(motion.value);
      controller.move(
        LatLng(
          start.latitude + (target.latitude - start.latitude) * t,
          start.longitude + (target.longitude - start.longitude) * t,
        ),
        startZoom + (zoom - startZoom) * t,
      );
    };
    motion.addListener(_motionTick!);
    motion.forward(from: 0);
  }

  void fit(CameraFit fit) {
    if (!ready) return;
    final camera = fit.fit(controller.camera);
    moveTo(camera.center, camera.zoom);
  }

  List<PlaceCluster> clustersFor(List<Place> places, double zoom) {
    final bucket = (zoom * 4).floor() / 4;
    final key =
        '$bucket|$category|${widget.state.places.length}|${widget.state.stops.join(',')}|${widget.overview}|${widget.state.from.id}|${widget.state.to.id}';
    if (key != _clusterSignature) {
      _clusterSignature = key;
      _clusters = clusterPlaces(
        places,
        bucket,
        radius: widget.overview ? 44 : 44,
      );
    }
    return _clusters;
  }

  bool matches(Place p) =>
      category == 'all' ||
      switch (category) {
        'green' => ['park', 'garden'].contains(p.category),
        'water' => ['water', 'embankment'].contains(p.category),
        _ => p.category == category,
      };
  void openPlanner() {
    if (widget.onFocus != null) {
      widget.onFocus!(controller.camera.center);
    } else {
      widget.onOpen?.call();
    }
  }

  String get nextSignature =>
      '${widget.state.from.id}-${widget.state.to.id}-${widget.state.walk.hashCode}';
  @override
  void didUpdateWidget(covariant RouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (ready && !widget.overview && signature != nextSignature) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fitRoute();
      });
    }
  }

  void fitRoute() {
    signature = nextSignature;
    fit(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(
          widget.state.walk?.points ??
              [widget.state.from.point, widget.state.to.point],
        ),
        padding: const EdgeInsets.all(55),
        maxZoom: 16,
      ),
    );
  }

  void fitCity() => fit(
    CameraFit.bounds(bounds: cityBounds, padding: const EdgeInsets.all(25)),
  );
  @override
  void dispose() {
    motion.dispose();
    controller.dispose();
    super.dispose();
  }

  void openCluster(PlaceCluster c) {
    if (c.places.length == 1) {
      setState(() => selected = c.places.single);
      return;
    }
    final camera = controller.camera;
    final bounds = LatLngBounds.fromPoints(
      c.places.map((p) => p.point).toList(),
    );
    if (camera.zoom >= 17 ||
        bounds.north - bounds.south < .0002 &&
            bounds.east - bounds.west < .0002) {
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Места рядом друг с другом')),
              ...c.places.map(
                (p) => ListTile(
                  leading: Icon(placeIcon(p.category)),
                  title: Text(p.name),
                  subtitle: Text(p.categoryLabel),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => selected = p);
                  },
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      fit(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(65),
          maxZoom: (camera.zoom + 3).clamp(0, 18),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final pins = widget.overview ? <Place>[] : [s.from, ...s.itinerary, s.to];
    final pinned = pins.map((p) => p.id).toSet();
    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.overview ? 4 : 0),
        child: Stack(
          children: [
            FlutterMap(
              mapController: controller,
              options: MapOptions(
                initialCenter:
                    widget.initialFocus ?? const LatLng(55.70, 37.55),
                initialZoom: widget.initialFocus != null ? 13 : 10,
                initialCameraFit: widget.initialFocus != null
                    ? null
                    : widget.overview
                    ? CameraFit.bounds(
                        bounds: cityBounds,
                        padding: const EdgeInsets.all(24),
                      )
                    : CameraFit.bounds(
                        bounds: LatLngBounds.fromPoints(
                          s.walk?.points ?? [s.from.point, s.to.point],
                        ),
                        padding: const EdgeInsets.all(55),
                        maxZoom: 16,
                      ),
                minZoom: 7,
                maxZoom: 18,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
                onPositionChanged: (_, gesture) {
                  if (gesture) motion.stop();
                  if (mounted) setState(() {});
                },
                onTap: (_, point) => setState(() => selected = null),
                onMapReady: () {
                  ready = true;
                  signature = nextSignature;
                },
              ),
              children: [
                TileLayer(
                  key: ValueKey(tileRevision),
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'ru.moscowquiet.quiet_route',
                  errorTileCallback: (tile, error, stack) {
                    if (mounted && !failed) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) setState(() => failed = true);
                      });
                    }
                  },
                ),
                if (!widget.overview && s.walk != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: s.walk!.points,
                        color: const Color(0xFFF9F8F1),
                        strokeWidth: 10,
                      ),
                      Polyline(
                        points: s.walk!.points,
                        color: forest,
                        strokeWidth: 5,
                        pattern: const StrokePattern.dotted(
                          spacingFactor: 1.55,
                        ),
                      ),
                    ],
                  ),
                Builder(
                  builder: (ctx) {
                    final camera = MapCamera.of(ctx);
                    final clusters = clustersFor(
                      s.places
                          .where((p) => !pinned.contains(p.id) && matches(p))
                          .toList(),
                      camera.zoom,
                    );
                    return MarkerLayer(
                      markers: clusters
                          .where((c) => camera.visibleBounds.contains(c.center))
                          .map((c) {
                            final many = c.places.length > 1;
                            return Marker(
                              point: c.center,
                              width: many ? 44 : 38,
                              height: many ? 44 : 38,
                              child: Semantics(
                                button: true,
                                label: many
                                    ? 'Группа из ${c.places.length} мест'
                                    : c.places.single.name,
                                child: Tooltip(
                                  message: many
                                      ? '${c.places.length} мест • приблизить'
                                      : c.places.single.name,
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: () => openCluster(c),
                                    child: Center(
                                      child: Container(
                                        width: many ? 34 : 15,
                                        height: many ? 34 : 15,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: many ? forest : Colors.white,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: many ? Colors.white : forest,
                                            width: many ? 2 : 4,
                                          ),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Color(0x20234F47),
                                              blurRadius: 6,
                                              offset: Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: many
                                            ? Text(
                                                '${c.places.length}',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              )
                                            : null,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          })
                          .toList(),
                    );
                  },
                ),
                if (!widget.overview)
                  MarkerLayer(
                    markers: pins.asMap().entries.map((e) {
                      final endpoint = e.key == 0 || e.key == pins.length - 1;
                      final label = e.key == 0
                          ? 'А'
                          : e.key == pins.length - 1
                          ? 'Б'
                          : '${e.key}';
                      return Marker(
                        point: e.value.point,
                        width: 44,
                        height: 44,
                        child: Tooltip(
                          message: e.value.name,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => setState(() => selected = e.value),
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: endpoint
                                    ? forest
                                    : const Color(0xFFDBE69C),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x30214D3B),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              child: Text(
                                label,
                                style: TextStyle(
                                  color: endpoint ? Colors.white : forest,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
            Positioned(
              left: 16,
              top: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .95),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  widget.overview
                      ? '${s.places.length} мест • Москва'
                      : 'Ваш путь · масштаб ${ready ? controller.camera.zoom.toStringAsFixed(1) : '…'}',
                  style: const TextStyle(
                    color: forest,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 72,
              top: 60,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children:
                      {
                            'all': 'Всё',
                            'green': 'Парки',
                            'cafe': 'Кофе',
                            'water': 'У воды',
                            'gallery': 'Галереи',
                          }.entries
                          .map(
                            (e) => Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(e.value),
                                selected: category == e.key,
                                onSelected: (_) => setState(() {
                                  category = e.key;
                                  selected = null;
                                }),
                                visualDensity: VisualDensity.compact,
                                backgroundColor: Colors.white,
                              ),
                            ),
                          )
                          .toList(),
                ),
              ),
            ),
            if (widget.overview)
              Positioned(
                right: 16,
                bottom: 32,
                child: FilledButton.tonalIcon(
                  onPressed: openPlanner,
                  icon: const Icon(Icons.open_in_full, size: 16),
                  label: const Text('Открыть карту'),
                ),
              ),
            Positioned(
              right: 14,
              top: 16,
              child: Column(
                children: [
                  mapButton(
                    Icons.add,
                    'Приблизить',
                    () => moveTo(
                      controller.camera.center,
                      (controller.camera.zoom + 1).clamp(7, 18),
                    ),
                  ),
                  mapButton(
                    Icons.remove,
                    'Отдалить',
                    () => moveTo(
                      controller.camera.center,
                      (controller.camera.zoom - 1).clamp(7, 18),
                    ),
                  ),
                  mapButton(Icons.public, 'Вся Москва', fitCity),
                  if (s.walk != null)
                    mapButton(Icons.route, 'Весь маршрут', fitRoute),
                ],
              ),
            ),
            if (failed)
              Positioned(
                left: 14,
                bottom: widget.overview ? 65 : 34,
                right: widget.overview ? 14 : 65,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  color: Colors.white.withValues(alpha: .94),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Карта не загрузилась. Проверьте подключение.',
                          style: TextStyle(fontSize: 11, color: muted),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          failed = false;
                          tileRevision++;
                        }),
                        child: const Text('Повторить'),
                      ),
                    ],
                  ),
                ),
              ),
            if (selected != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: 34,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: forest,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              selected!.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() => selected = null),
                            icon: const Icon(
                              Icons.close,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        selected!.categoryLabel,
                        style: const TextStyle(
                          color: Color(0xFFCBD9C6),
                          fontSize: 12,
                        ),
                      ),
                      if (selected!.category != 'metro')
                        Row(
                          children: [
                            TextButton(
                              onPressed: () => showPlace(context, selected!, s),
                              child: const Text(
                                'О месте',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                            const Spacer(),
                            FilledButton.tonal(
                              onPressed: () =>
                                  togglePlace(context, s, selected!),
                              child: Text(
                                s.stops.contains(selected!.id)
                                    ? '✓ В прогулке'
                                    : '+ В прогулку',
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            Positioned(
              bottom: 0,
              right: 0,
              child: ColoredBox(
                color: Colors.white.withValues(alpha: .94),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  child: Text(
                    '© OpenStreetMap contributors • FOSSGIS',
                    style: TextStyle(fontSize: 10, color: muted),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget mapButton(IconData icon, String hint, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      elevation: 1,
      child: IconButton(
        onPressed: onTap,
        tooltip: hint,
        icon: Icon(icon, color: forest, size: 20),
      ),
    ),
  );
}
