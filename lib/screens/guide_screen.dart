import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../services/guide_audio.dart';
import '../services/guide_narration.dart';
import '../widgets/place_card.dart';
import '../widgets/voice_controls.dart';
import 'navigation_screen.dart';

class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key, required this.state});
  final AppState state;
  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> with WidgetsBindingObserver {
  final audio = GuideAudio();
  String spokenText = '';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    spokenText = widget.state.guideText;
    widget.state.addListener(changed);
  }

  void changed() {
    if (spokenText != widget.state.guideText) {
      spokenText = widget.state.guideText;
      audio.stop();
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) audio.stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.state.removeListener(changed);
    audio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
      children: [
        const Text(
          'Ваш спутник по Москве',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w500,
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(25),
          decoration: BoxDecoration(
            color: forest,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.headphones_rounded,
                size: 48,
                color: Color(0xFFD8E9AC),
              ),
              const SizedBox(height: 20),
              Text(
                '${s.from.name}\n${s.to.name}',
                style: const TextStyle(
                  fontSize: 26,
                  color: Colors.white,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Короткие истории и понятные подсказки по дороге.',
                style: TextStyle(color: Color(0xFFD2DECB), height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        VoiceControls(
          audio: audio,
          text: s.guideText,
          label: 'Слушать обзор прогулки',
        ),
        const SizedBox(height: 14),
        if (s.walk != null && !s.building && s.routeError == null)
          FilledButton.icon(
            onPressed: () {
              audio.stop();
              startConfirmedWalk(context, s);
            },
            icon: const Icon(Icons.directions_walk),
            label: const Text('Начать прогулку с гидом'),
          ),
        const SizedBox(height: 18),
        const Text(
          'Во время прогулки включите геопозицию и «Гид по ходу прогулки». Он подскажет повороты и расскажет о выбранных остановках, когда вы будете рядом.',
          style: TextStyle(color: muted, height: 1.6),
        ),
        const SizedBox(height: 24),
        const Text('Куда заглянем', style: TextStyle(fontSize: 22)),
        const SizedBox(height: 12),
        if (s.itinerary.isEmpty)
          const Text(
            'Выберите места при построении маршрута — здесь появятся подсказки о каждом из них.',
            style: TextStyle(color: muted, height: 1.6),
          ),
        ...s.itinerary.map(
          (p) => Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: sage,
                    child: Icon(placeIcon(p.category), color: forest),
                  ),
                  title: Text(p.name),
                  subtitle: Text(p.address),
                  onTap: () => showPlace(context, p, s),
                ),
                Text(
                  GuideNarration.place(p),
                  style: const TextStyle(fontSize: 16, height: 1.7),
                ),
                TextButton.icon(
                  onPressed: () => audio.speak(GuideNarration.place(p)),
                  icon: const Icon(Icons.volume_up_outlined, size: 18),
                  label: const Text('Слушать об этом месте'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Text('Начало прогулки', style: TextStyle(fontSize: 22)),
        const SizedBox(height: 10),
        SelectableText(
          GuideNarration.intro(
            s.from.name,
            s.to.name,
            s.walk,
            s.itinerary.length,
          ),
          style: const TextStyle(fontSize: 16, height: 1.7),
        ),
        const SizedBox(height: 20),
        const Text(
          'Рассказы используют сохранённые описания мест. Часы работы и доступ к входам проверяйте перед посещением; источники указаны в карточках.',
          style: TextStyle(fontSize: 12, color: muted, height: 1.6),
        ),
      ],
    );
  }
}
