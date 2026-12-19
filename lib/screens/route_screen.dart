import '../widgets/template_panel.dart';
import 'navigation_screen.dart';

import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import '../app_state.dart';
import '../models/place.dart';
import '../widgets/place_card.dart';
import '../widgets/place_picker.dart';
import '../widgets/route_map.dart';
import '../widgets/route_selection.dart';

class RouteScreen extends StatelessWidget {
  const RouteScreen({
    super.key,
    required this.state,
    required this.onGuide,
    this.initialFocus,
  });
  final AppState state;
  final VoidCallback onGuide;
  final LatLng? initialFocus;

  Future<void> prepare(BuildContext context) async {
    await state.buildRoute();
    if (context.mounted &&
        state.direct != null &&
        state.quietMode &&
        state.routeError == null) {
      await chooseAndStart(context);
    }
  }

  Future<void> chooseAndStart(BuildContext context) async {
    final confirmed = await showRouteSelection(context, state);
    if (confirmed == true && context.mounted) {
      await startConfirmedWalk(context, state);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (ctx, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Ваша прогулка', style: TextStyle(fontSize: 19)),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.pop(context);
              onGuide();
            },
            tooltip: 'Открыть гид',
            icon: const Icon(Icons.headphones_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (ctx, box) {
            final wide = box.maxWidth > 850;
            final map = RouteMap(
              state: state,
              initialFocus: initialFocus,
              height: wide ? box.maxHeight : box.maxHeight * .36,
            );
            final planner = ListView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 25),
              children: [
                const Text(
                  'КУДА ПОЙДЁМ СЕГОДНЯ',
                  style: TextStyle(
                    color: muted,
                    fontSize: 11,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Соберите свой путь',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w400,
                    letterSpacing: -.6,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFDCE3D5)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            endpoint(ctx, 'А', state.from, true),
                            const Divider(height: 1, indent: 34),
                            endpoint(ctx, 'Б', state.to, false),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: state.canSwap ? state.swap : null,
                        tooltip: state.canSwap
                            ? 'Поменять точки'
                            : 'Начало прогулки — станция метро',
                        icon: const Icon(Icons.swap_vert),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      selected: state.quietMode,
                      onSelected: (_) => state.preferences(quiet: true),
                      label: const Text('Через интересные места'),
                    ),
                    ChoiceChip(
                      selected: !state.quietMode,
                      onSelected: (_) => state.preferences(quiet: false),
                      label: const Text('Покороче'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  state.quietMode
                      ? 'Выберите настроение прогулки — предложим несколько вариантов с проверенной длиной. Остановки можно настроить вручную.'
                      : 'Пешеходный путь напрямую между А и Б. Выбранные остановки в этом режиме не добавляются.',
                  style: const TextStyle(
                    fontSize: 13,
                    color: muted,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                if (state.quietMode) ...[
                  TemplatePanel(state: state, showSuggestions: false),
                  const SizedBox(height: 16),
                ],
                FilledButton.icon(
                  onPressed: state.building
                      ? null
                      : () =>
                            state.direct != null &&
                                state.quietMode &&
                                state.routeError == null
                            ? chooseAndStart(ctx)
                            : prepare(ctx),
                  icon: state.building
                      ? const SizedBox(
                          height: 17,
                          width: 17,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.route_outlined, size: 19),
                  label: Text(
                    state.building
                        ? 'Считаем путь…'
                        : state.routeError != null
                        ? 'Пересчитать'
                        : state.direct == null
                        ? state.quietMode
                              ? 'Показать места по пути'
                              : 'Построить короткий путь'
                        : state.quietMode
                        ? 'Варианты и остановки (${state.recommendations.length})'
                        : 'Пересчитать путь',
                  ),
                ),
                if (state.routeError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      state.routeError!,
                      style: TextStyle(
                        color: Theme.of(ctx).colorScheme.error,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ),
                if (state.direct != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Кратчайший путь: ${(state.direct!.distanceMeters / 1000).toStringAsFixed(1)} км · ≈ ${(state.direct!.durationSeconds / 60).round()} мин',
                    style: const TextStyle(fontSize: 13, color: muted),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    state.routeConfirmed
                        ? 'Ваша прогулка готова'
                        : 'Выбранные остановки',
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (state.itinerary.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        state.quietMode
                            ? 'Пока без остановок. Откройте весь список выше и отметьте то, куда хочется зайти.'
                            : 'Прямой маршрут без дополнительных остановок.',
                        style: const TextStyle(color: muted, height: 1.5),
                      ),
                    ),
                  ...state.itinerary.asMap().entries.map(
                    (e) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: const Color(0xFFDFE8AC),
                        child: Text(
                          '${e.key + 1}',
                          style: const TextStyle(color: forest, fontSize: 13),
                        ),
                      ),
                      title: Text(
                        e.value.name,
                        style: const TextStyle(fontSize: 14),
                      ),
                      subtitle: Text(
                        e.value.address,
                        style: const TextStyle(fontSize: 11),
                      ),
                      onTap: () => showPlace(ctx, e.value, state),
                      trailing: IconButton(
                        onPressed: () => state.toggleStop(e.value),
                        tooltip: 'Убрать остановку',
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ),
                  ),
                  if (state.routeConfirmed)
                    Padding(
                      padding: const EdgeInsets.only(top: 15),
                      child: FilledButton.tonalIcon(
                        onPressed: () {
                          Navigator.pop(context);
                          onGuide();
                        },
                        icon: const Icon(Icons.headphones_outlined),
                        label: const Text('Открыть гид по этой прогулке'),
                      ),
                    ),
                ],
                const SizedBox(height: 20),
                const Text(
                  'Источники и точность координат указаны в карточках. Часы работы и доступ к входам стоит проверить перед выходом.',
                  style: TextStyle(fontSize: 11, color: muted, height: 1.6),
                ),
              ],
            );
            final panel = Column(
              children: [
                Expanded(child: planner),
                RouteSummary(
                  state: state,
                  onConfirm: () => startConfirmedWalk(ctx, state),
                ),
              ],
            );
            return wide
                ? Row(
                    children: [
                      SizedBox(width: 410, child: panel),
                      Expanded(child: map),
                    ],
                  )
                : Column(
                    children: [
                      map,
                      Expanded(child: panel),
                    ],
                  );
          },
        ),
      ),
    ),
  );

  Widget endpoint(BuildContext c, String mark, Place p, bool start) => ListTile(
    contentPadding: EdgeInsets.zero,
    minLeadingWidth: 20,
    leading: CircleAvatar(
      radius: 12,
      backgroundColor: start ? sage : forest,
      child: Text(
        mark,
        style: TextStyle(color: start ? forest : Colors.white, fontSize: 11),
      ),
    ),
    title: Text(
      p.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 15),
    ),
    subtitle: Text(
      start ? 'От станции метро' : 'Куда',
      style: const TextStyle(fontSize: 11, color: muted),
    ),
    onTap: () => showModalBottomSheet<void>(
      context: c,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => PlacePicker(state: state, start: start),
    ),
  );
}
