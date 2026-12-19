import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import '../app_state.dart';
import '../widgets/place_card.dart';
import '../widgets/route_map.dart';
import '../widgets/moscow_hero.dart';
import 'route_screen.dart';
import '../main.dart' show showAbout;

class WalkScreen extends StatefulWidget {
  const WalkScreen({
    super.key,
    required this.state,
    required this.openGuide,
    required this.openPlaces,
  });
  final AppState state;
  final VoidCallback openGuide, openPlaces;
  @override
  State<WalkScreen> createState() => _WalkScreenState();
}

class _WalkScreenState extends State<WalkScreen> {
  void openMap([LatLng? focus]) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RouteScreen(
        state: widget.state,
        onGuide: widget.openGuide,
        initialFocus: focus,
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        MoscowHero(onExplore: openMap, onAbout: () => showAbout(context)),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'ПРОГУЛКИ БЕЗ СПЕШКИ',
                style: TextStyle(fontSize: 11, color: muted, letterSpacing: 2),
              ),
              const SizedBox(height: 12),
              const Text(
                'Откройте\nсвою Москву',
                style: TextStyle(
                  fontSize: 38,
                  height: 1.1,
                  fontWeight: FontWeight.w400,
                  letterSpacing: -1.3,
                ),
              ),
              const SizedBox(height: 16),
              const SizedBox(
                width: 490,
                child: Text(
                  'Маленькие сады, любимые читальни и кофе во дворе. Выберите место на карте — и соберите прогулку в своём темпе.',
                  style: TextStyle(color: muted, fontSize: 15, height: 1.7),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: RouteMap(
            state: s,
            overview: true,
            height: MediaQuery.sizeOf(context).width > 760 ? 520 : 420,
            onOpen: openMap,
            onFocus: openMap,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 15, 28, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${s.places.length} мест · ${s.stations.length} станционных точек метро',
                style: const TextStyle(
                  fontWeight: FontWeight.w500,
                  color: forest,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 7),
              const Text(
                'Двигайте и приближайте карту, открывайте точки. Чтобы собрать прогулку, нажмите «Открыть карту».',
                style: TextStyle(fontSize: 13, color: muted, height: 1.6),
              ),
              const SizedBox(height: 17),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: openMap,
                  icon: const Icon(Icons.route_outlined, size: 20),
                  label: const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('Откуда и куда пойдём?'),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 12),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Маленькие открытия',
                  style: TextStyle(fontSize: 25, letterSpacing: -.6),
                ),
              ),
              TextButton(
                onPressed: widget.openPlaces,
                child: const Text('Все места'),
              ),
            ],
          ),
        ),
        ...s.places
            .where((p) => p.category == 'garden')
            .take(3)
            .map(
              (p) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: PlaceCard(place: p, state: s),
              ),
            ),
        Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(26),
            decoration: BoxDecoration(
              color: forest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.headphones_outlined,
                  color: Color(0xFFDCE7B2),
                  size: 32,
                ),
                const SizedBox(height: 18),
                const Text(
                  'У каждой прогулки\nесть своя история.',
                  style: TextStyle(
                    fontSize: 27,
                    color: Colors.white,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Выбранные остановки станут главами вашего гида. Слушайте или читайте по пути.',
                  style: TextStyle(color: Color(0xFFCAD7CD), height: 1.7),
                ),
                const SizedBox(height: 18),
                FilledButton.tonal(
                  onPressed: widget.openGuide,
                  child: const Text('Мой гид'),
                ),
              ],
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(28, 10, 28, 30),
          child: Text(
            'Москва-река и Кремль • Keith Ruffles, CC BY 3.0\nФото с Wikimedia Commons, кадрирование и цветовой слой.',
            style: TextStyle(color: muted, fontSize: 10, height: 1.6),
          ),
        ),
      ],
    );
  }
}
