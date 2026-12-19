import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../widgets/place_card.dart';

class PlacesScreen extends StatefulWidget {
  const PlacesScreen({super.key, required this.state, this.saved = false});
  final AppState state;
  final bool saved;
  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen> {
  String query = '', category = 'all';
  bool onlyReviews = false;
  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final list = s.places
        .where(
          (p) =>
              (!widget.saved || s.favorites.contains(p.id)) &&
              (category == 'all' || p.category == category) &&
              (!onlyReviews || p.hasReview) &&
              '${p.name} ${p.address}'.toLowerCase().contains(
                query.toLowerCase(),
              ),
        )
        .toList();
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.saved ? 'Ваши тихие места' : 'Маленькие открытия',
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.saved
                      ? 'Любимые остановки всегда под рукой.'
                      : '${s.places.length} мест по Москве. Атмосфера, отзывы и открытые источники.',
                  style: const TextStyle(color: muted, height: 1.5),
                ),
                const SizedBox(height: 20),
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Найти место или адрес',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => query = v),
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children:
                        {
                              'all': 'Всё',
                              'garden': 'Сады',
                              'park': 'Парки и скверы',
                              'cafe': 'Кофе и чай',
                              'library': 'Читальни',
                              'water': 'У воды',
                              'embankment': 'Набережные',
                              'gallery': 'Галереи и музеи',
                            }.entries
                            .map(
                              (e) => Padding(
                                padding: const EdgeInsets.only(right: 8),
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
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Есть упоминания тишины',
                    style: TextStyle(fontSize: 14),
                  ),
                  value: onlyReviews,
                  onChanged: (v) => setState(() => onlyReviews = v),
                ),
                Text(
                  'Найдено ${list.length}',
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
              ],
            ),
          ),
        ),
        if (list.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(30),
                child: Text(
                  widget.saved
                      ? 'Сохраните понравившиеся места с помощью сердечка.'
                      : 'Подходящих мест пока нет. Измените фильтры.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          sliver: SliverList.builder(
            itemCount: list.length,
            itemBuilder: (c, i) => PlaceCard(place: list[i], state: s),
          ),
        ),
      ],
    );
  }
}
