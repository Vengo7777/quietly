import 'template_panel.dart';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models/place.dart';
import 'place_card.dart';

Future<bool?> showRouteSelection(BuildContext context, AppState state) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * .90,
        child: RouteSelection(state: state),
      ),
    );

class RouteSummary extends StatelessWidget {
  const RouteSummary({
    super.key,
    required this.state,
    required this.onConfirm,
    this.confirmLabel = 'Начать прогулку',
  });
  final AppState state;
  final VoidCallback onConfirm;
  final String confirmLabel;
  @override
  Widget build(BuildContext context) {
    final route = state.walk;
    final km = route == null ? null : route.distanceMeters / 1000;
    final extra = route == null || state.direct == null
        ? null
        : ((route.distanceMeters - state.direct!.distanceMeters) / 1000).clamp(
            0,
            double.infinity,
          );
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      decoration: const BoxDecoration(
        color: Color(0xFFF2F4E9),
        border: Border(top: BorderSide(color: Color(0xFFDCE3D5))),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  state.building
                      ? 'Пересчитываем прогулку…'
                      : km == null
                      ? 'Выберите начало и конец'
                      : '${km.toStringAsFixed(1)} км · ≈ ${(route!.durationSeconds / 60).round()} мин',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: forest,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  km == null
                      ? 'Километраж появится после расчёта'
                      : '${state.itinerary.length} мест · +${extra!.toStringAsFixed(1)} км к кратчайшему',
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
                if (state.targetKm != null && km != null)
                  Text(
                    'Ориентир ${state.targetKm!.toStringAsFixed(1)} км · ${km > state.targetKm! ? 'длиннее на ${(km - state.targetKm!).toStringAsFixed(1)} км' : 'ещё ${(state.targetKm! - km).toStringAsFixed(1)} км до ориентира'}',
                    style: const TextStyle(fontSize: 11, color: muted),
                  ),
                if (km != null)
                  const Text(
                    'Время без пауз и посещений',
                    style: TextStyle(fontSize: 10, color: muted),
                  ),
              ],
            ),
            if (state.direct != null) ...[
              const SizedBox(height: 10),
              FilledButton(
                onPressed:
                    state.building || route == null || state.routeError != null
                    ? null
                    : onConfirm,
                child: Text(confirmLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class RouteSelection extends StatefulWidget {
  const RouteSelection({super.key, required this.state});
  final AppState state;
  @override
  State<RouteSelection> createState() => _RouteSelectionState();
}

class _RouteSelectionState extends State<RouteSelection> {
  String query = '', category = 'all';
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (ctx, _) {
      final s = widget.state;
      final candidates = s.recommendations;
      final ids = candidates.map((p) => p.id).toSet();
      final pool = [
        ...candidates,
        ...s.chosenPlaces.where((p) => !ids.contains(p.id)),
      ];
      bool matches(Place p) =>
          (category == 'all' ||
              (category == 'green'
                  ? ['park', 'garden'].contains(p.category)
                  : category == 'water'
                  ? ['water', 'embankment'].contains(p.category)
                  : p.category == category)) &&
          '${p.name} ${p.address}'.toLowerCase().contains(query.toLowerCase());
      final list = pool.where(matches).toList();
      return Column(
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Ваша прогулка',
                          style: TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${candidates.length} мест вдоль кратчайшего пути · выбрано ${s.stops.length}',
                          style: const TextStyle(fontSize: 12, color: muted),
                        ),
                        const SizedBox(height: 18),
                        TemplatePanel(state: s),
                        const SizedBox(height: 22),
                        const Text(
                          'Настройте свой путь',
                          style: TextStyle(fontSize: 20),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Насколько далеко заглянем в сторону?',
                          style: TextStyle(fontSize: 13),
                        ),
                        Wrap(
                          spacing: 6,
                          children: [500.0, 1000.0, 1500.0, 2000.0]
                              .map(
                                (r) => ChoiceChip(
                                  label: Text(
                                    '${(r / 1000).toStringAsFixed(1)} км',
                                  ),
                                  selected: s.radius == r,
                                  onSelected: (_) => s.preferences(meters: r),
                                ),
                              )
                              .toList(),
                        ),
                        const Text(
                          'Расстояние до кратчайшего пути по карте. Обход по улицам может оказаться длиннее.',
                          style: TextStyle(fontSize: 11, color: muted),
                        ),
                        if (s.direct != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Ориентир длины прогулки: ${(s.targetKm ?? s.minimumKm).toStringAsFixed(1)} км',
                            style: const TextStyle(fontSize: 13),
                          ),
                          Slider(
                            value: (s.targetKm ?? s.minimumKm).clamp(
                              s.minimumKm,
                              s.maximumTargetKm,
                            ),
                            min: s.minimumKm,
                            max: s.maximumTargetKm,
                            divisions: 30,
                            label:
                                '${(s.targetKm ?? s.minimumKm).toStringAsFixed(1)} км',
                            onChanged: s.setTargetKm,
                          ),
                          const Text(
                            'Предложения укладываются в этот ориентир. При ручном выборе длина может отличаться.',
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                        ],
                        const SizedBox(height: 20),
                        const Text(
                          'Выберите свои остановки',
                          style: TextStyle(fontSize: 20),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'Парк, кофейня, набережная…',
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => query = v),
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children:
                                {
                                      'all': 'Всё',
                                      'green': 'Парки и скверы',
                                      'cafe': 'Кофейни',
                                      'water': 'У воды',
                                      'gallery': 'Галереи',
                                      'library': 'Читальни',
                                    }.entries
                                    .map(
                                      (e) => Padding(
                                        padding: const EdgeInsets.only(
                                          right: 6,
                                        ),
                                        child: ChoiceChip(
                                          label: Text(e.value),
                                          selected: category == e.key,
                                          onSelected: (_) =>
                                              setState(() => category = e.key),
                                        ),
                                      ),
                                    )
                                    .toList(),
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Показано ${list.length}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: muted,
                                ),
                              ),
                            ),
                            if (s.stops.isNotEmpty)
                              TextButton(
                                onPressed: s.clearStops,
                                child: const Text('Снять выбор'),
                              ),
                          ],
                        ),
                        if (s.routeError != null)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  s.routeError!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(ctx).colorScheme.error,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: s.building ? null : s.buildRoute,
                                child: const Text('Пересчитать'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
                if (list.isEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Мест по этим условиям пока нет. Увеличьте отклонение или измените поиск.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  SliverList.builder(
                    itemCount: list.length,
                    itemBuilder: (c, i) {
                      final p = list[i];
                      final selected = s.stops.contains(p.id);
                      final offset = s.offsetMeters(p);
                      return ListTile(
                        key: ValueKey(p.id),
                        leading: Icon(placeIcon(p.category), color: forest),
                        title: Text(
                          p.name,
                          style: const TextStyle(fontSize: 15),
                        ),
                        subtitle: Text(
                          '${p.address}\n${offset.isFinite ? '${offset.round()} м от кратчайшего пути' : 'Выбрано ранее'}${offset > s.radius ? ' · вне текущего радиуса' : ''}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        isThreeLine: true,
                        trailing: Checkbox(
                          value: selected,
                          onChanged: (_) => s.toggleStop(p),
                        ),
                        onTap: () => s.toggleStop(p),
                        onLongPress: () => showPlace(c, p, s),
                      );
                    },
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 20)),
              ],
            ),
          ),
          RouteSummary(
            state: s,
            confirmLabel: 'Подтвердить и начать',
            onConfirm: () {
              if (s.confirmRoute()) Navigator.pop(ctx, true);
            },
          ),
        ],
      );
    },
  );
}
