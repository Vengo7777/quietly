import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../services/walk_templates.dart';
import 'place_card.dart';

class TemplatePanel extends StatelessWidget {
  const TemplatePanel({
    super.key,
    required this.state,
    this.showSuggestions = true,
  });
  final AppState state;
  final bool showSuggestions;
  @override
  Widget build(BuildContext context) {
    final s = state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Что хочется по пути?',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 7,
          runSpacing: 4,
          children: walkInterests.entries
              .map(
                (e) => FilterChip(
                  label: Text(e.value),
                  selected: s.interests.contains(e.key),
                  onSelected: (_) => s.toggleInterest(e.key),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 6),
        const Text(
          'В предложении — одна кофейня и не больше одной остановки каждого выбранного типа. Все места можно заменить вручную.',
          style: TextStyle(fontSize: 12, color: muted, height: 1.5),
        ),
        if (showSuggestions) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: s.suggesting || s.building || s.interests.isEmpty
                  ? null
                  : s.suggestWalks,
              icon: s.suggesting
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome_outlined, size: 18),
              label: Text(
                s.suggesting
                    ? 'Проверяем пешеходные варианты…'
                    : 'Предложить прогулки',
              ),
            ),
          ),
          if (s.templateError != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                s.templateError!,
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
            ),
          ...s.templates.asMap().entries.map((entry) {
            final t = entry.value;
            final selected =
                s.quietMode &&
                s.stops.length == t.places.length &&
                t.places.every((p) => s.stops.contains(p.id));
            final label = t.interests.map((i) => walkInterests[i]!).join(' + ');
            return Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: selected ? const Color(0xFFE9EFCF) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFDCE3D5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${entry.key + 1}. $label',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${(t.route.distanceMeters / 1000).toStringAsFixed(1)} км · ≈ ${(t.route.durationSeconds / 60).round()} мин · +${(t.extraMeters / 1000).toStringAsFixed(1)} км',
                    style: const TextStyle(color: forest, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  ...t.places.map(
                    (p) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• ${p.name}',
                        style: const TextStyle(fontSize: 13, height: 1.4),
                      ),
                    ),
                  ),
                  if (t.missing.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        'В этом варианте без: ${t.missing.map((i) => walkInterests[i]).join(', ')}. Рядом не найдено подходящей точки.',
                        style: const TextStyle(fontSize: 12, color: muted),
                      ),
                    ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: selected || s.building
                          ? null
                          : () => s.applyTemplate(t),
                      child: Text(
                        selected
                            ? 'Выбран этот вариант'
                            : 'Выбрать этот вариант',
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }
}
