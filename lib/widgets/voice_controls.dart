import 'package:material_ui/material_ui.dart';

import '../services/guide_audio.dart';
import 'place_card.dart';

Future<void> showVoiceSettings(
  BuildContext context,
  GuideAudio audio,
) => showDialog<void>(
  context: context,
  builder: (_) => ListenableBuilder(
    listenable: audio,
    builder: (context, _) => AlertDialog(
      title: const Text('Бесплатный аудиогид'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Denis',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8),
              const Text(
                'Русский нейроголос Piper. Работает на локальном сервере без ключа и оплаты за реплики. Текст не отправляется в облако.',
                style: TextStyle(height: 1.6),
              ),
              const SizedBox(height: 18),
              Text('Скорость речи: ${audio.speed.toStringAsFixed(2)}×'),
              Slider(
                value: audio.speed,
                min: .85,
                max: 1.2,
                divisions: 7,
                label: audio.speed.toStringAsFixed(2),
                onChanged: audio.setSpeed,
              ),
              Text(
                audio.statusMessage,
                style: const TextStyle(fontSize: 12, color: muted, height: 1.5),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: audio.busy || audio.playing
                    ? audio.stop
                    : () => audio.speak(
                        'Привет! Давайте прогуляемся в своём темпе. Заглянем в парк, а затем сделаем паузу в кофейне.',
                      ),
                icon: Icon(
                  audio.busy || audio.playing
                      ? Icons.stop
                      : Icons.volume_up_outlined,
                ),
                label: Text(
                  audio.busy
                      ? 'Готовим голос…'
                      : audio.playing
                      ? 'Остановить пробу'
                      : 'Пробный голос',
                ),
              ),
              TextButton(
                onPressed: audio.refresh,
                child: const Text('Проверить готовность'),
              ),
              if (audio.error != null)
                Text(
                  audio.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 8),
              const Text(
                'Голос синтезирован нейросетью. Паузы и интонации задаются пунктуацией, служебная разметка не озвучивается.',
                style: TextStyle(fontSize: 11, color: muted, height: 1.5),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Закрыть'),
        ),
      ],
    ),
  ),
);

class VoiceControls extends StatelessWidget {
  const VoiceControls({
    super.key,
    required this.audio,
    required this.text,
    this.label = 'Слушать',
  });
  final GuideAudio audio;
  final String text, label;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: audio,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: audio.busy || audio.playing
                  ? audio.stop
                  : () => audio.speak(text),
              icon: Icon(
                audio.busy || audio.playing ? Icons.stop : Icons.play_arrow,
              ),
              label: Text(
                audio.busy
                    ? 'Готовим голос… · стоп'
                    : audio.playing
                    ? 'Остановить'
                    : label,
              ),
            ),
            TextButton.icon(
              onPressed: () => showVoiceSettings(context, audio),
              icon: const Icon(Icons.tune, size: 18),
              label: const Text('Настройки голоса'),
            ),
          ],
        ),
        if (audio.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              audio.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 6),
        const Text(
          'Бесплатный нейроголос · без ключа',
          style: TextStyle(fontSize: 11, color: muted),
        ),
      ],
    ),
  );
}
