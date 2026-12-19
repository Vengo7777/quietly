import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import 'place_card.dart';

class PlacePicker extends StatefulWidget {
  const PlacePicker({super.key, required this.state, required this.start});
  final AppState state;
  final bool start;
  @override
  State<PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<PlacePicker> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final list = (widget.start ? widget.state.stations : widget.state.locations)
        .where(
          (p) => '${p.name} ${p.address} ${p.line}'.toLowerCase().contains(
            query.toLowerCase(),
          ),
        )
        .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .83,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 15),
        child: Column(
          children: [
            Text(
              widget.start ? 'Откуда начнём?' : 'Куда пойдём?',
              style: const TextStyle(fontSize: 24),
            ),
            const SizedBox(height: 16),
            TextField(
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: widget.start
                    ? 'Найти станцию метро или линию'
                    : 'Метро, место или адрес',
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 12),
            Text(
              widget.start
                  ? '${widget.state.stations.length} станционных точек внутри МКАД. Начинаем от метро.'
                  : '${widget.state.places.length} мест и ${widget.state.stations.length} станционных точек. Можно искать по названию и адресу.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('Ничего не найдено'))
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (c, i) {
                        final p = list[i];
                        return ListTile(
                          leading: Icon(placeIcon(p.category), color: forest),
                          title: Text(p.name),
                          subtitle: Text(
                            p.address.isEmpty ? p.categoryLabel : p.address,
                          ),
                          onTap: () {
                            widget.state.endpoints(
                              start: widget.start ? p : null,
                              end: widget.start ? null : p,
                            );
                            Navigator.pop(context);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
