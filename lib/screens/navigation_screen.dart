import '../widgets/feedback_dialog.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';

import '../app_state.dart';
import '../services/guide_audio.dart';
import '../services/guide_narration.dart';
import '../services/navigation_session.dart';
import '../widgets/place_card.dart';
import '../widgets/voice_controls.dart';

Future<void> startConfirmedWalk(BuildContext context, AppState state) async {
  if (!state.confirmRoute() || !context.mounted) return;
  final session = NavigationSession(
    route: state.walk!,
    from: state.from.name,
    to: state.to.name,
    stops: state.itinerary,
  );
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => NavigationScreen(session: session)),
  );
}

class NavigationScreen extends StatefulWidget {
  const NavigationScreen({super.key, required this.session});
  final NavigationSession session;
  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen>
    with WidgetsBindingObserver {
  final audio = GuideAudio();
  final map = MapController();
  bool follow = false, autoGuide = false, mapReady = false;
  int lastCue = 0;
  NavigationSession get s => widget.session;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.addListener(changed);
  }

  void changed() {
    if (!mounted) return;
    if (mapReady && follow && s.fix != null && !s.offRoute && !s.weakSignal) {
      map.move(s.fix!.point, 16);
    }
    if (s.cueVersion != lastCue) {
      lastCue = s.cueVersion;
      if (autoGuide) audio.speak(s.cue);
    }
    if ((!s.active && !s.arrived) || s.weakSignal) {
      if (audio.playing || audio.busy) audio.stop();
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      s.pause();
      audio.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    s.removeListener(changed);
    s.dispose();
    audio.dispose();
    map.dispose();
    super.dispose();
  }

  void showStop(int index) {
    final p = s.stops[index];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.name, style: const TextStyle(fontSize: 24)),
              const SizedBox(height: 8),
              Text(p.address, style: const TextStyle(color: muted)),
              const SizedBox(height: 18),
              Text(
                GuideNarration.place(p),
                style: const TextStyle(fontSize: 17, height: 1.6),
              ),
              const SizedBox(height: 16),
              VoiceControls(
                audio: audio,
                text: GuideNarration.place(p),
                label: 'Послушать о месте',
              ),
              const SizedBox(height: 12),
              const Text(
                'Вы решаете, заходить ли внутрь. Автоматическая подсказка означает, что вы рядом с точкой на карте.',
                style: TextStyle(fontSize: 12, color: muted, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildMap() => Stack(
    children: [
      FlutterMap(
        mapController: map,
        options: MapOptions(
          initialCameraFit: CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(s.route.points),
            padding: const EdgeInsets.all(45),
            maxZoom: 16,
          ),
          onMapReady: () => mapReady = true,
          onPositionChanged: (_, gesture) {
            if (gesture && follow) setState(() => follow = false);
          },
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'ru.quietroute.app',
          ),
          PolylineLayer(
            polylines: [
              Polyline(
                points: s.route.points,
                color: forest,
                strokeWidth: 5,
                pattern: const StrokePattern.dotted(),
              ),
            ],
          ),
          if (s.fix != null &&
              s.fix!.accuracy.isFinite &&
              s.fix!.accuracy >= 0 &&
              !s.offRoute)
            CircleLayer(
              circles: [
                CircleMarker(
                  point: s.fix!.point,
                  radius: s.fix!.accuracy.clamp(1, 200),
                  useRadiusInMeter: true,
                  color: Colors.blue.withValues(alpha: .12),
                  borderColor: Colors.blue.withValues(alpha: .4),
                  borderStrokeWidth: 1,
                ),
              ],
            ),
          MarkerLayer(
            markers: [
              Marker(
                point: s.route.points.first,
                width: 30,
                height: 30,
                child: const CircleAvatar(
                  backgroundColor: forest,
                  child: Text('А', style: TextStyle(color: Colors.white)),
                ),
              ),
              Marker(
                point: s.route.points.last,
                width: 30,
                height: 30,
                child: const CircleAvatar(
                  backgroundColor: forest,
                  child: Text('Б', style: TextStyle(color: Colors.white)),
                ),
              ),
              for (var i = 0; i < s.stops.length; i++)
                Marker(
                  point: s.stops[i].point,
                  width: 38,
                  height: 38,
                  child: GestureDetector(
                    onTap: () => showStop(i),
                    child: CircleAvatar(
                      backgroundColor: i == s.nextStop
                          ? const Color(0xFFDEEDAB)
                          : sage,
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(color: forest),
                      ),
                    ),
                  ),
                ),
              if (s.fix != null)
                Marker(
                  point: s.fix!.point,
                  width: 24,
                  height: 24,
                  child: Container(
                    decoration: BoxDecoration(
                      color: s.weakSignal ? Colors.grey : Colors.blue,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 4),
                      boxShadow: const [
                        BoxShadow(color: Colors.black26, blurRadius: 6),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          SimpleAttributionLayer(
            builder: (_) => const Text('© OpenStreetMap contributors'),
          ),
        ],
      ),
      Positioned(
        top: 14,
        right: 14,
        child: Column(
          children: [
            FloatingActionButton.small(
              heroTag: 'walk-fit',
              tooltip: 'Весь маршрут',
              onPressed: () {
                setState(() => follow = false);
                map.fitCamera(
                  CameraFit.bounds(
                    bounds: LatLngBounds.fromPoints(s.route.points),
                    padding: const EdgeInsets.all(45),
                    maxZoom: 16,
                  ),
                );
              },
              child: const Icon(Icons.route),
            ),
            const SizedBox(height: 8),
            FloatingActionButton.small(
              heroTag: 'walk-follow',
              tooltip: 'Следить за положением',
              onPressed: s.reliable
                  ? () {
                      setState(() => follow = true);
                      map.move(s.fix!.point, 16);
                    }
                  : null,
              child: Icon(
                follow ? Icons.my_location : Icons.location_searching,
              ),
            ),
          ],
        ),
      ),
    ],
  );
  Widget panel() => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      const Text(
        'ИДЁМ В СВОЁМ ТЕМПЕ',
        style: TextStyle(fontSize: 11, letterSpacing: 1.5, color: muted),
      ),
      const SizedBox(height: 10),
      Text(
        s.arrived ? 'Вы пришли' : '${distanceLabel(s.remaining)} до финиша',
        style: const TextStyle(fontSize: 29, letterSpacing: -.8),
      ),
      const SizedBox(height: 5),
      Text(
        s.arrived
            ? s.to
            : '≈ ${s.remainingMinutes} мин без остановок · ${s.to}',
        style: const TextStyle(color: muted),
      ),
      const SizedBox(height: 14),
      LinearProgressIndicator(value: s.fraction, minHeight: 5),
      const SizedBox(height: 20),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: forest,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          s.hint,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            height: 1.5,
          ),
        ),
      ),
      if (s.fix != null)
        Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Text(
            'Точность геопозиции: ≈ ${s.fix!.accuracy.isFinite ? '${s.fix!.accuracy.round()} м' : 'неизвестна'}',
            style: const TextStyle(fontSize: 11, color: muted),
          ),
        ),
      if (s.error != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            s.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      const SizedBox(height: 14),
      if (!s.arrived)
        FilledButton.icon(
          onPressed: s.connecting
              ? null
              : s.active
              ? () {
                  s.pause();
                  audio.stop();
                }
              : s.start,
          icon: Icon(s.active ? Icons.pause : Icons.my_location),
          label: Text(
            s.connecting
                ? 'Запрашиваем геопозицию…'
                : s.active
                ? 'Пауза'
                : s.fix == null
                ? 'Включить геопозицию'
                : 'Продолжить',
          ),
        ),
      const SizedBox(height: 8),
      const Text(
        'Положение обрабатывается на устройстве. Сопровождение работает, пока экран приложения открыт. При сворачивании прогулка встаёт на паузу.',
        style: TextStyle(fontSize: 11, color: muted, height: 1.5),
      ),
      const SizedBox(height: 16),
      ListenableBuilder(
        listenable: audio,
        builder: (context, _) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Гид по ходу прогулки'),
          subtitle: const Text('Подсказки у поворотов и выбранных мест'),
          value: autoGuide,
          onChanged: (v) async {
            if (v && !audio.ready) {
              await showVoiceSettings(context, audio);
              if (!mounted) return;
              if (!audio.ready) return;
            }
            setState(() => autoGuide = v);
            if (v) {
              audio.speak(
                GuideNarration.intro(s.from, s.to, s.route, s.stops.length),
              );
            } else {
              audio.stop();
            }
          },
        ),
      ),
      VoiceControls(
        audio: audio,
        text: s.cue.isEmpty
            ? GuideNarration.intro(s.from, s.to, s.route, s.stops.length)
            : s.cue,
        label: 'Слушать подсказку',
      ),
      const SizedBox(height: 24),
      Text(
        s.upcoming == null ? 'Остановки на маршруте' : 'Следующая остановка',
        style: const TextStyle(fontSize: 22),
      ),
      if (s.upcoming != null) ...[
        const SizedBox(height: 10),
        Text(
          s.upcoming!.name,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w500),
        ),
        Text(
          '${distanceLabel(s.stopDistance!)} по пути · ${s.upcoming!.address}',
          style: const TextStyle(fontSize: 12, color: muted, height: 1.5),
        ),
        const SizedBox(height: 10),
        Text(
          GuideNarration.place(s.upcoming!),
          style: const TextStyle(fontSize: 16, height: 1.6),
        ),
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: () => showStop(s.nextStop),
              child: const Text('О месте'),
            ),
            TextButton(
              onPressed: () {
                audio.stop();
                s.skipStop();
              },
              child: const Text('Следующая остановка'),
            ),
          ],
        ),
      ],
      ...s.stops.asMap().entries.map(
        (e) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(
            backgroundColor: sage,
            child: Text('${e.key + 1}'),
          ),
          title: Text(e.value.name),
          subtitle: Text(e.value.categoryLabel),
          onTap: () => showStop(e.key),
        ),
      ),
      const SizedBox(height: 18),
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: Text(
          s.arrived ? 'Завершить прогулку' : 'Вернуться к планированию',
        ),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('На прогулке'),
      actions: [
        IconButton(
          onPressed: () => showFeedback(context),
          tooltip: 'Обратная связь',
          icon: const Icon(Icons.chat_bubble_outline),
        ),
      ],
    ),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          return box.maxWidth > 850
              ? Row(
                  children: [
                    SizedBox(width: 410, child: panel()),
                    Expanded(child: buildMap()),
                  ],
                )
              : Column(
                  children: [
                    SizedBox(height: box.maxHeight * .38, child: buildMap()),
                    Expanded(child: panel()),
                  ],
                );
        },
      ),
    ),
  );
}
