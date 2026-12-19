import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../models/place.dart';

IconData placeIcon(String c) => switch (c) {
  'garden' => Icons.spa_outlined,
  'park' => Icons.park_outlined,
  'library' => Icons.menu_book_outlined,
  'cafe' => Icons.local_cafe_outlined,
  'water' || 'embankment' => Icons.water_outlined,
  'gallery' => Icons.museum_outlined,
  'metro' => Icons.subway_outlined,
  _ => Icons.location_on_outlined,
};
const forest = Color(0xFF163F3D),
    sage = Color(0xFFE9ECDD),
    muted = Color(0xFF69796A);
void togglePlace(BuildContext context, AppState state, Place p) {
  if (!state.toggleStop(p)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Начало и конец уже входят в прогулку.')),
    );
  }
}

class PlaceCard extends StatelessWidget {
  const PlaceCard({super.key, required this.place, required this.state});
  final Place place;
  final AppState state;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => showPlace(context, place, state),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: sage,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    placeIcon(place.category),
                    color: forest,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        place.categoryLabel.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 11,
                          color: muted,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        place.name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => state.favorite(place),
                  tooltip: state.favorites.contains(place.id)
                      ? 'Убрать из избранного'
                      : 'В избранное',
                  icon: Icon(
                    state.favorites.contains(place.id)
                        ? Icons.favorite
                        : Icons.favorite_border,
                    color: forest,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              place.address,
              style: const TextStyle(fontSize: 13, color: muted),
            ),
            const SizedBox(height: 8),
            Text(
              place.summary,
              style: const TextStyle(fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: place.hasReview ? sage : const Color(0xFFF2F3EE),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                place.evidenceLabel,
                style: const TextStyle(fontSize: 11, color: forest),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => showPlace(context, place, state),
                    child: const Text('О месте'),
                  ),
                ),
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: () => togglePlace(context, state, place),
                    child: Text(
                      state.stops.contains(place.id)
                          ? '✓ В прогулке'
                          : '+ В прогулку',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

void showPlace(BuildContext context, Place p, AppState state) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) => ListenableBuilder(
      listenable: state,
      builder: (ctx, _) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .82,
        minChildSize: .4,
        maxChildSize: .95,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 30),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Icon(placeIcon(p.category), size: 40, color: forest),
            ),
            const SizedBox(height: 14),
            Text(p.name, style: Theme.of(ctx).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(p.address, style: const TextStyle(color: muted)),
            const SizedBox(height: 20),
            Text(p.summary, style: const TextStyle(fontSize: 16, height: 1.6)),
            const SizedBox(height: 22),
            const Text(
              'Что известно о тишине',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(p.quietEvidence, style: const TextStyle(height: 1.6)),
            const SizedBox(height: 12),
            Text(
              'Фрагментов отзывов в выборке — ${p.reviewSampleCount}. Просмотр источников — ${p.checkedAt}. ${p.coordinateStatus == 'editorial_approximate'
                  ? 'Координаты из первоначальной подборки, примерные.'
                  : p.coordinateStatus == 'osm_walkway'
                  ? 'Точка на пешеходной дорожке OpenStreetMap.'
                  : p.coordinateStatus == 'address_geocoded'
                  ? 'Координаты здания по адресу; вход может быть с другой стороны.'
                  : 'Координаты из открытого справочника.'} Входы и часы работы нужно проверить.',
              style: const TextStyle(fontSize: 12, color: muted, height: 1.6),
            ),
            const SizedBox(height: 22),
            const Text(
              'В вашем гиде',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(p.guide, style: const TextStyle(height: 1.6)),
            const SizedBox(height: 20),
            const Text(
              'Открытые источники',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            ...p.sources.map(
              (s) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.open_in_new, size: 18),
                title: Text(
                  Uri.parse(s).host,
                  style: const TextStyle(fontSize: 14),
                ),
                onTap: () async {
                  try {
                    if (!await launchUrl(
                      Uri.parse(s),
                      mode: LaunchMode.externalApplication,
                    )) {
                      throw StateError('Cannot open');
                    }
                  } catch (_) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('Не удалось открыть источник.'),
                        ),
                      );
                    }
                  }
                },
              ),
            ),
            FilledButton(
              onPressed: () => togglePlace(ctx, state, p),
              child: Text(
                state.stops.contains(p.id)
                    ? 'Убрать из прогулки'
                    : 'Добавить в прогулку и гид',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
